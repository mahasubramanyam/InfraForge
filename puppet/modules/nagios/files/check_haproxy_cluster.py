#!/usr/bin/env python3
"""Nagios plugin: health of a load-balanced HAProxy backend (cluster-aware).

Reads HAProxy's CSV stats page and reports on the *cluster*, not on single hosts.

  OK        healthy servers >= WARN   (default: every server is up)
  WARNING   CRIT <= healthy < WARN    (cluster degraded, still serving)
  CRITICAL  healthy < CRIT            (default 1: nothing left to serve) or LB unreachable
  UNKNOWN   backend missing / unparsable output

Standard Nagios exit codes 0/1/2/3 and perfdata are emitted.
"""
import argparse
import csv
import io
import sys
import urllib.request

OK, WARNING, CRITICAL, UNKNOWN = 0, 1, 2, 3
LABEL = {OK: "OK", WARNING: "WARNING", CRITICAL: "CRITICAL", UNKNOWN: "UNKNOWN"}


def parse_args(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("-H", "--host", required=True, help="HAProxy host")
    p.add_argument("-P", "--port", type=int, default=8404, help="stats port (default 8404)")
    p.add_argument("-b", "--backend", default="web_back", help="backend name (default web_back)")
    p.add_argument("-w", "--warn", type=int, help="WARNING if healthy servers < N (default: total)")
    p.add_argument("-c", "--crit", type=int, default=1, help="CRITICAL if healthy servers < N (default 1)")
    p.add_argument("-t", "--timeout", type=float, default=5.0)
    return p.parse_args(argv)


def fetch_servers(host, port, backend, timeout):
    url = f"http://{host}:{port}/stats;csv"
    with urllib.request.urlopen(url, timeout=timeout) as resp:
        text = resp.read().decode()
    reader = csv.DictReader(io.StringIO(text.lstrip("# ")))
    return [
        (row["svname"], row["status"])
        for row in reader
        if row.get("pxname") == backend and row.get("svname") not in ("FRONTEND", "BACKEND")
    ]


def finish(code, msg, perf=""):
    print(f"HAPROXY {LABEL[code]} - {msg}" + (f" | {perf}" if perf else ""))
    sys.exit(code)


def main(argv=None):
    a = parse_args(argv)
    try:
        servers = fetch_servers(a.host, a.port, a.backend, a.timeout)
    except Exception as exc:  # LB down / refused / timeout
        finish(CRITICAL, f"cannot read stats from {a.host}:{a.port} ({exc})")

    if not servers:
        finish(UNKNOWN, f"no servers found in backend '{a.backend}'")

    total = len(servers)
    up = [n for n, s in servers if s.upper().startswith("UP")]
    down = [f"{n}={s}" for n, s in servers if not s.upper().startswith("UP")]
    warn = a.warn if a.warn is not None else total
    perf = f"healthy={len(up)};{warn};{a.crit};0;{total}"
    detail = f"{len(up)}/{total} servers up in {a.backend}" + (f" (down: {', '.join(down)})" if down else "")

    if len(up) < a.crit:
        finish(CRITICAL, detail, perf)
    if len(up) < warn:
        finish(WARNING, detail, perf)
    finish(OK, detail, perf)


if __name__ == "__main__":
    main()
