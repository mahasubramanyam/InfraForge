#!/usr/bin/env python3
"""Offline unit test for check_haproxy_cluster.py (no VMs needed): python3 tests/test_plugin.py"""
import pathlib, subprocess, sys, threading
from http.server import BaseHTTPRequestHandler, HTTPServer

PLUGIN = pathlib.Path(__file__).resolve().parent.parent / "puppet/modules/nagios/files/check_haproxy_cluster.py"
HEADER = "# pxname,svname,qcur,status,check_status"
def csv(*states):
    rows = [HEADER, "web_back,BACKEND,0,UP,"]
    rows += [f"web_back,web{i+1:02d},0,{s},L7OK" for i, s in enumerate(states)]
    rows += ["stats,FRONTEND,0,OPEN,"]
    return "\n".join(rows) + "\n"

BODY = {"v": ""}
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.end_headers(); self.wfile.write(BODY["v"].encode())
    def log_message(self, *a): pass

srv = HTTPServer(("127.0.0.1", 0), H); port = srv.server_port
threading.Thread(target=srv.serve_forever, daemon=True).start()

def run(port_=None, *extra):
    r = subprocess.run([sys.executable, str(PLUGIN), "-H", "127.0.0.1", "-P", str(port_ or port), "-t", "2", *extra],
                       capture_output=True, text=True)
    return r.returncode, r.stdout.strip()

cases = [
    ("all up",              csv("UP", "UP"),       [],         0),
    ("one down (degraded)", csv("UP", "DOWN"),     [],         1),
    ("one in MAINT",        csv("UP", "MAINT"),    [],         1),
    ("all down",            csv("DOWN", "DOWN"),   [],         2),
    ("crit<2 with 1 left",  csv("UP", "DOWN"),     ["-c", "2"], 2),
    ("UP 1/3 transition",   csv("UP 1/3", "UP"),   [],         0),
    ("empty backend",       HEADER + "\n",         [],         3),
]
fail = 0
for name, body, extra, want in cases:
    BODY["v"] = body
    rc, out = run(None, *extra)
    ok = rc == want; fail += not ok
    print(f"{'PASS' if ok else 'FAIL'}  {name:22s} rc={rc} (want {want})  {out}")

srv.shutdown(); srv.server_close()
rc, out = run(port)                      # server gone -> unreachable LB
ok = rc == 2; fail += not ok
print(f"{'PASS' if ok else 'FAIL'}  {'LB unreachable':22s} rc={rc} (want 2)  {out[:70]}")
sys.exit(1 if fail else 0)
