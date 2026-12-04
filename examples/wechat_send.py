#!/usr/bin/env python3
"""Example playbook: send a WeChat message, the fast way.

    python3 wechat_send.py <contact-name> <message>

Design (see docs/LATENCY.md for the measured budget):
  1. Launch the app, then VERIFY the foreground package. If the user is
     actively using the phone, abort — never fight the user for the screen.
  2. Normalize state with a bounded loop (back out of chats / scroll the
     list to top) using as few UI dumps as possible; locate the chat row.
  3. Send ONE /seq request to the phone-local agent: tap row -> wait ->
     tap input (cached coords from device_profile) -> type text (runner
     switches to ADBKeyboard and broadcasts) -> wait -> tap send ->
     restore the user's IME. All steps execute on the phone.
  4. Verify once with a final dump (the message text is on screen).

First run on a new device: leave PROFILE empty and the playbook falls back
to dump-driven taps; record the coordinates it used into your profile.
"""
import json, re, subprocess, sys, time, urllib.request

ADB = ["adb", "-s", "127.0.0.1:2222"]          # via the reverse tunnel
AGENT = "http://127.0.0.1:18080"               # after `adb forward tcp:18080 tcp:18080`
PKG = "com.tencent.mm"
PROFILE = {  # examples/device_profile.example.json, measured on reference device
    "input_xy": (540, 2524),
    "send_xy": (1095, 2468),
    "back_arrow_xy": (55, 175),
}
TARGET = sys.argv[1] if len(sys.argv) > 1 else "文件传输助手"
MSG = sys.argv[2] if len(sys.argv) > 2 else "测试消息"
t0 = time.time()

def log(s): print(f"[{time.time()-t0:5.1f}s] {s}", flush=True)

def shell(cmd, timeout=40):
    return subprocess.run(ADB + ["shell", cmd], capture_output=True, text=True, timeout=timeout).stdout

def dump():
    return shell("uiautomator dump /sdcard/_ui.xml >/dev/null 2>&1; cat /sdcard/_ui.xml")

def find_text(xml, text):
    for m in re.finditer(r'<node[^>]*>', xml):
        s = m.group(0)
        tm = re.search(r'text="([^"]*)"', s)
        if tm and tm.group(1) == text:
            b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', s)
            if b:
                x1, y1, x2, y2 = map(int, b.groups())
                return (x1 + x2) // 2, (y1 + y2) // 2
    return None

def foreground_pkg():
    out = shell("dumpsys activity activities | grep -m1 topResumedActivity")
    m = re.search(r' ([a-zA-Z0-9_.]+)/', out)
    return m.group(1) if m else ""

def seq(steps):
    req = urllib.request.Request(AGENT + "/seq", data=json.dumps({"steps": steps}).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode())

subprocess.run(ADB + ["forward", "tcp:18080", "tcp:18080"], capture_output=True)
cur_ime = shell("settings get secure default_input_method; "
                "am start -n com.tencent.mm/.ui.LauncherUI; sleep 2").strip().splitlines()[0].strip()
if foreground_pkg() != PKG:
    print("RESULT: ABORT user is using the phone (foreground is not the target app)")
    sys.exit(2)
log(f"launched, ime={cur_ime}")

xml = dump()
row = find_text(xml, TARGET)
tries = 0
while row is None and tries < 4:
    tries += 1
    if "android.widget.EditText" in xml:  # inside a chat; Back may be eaten by a panel
        if tries == 3:
            bx, by = PROFILE["back_arrow_xy"]
            shell(f"input tap {bx} {by}; sleep 1.5")
        else:
            shell("input keyevent 4; sleep 1.5")
    else:  # on the list, row off-screen: pull to top
        shell("input swipe 600 600 600 2200 200; sleep 0.8; input swipe 600 600 600 2200 200; sleep 1")
    xml = dump()
    row = find_text(xml, TARGET)
log(f"normalize tries={tries}")
if row is None:
    print("RESULT: FAIL row not found"); sys.exit(1)

if foreground_pkg() != PKG:
    print("RESULT: ABORT foreground changed (user took the phone)"); sys.exit(2)

ix, iy = PROFILE["input_xy"]
sx, sy = PROFILE["send_xy"]
steps = [
    {"type": "tap", "x": row[0], "y": row[1]},
    {"type": "wait", "ms": 1800},
    {"type": "tap", "x": ix, "y": iy},
    {"type": "text", "msg": MSG},
    {"type": "wait", "ms": 900},
    {"type": "tap", "x": sx, "y": sy},
    {"type": "wait", "ms": 1200},
]
if cur_ime and "adbkeyboard" not in cur_ime:
    steps.append({"type": "ime", "ime": cur_ime})
r = seq(steps)
log(f"seq ok={r.get('ok')} seq_ms={r.get('ms')}")

ok = MSG in dump()
print("RESULT:", "OK" if ok else "UNCONFIRMED", f"total={time.time()-t0:.1f}s")
