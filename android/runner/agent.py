#!/usr/bin/env python3
"""Phone-local low-latency agent. Binds 127.0.0.1 only.

Endpoints:
  GET  /ping            -> {"ok":true}
  GET  /shot            -> screenshot via runner
  POST /shot            -> same (compat with the deployed proot build)
  POST /input           -> one whitelisted action via runner
  POST /seq             -> a whole action sequence in ONE request:
                           {"steps":[{...}, ...]} executed locally in order.
                           This is the latency-critical endpoint: multi-step
                           tasks must not pay a network round-trip per step.

Task state (OVERLAY.md state-sync protocol):
  GET  /state           -> current agent_state.json content
  POST /task/start      -> OPERATING; {task_id, task_title, target_pkg,
                           target_app, total_steps, action_text}
  POST /task/update     -> {action_text, step}; appends to recent_steps (last 5)
  POST /task/need-user  -> {need_user_type, action_text}; pauses first, then
                           NEED_USER
  POST /task/finish     -> {result}; DONE (reader dismisses after ~3s; the
                           next /task/start overwrites)
  POST /task/heartbeat  -> refreshes last_heartbeat
  POST /pause           -> PAUSED; the ONLY endpoint callable without a token
                           from loopback (127.0.0.1) - emergency stop first
  POST /resume          -> back to OPERATING (or IDLE when no task)
  POST /stop            -> abort: clear the task, back to IDLE

State is kept in memory and atomically written (tmp + rename) to
AGENT_STATE_FILE (default /data/adb/phone_tunnel/agent_state.json) on every
change. On startup the file is read back: an unfinished OPERATING/NEED_USER
task is restored as PAUSED with "agent 已重启" in action_text. A watchdog
thread checks every 2s: OPERATING with no heartbeat for >15s -> ERROR with
pause_reason=heartbeat_lost (out of contact = stop hands).

/pause also writes a PAUSE file into the IPC dir (dual-channel kill switch);
/resume and /stop remove it. /seq checks the pause flag before every step
and /input refuses while paused (PAUSED/NEED_USER/ERROR state, stop flag,
or the PAUSE file present).

Requires Authorization: Bearer <AGENT_TOKEN> (except loopback /pause).
Execution is delegated to a root runner via file IPC (cmd.json/resp.json)
so this process needs no privileges. Runner actions: tap, swipe, key, shot,
start, text, ime. "text" types non-ASCII text through the ADBKeyboard
broadcast; "ime" switches the input method; "start" launches pkg/act. A step
{"type":"wait","ms":N} sleeps agent-side and never reaches the runner.

IMPORTANT: write cmd.json with ensure_ascii=False. The runner parses the
raw file; \\uXXXX escapes would be typed literally on screen (measured bug).
"""
import json, os, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TOKEN = os.environ.get("AGENT_TOKEN", "")
IPC = os.environ.get("AGENT_IPC_DIR", os.path.dirname(os.path.abspath(__file__)))
STATE_FILE = os.environ.get("AGENT_STATE_FILE", "/data/adb/phone_tunnel/agent_state.json")
PAUSE_FILE = os.path.join(IPC, "PAUSE")
ALLOWED = {"key", "tap", "swipe", "shot", "start", "text", "ime"}
HEARTBEAT_TIMEOUT = 15.0

_counter = [0]
_ipc_lock = threading.Lock()

# ---------------- task state machine ----------------

_state_lock = threading.Lock()
_last_heartbeat = [0.0]

def _default_state():
    return {
        "task_id": None,
        "state": "IDLE",
        "need_user_type": None,
        "task_title": None,
        "target_pkg": None,
        "target_app": None,
        "action_text": None,
        "step": 0,
        "total_steps": 0,
        "started_at": None,
        "updated_at": int(time.time()),
        "pause_reason": None,
        "recent_steps": [],
    }

_state = _default_state()

def _save_state_locked():
    try:
        d = os.path.dirname(STATE_FILE)
        if d:
            os.makedirs(d, exist_ok=True)
        tmp = STATE_FILE + ".tmp"
        with open(tmp, "w") as f:
            json.dump(_state, f, ensure_ascii=False)
        os.rename(tmp, STATE_FILE)
    except OSError:
        pass

def _set_state(**kw):
    with _state_lock:
        _state.update(kw)
        _state["updated_at"] = int(time.time())
        _save_state_locked()
        return dict(_state)

def _get_state():
    with _state_lock:
        return dict(_state)

def _write_pause_file():
    try:
        os.makedirs(IPC, exist_ok=True)
        with open(PAUSE_FILE, "w") as f:
            f.write(str(int(time.time())))
    except OSError:
        pass

def _clear_pause_file():
    try:
        os.remove(PAUSE_FILE)
    except OSError:
        pass

def _is_paused():
    if _get_state()["state"] in ("PAUSED", "NEED_USER", "ERROR"):
        return True
    return os.path.exists(PAUSE_FILE)

def _load_state_on_startup():
    global _state
    try:
        with open(STATE_FILE) as f:
            saved = json.load(f)
        merged = _default_state()
        merged.update({k: saved[k] for k in merged if k in saved})
        _state = merged
    except Exception:
        return
    if _state["state"] in ("OPERATING", "NEED_USER"):
        prev = _state.get("action_text") or ""
        _state["state"] = "PAUSED"
        _state["action_text"] = (prev + " · agent 已重启").strip(" ·") if prev else "agent 已重启"
        _state["need_user_type"] = None
        _state["updated_at"] = int(time.time())
        with _state_lock:
            _save_state_locked()
        _write_pause_file()

def _watchdog():
    while True:
        time.sleep(2)
        st = _get_state()
        if st["state"] == "OPERATING" and _last_heartbeat[0] \
                and time.time() - _last_heartbeat[0] > HEARTBEAT_TIMEOUT:
            _write_pause_file()
            _set_state(state="ERROR", pause_reason="heartbeat_lost",
                       action_text="连接中断，已自动停手")

# ---------------- runner IPC ----------------

def run_ipc(payload, timeout=15.0):
    with _ipc_lock:
        os.makedirs(IPC, exist_ok=True)
        _counter[0] += 1
        cid = _counter[0]
        payload = dict(payload, id=cid)
        resp_path = os.path.join(IPC, "resp.json")
        try: os.remove(resp_path)
        except OSError: pass
        tmp = os.path.join(IPC, "cmd.json.tmp")
        with open(tmp, "w") as f:
            json.dump(payload, f, ensure_ascii=False)
        os.rename(tmp, os.path.join(IPC, "cmd.json"))
        deadline = time.time() + timeout
        while time.time() < deadline:
            try:
                with open(resp_path) as f: data = json.load(f)
                if data.get("id") == cid:
                    return data
            except Exception:
                pass
            time.sleep(0.05)
        return {"ok": False, "error": "ipc timeout"}

def _do_shot():
    r = run_ipc({"type": "shot"}, timeout=20.0)
    shot = os.path.join(IPC, "shot.b64")
    if r.get("ok") and os.path.exists(shot):
        with open(shot) as f:
            return json.dumps({"ok": True, "format": "jpeg", "jpg_b64": f.read()}).encode()
    return json.dumps(r).encode()

# ---------------- HTTP handler ----------------

class H(BaseHTTPRequestHandler):
    def _auth(self):
        return TOKEN and self.headers.get("Authorization") == f"Bearer {TOKEN}"
    def _reply(self, body_bytes):
        self.send_response(200); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body_bytes))); self.end_headers()
        self.wfile.write(body_bytes)
    def _reply_state(self, extra=None):
        body = {"ok": True, "state": _get_state()}
        if extra:
            body.update(extra)
        return self._reply(json.dumps(body, ensure_ascii=False).encode())
    def do_GET(self):
        if not self._auth(): return self.send_response(401) or self.end_headers()
        if self.path == "/ping":
            body = b'{"ok":true}'
        elif self.path == "/state":
            body = json.dumps(_get_state(), ensure_ascii=False).encode()
        elif self.path == "/shot":
            body = _do_shot()
        else:
            return self.send_response(404) or self.end_headers()
        self._reply(body)
    def do_POST(self):
        global _state
        # /pause is the emergency stop: loopback callers skip the token.
        loopback_pause = self.path == "/pause" and self.client_address[0] == "127.0.0.1"
        if not loopback_pause and not self._auth():
            return self.send_response(401) or self.end_headers()
        raw_len = int(self.headers.get("Content-Length", 0))
        raw = self.rfile.read(raw_len) if raw_len else b"{}"
        try:
            data = json.loads(raw.decode() or "{}")
        except Exception:
            data = {}
        if self.path == "/pause":
            _write_pause_file()
            st = _get_state()
            if st["state"] in ("OPERATING", "NEED_USER", "IDLE", "PAUSED"):
                _set_state(state="PAUSED",
                           pause_reason=data.get("reason") or "user_tap",
                           need_user_type=None)
            return self._reply_state()
        if self.path == "/resume":
            _clear_pause_file()
            st = _get_state()
            if st["task_id"] and st["state"] in ("PAUSED", "NEED_USER", "ERROR"):
                _last_heartbeat[0] = time.time()
                _set_state(state="OPERATING", pause_reason=None, need_user_type=None)
            elif not st["task_id"]:
                _set_state(state="IDLE", pause_reason=None)
            return self._reply_state()
        if self.path == "/stop":
            _clear_pause_file()
            _last_heartbeat[0] = 0.0
            with _state_lock:
                _state = _default_state()
                _state["action_text"] = "任务已结束"
                _state["updated_at"] = int(time.time())
                _save_state_locked()
            return self._reply_state({"aborted": True})
        if self.path == "/task/start":
            _clear_pause_file()
            now = int(time.time())
            _last_heartbeat[0] = time.time()
            with _state_lock:
                _state = _default_state()
                _state.update({
                    "task_id": data.get("task_id") or f"t-{now}",
                    "state": "OPERATING",
                    "task_title": data.get("task_title"),
                    "target_pkg": data.get("target_pkg"),
                    "target_app": data.get("target_app"),
                    "action_text": data.get("action_text") or data.get("task_title"),
                    "step": 0,
                    "total_steps": int(data.get("total_steps") or 0),
                    "started_at": now,
                    "updated_at": now,
                    "recent_steps": [],
                })
                _save_state_locked()
            return self._reply_state()
        if self.path == "/task/update":
            st = _get_state()
            action_text = data.get("action_text") or st.get("action_text")
            kw = {}
            if data.get("action_text"):
                kw["action_text"] = data["action_text"]
            if data.get("step") is not None:
                kw["step"] = int(data["step"])
            with _state_lock:
                _state.update(kw)
                _state["updated_at"] = int(time.time())
                if action_text:
                    _state["recent_steps"] = (_state["recent_steps"] + [{
                        "ts": int(time.time()), "text": action_text,
                        "result": data.get("result", "ok")}])[-5:]
                _save_state_locked()
            return self._reply_state()
        if self.path == "/task/need-user":
            _write_pause_file()  # pause the queue first, then surface NEED_USER
            _set_state(state="NEED_USER",
                       need_user_type=data.get("need_user_type"),
                       action_text=data.get("action_text") or _get_state().get("action_text"))
            return self._reply_state()
        if self.path == "/task/finish":
            _clear_pause_file()
            kw = {"state": "DONE", "need_user_type": None, "pause_reason": None}
            if data.get("result"):
                kw["action_text"] = data["result"]
            _set_state(**kw)
            return self._reply_state()
        if self.path == "/task/heartbeat":
            _last_heartbeat[0] = time.time()
            return self._reply(b'{"ok":true}')
        if self.path == "/shot":
            return self._reply(_do_shot())
        if self.path == "/input":
            if _is_paused():
                body = b'{"ok":false,"error":"paused","paused":true}'
            elif data.get("type") not in ALLOWED:
                body = b'{"ok":false,"error":"action not whitelisted"}'
            else:
                body = json.dumps(run_ipc(data)).encode()
            return self._reply(body)
        if self.path == "/seq":
            steps = data.get("steps")
            if not isinstance(steps, list) or not steps or len(steps) > 40:
                return self._reply(b'{"ok":false,"error":"steps must be a list of 1..40"}')
            t0 = time.time(); results = []; all_ok = True; paused = False
            for st in steps:
                if _is_paused():
                    results.append({"ok": False, "error": "paused"})
                    all_ok = False; paused = True; break
                if not isinstance(st, dict) or "type" not in st:
                    results.append({"ok": False, "error": "bad step"}); all_ok = False; break
                if st["type"] == "wait":
                    time.sleep(min(int(st.get("ms", 0)), 10000) / 1000.0)
                    results.append({"ok": True, "type": "wait"}); continue
                if st["type"] not in ALLOWED:
                    results.append({"ok": False, "error": "action not whitelisted"}); all_ok = False; break
                r = run_ipc(st)
                results.append(r)
                if not r.get("ok"):
                    all_ok = False; break
            out = {"ok": all_ok, "ms": int((time.time() - t0) * 1000), "results": results}
            if paused:
                out["paused"] = True
            return self._reply(json.dumps(out).encode())
        return self.send_response(404) or self.end_headers()
    def log_message(self, *a): pass

if __name__ == "__main__":
    _load_state_on_startup()
    threading.Thread(target=_watchdog, daemon=True).start()
    ThreadingHTTPServer(("127.0.0.1", int(os.environ.get("AGENT_PORT", "18080"))), H).serve_forever()
