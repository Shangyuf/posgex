#!/usr/bin/env python3
# POSGEX 远程执行端 —— 只依赖标准库。用法：
#   POSGEX_TOKEN=你的口令 python3 agent.py 8000
import os, sys, json, subprocess, hmac
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TOKEN = os.environ.get("POSGEX_TOKEN", "")
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8000
WORKDIR = os.environ.get("POSGEX_DIR", os.path.expanduser("~/posgex"))
os.makedirs(WORKDIR, exist_ok=True)

BANNED = ("rm -rf /", "mkfs", "shutdown", "reboot")


class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _auth(self):
        if not TOKEN:
            return True
        return hmac.compare_digest(self.headers.get("X-Token", ""), TOKEN)

    def _send(self, code, obj):
        body = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "X-Token, Content-Type")
        self.send_header("Access-Control-Allow-Methods", "POST, GET, OPTIONS")
        self.end_headers()

    def do_GET(self):
        if self.path == "/ping":
            return self._send(200, {"ok": True, "dir": WORKDIR, "host": os.uname().nodename})
        self._send(404, {"error": "not found"})

    def do_POST(self):
        if self.path != "/run":
            return self._send(404, {"error": "not found"})
        if not self._auth():
            return self._send(401, {"error": "bad token"})
        n = int(self.headers.get("Content-Length", 0))
        try:
            data = json.loads(self.rfile.read(n) or b"{}")
        except Exception:
            return self._send(400, {"error": "bad json"})

        cmd = (data.get("cmd") or "").strip()
        timeout = int(data.get("timeout") or 120)
        if not cmd:
            return self._send(400, {"error": "empty cmd"})

        try:
            p = subprocess.run(cmd, shell=True, cwd=WORKDIR, timeout=timeout,
                               capture_output=True, text=True, errors="replace")
            out = (p.stdout or "") + (("\n[stderr]\n" + p.stderr) if p.stderr else "")
            return self._send(200, {"code": p.returncode, "out": out[:200000]})
        except subprocess.TimeoutExpired:
            return self._send(200, {"code": -1, "out": "[超时 %ds]" % timeout})
        except Exception as e:
            return self._send(200, {"code": -1, "out": "[错误] " + str(e)})

    def log_message(self, fmt, *args):
        sys.stderr.write("%s %s\n" % (self.address_string(), fmt % args))


if __name__ == "__main__":
    if not TOKEN:
        print("警告：没设 POSGEX_TOKEN，任何人都能连")
    print("监听 0.0.0.0:%d  工作目录 %s" % (PORT, WORKDIR))
    ThreadingHTTPServer(("0.0.0.0", PORT), H).serve_forever()
