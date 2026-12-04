#!/usr/bin/env python3
"""pc_agent.py - Windows desktop agent, Python ctypes equivalent of
pc_agent.ps1. Must run inside the logged-in interactive session.
Listens on 127.0.0.1 only, Bearer token from env PC_AGENT_TOKEN.
Actions: move/click/double/right/drag/scroll/type/key/screenshot/foreground.
Chinese text input goes through the clipboard (set text -> Ctrl+V).
Screenshot needs Pillow (pip install pillow); other actions are ctypes-only.
"""
import base64, ctypes, io, json, os
from http.server import BaseHTTPRequestHandler, HTTPServer

user32 = ctypes.windll.user32
kernel32 = ctypes.windll.kernel32
TOKEN = os.environ.get("PC_AGENT_TOKEN", "")
MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP = 0x0002, 0x0004
MOUSEEVENTF_RIGHTDOWN, MOUSEEVENTF_RIGHTUP = 0x0008, 0x0010
MOUSEEVENTF_WHEEL = 0x0800
VK_CONTROL, VK_V = 0x11, 0x56

def click(x, y, right=False):
    user32.SetCursorPos(x, y)
    d, u = (MOUSEEVENTF_RIGHTDOWN, MOUSEEVENTF_RIGHTUP) if right else (MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP)
    user32.mouse_event(d, 0, 0, 0, 0); user32.mouse_event(u, 0, 0, 0, 0)

def set_clipboard_text(text):
    data = text.encode("utf-16-le") + b"\x00\x00"
    user32.OpenClipboard(0)
    try:
        user32.EmptyClipboard()
        h = kernel32.GlobalAlloc(0x0042, len(data))
        p = kernel32.GlobalLock(h); ctypes.memmove(p, data, len(data)); kernel32.GlobalUnlock(h)
        user32.SetClipboardData(13, h)  # CF_UNICODETEXT
    finally:
        user32.CloseClipboard()

def press_ctrl_v():
    user32.keybd_event(VK_CONTROL, 0, 0, 0); user32.keybd_event(VK_V, 0, 0, 0)
    user32.keybd_event(VK_V, 0, 2, 0); user32.keybd_event(VK_CONTROL, 0, 2, 0)

def foreground_title():
    h = user32.GetForegroundWindow(); buf = ctypes.create_unicode_buffer(512)
    user32.GetWindowTextW(h, buf, 512); return buf.value

def screenshot_png_b64():
    from PIL import ImageGrab
    img = ImageGrab.grab(); buf = io.BytesIO(); img.save(buf, "PNG")
    return base64.b64encode(buf.getvalue()).decode()

ACTIONS = {
    "move": lambda b: user32.SetCursorPos(b["x"], b["y"]),
    "click": lambda b: click(b["x"], b["y"]),
    "double": lambda b: (click(b["x"], b["y"]), click(b["x"], b["y"])),
    "right": lambda b: click(b["x"], b["y"], right=True),
    "scroll": lambda b: user32.mouse_event(MOUSEEVENTF_WHEEL, 0, 0, ctypes.c_uint(int(b.get("delta", -120))).value, 0),
    "type": lambda b: (set_clipboard_text(b["text"]), press_ctrl_v()),
}

class H(BaseHTTPRequestHandler):
    def _reply(self, obj, code=200):
        body = json.dumps(obj).encode()
        self.send_response(code); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_POST(self):
        if TOKEN and self.headers.get("Authorization") != f"Bearer {TOKEN}":
            return self._reply({"ok": False}, 401)
        b = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
        a = b.get("action")
        try:
            if a == "drag":
                user32.SetCursorPos(b["x1"], b["y1"]); user32.mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, 0)
                user32.SetCursorPos(b["x2"], b["y2"]); user32.mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, 0)
            elif a == "key":
                return self._reply({"ok": False, "error": "use pc_agent.ps1 SendKeys or extend key map"})
            elif a == "screenshot":
                return self._reply({"ok": True, "png_b64": screenshot_png_b64()})
            elif a == "foreground":
                return self._reply({"ok": True, "title": foreground_title()})
            elif a in ACTIONS:
                ACTIONS[a](b)
            else:
                return self._reply({"ok": False, "error": "action not whitelisted"})
            self._reply({"ok": True})
        except Exception as e:
            self._reply({"ok": False, "error": str(e)})
    def log_message(self, *a): pass

if __name__ == "__main__":
    HTTPServer(("127.0.0.1", int(os.environ.get("PC_AGENT_PORT", "18711"))), H).serve_forever()
