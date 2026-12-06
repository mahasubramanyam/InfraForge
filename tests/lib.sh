#!/usr/bin/env bash
# Shared helpers for the failure experiments. Run from the repo root (make test).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INV="$ROOT/ansible/inventory/hosts.ini"
RESULTS="$ROOT/tests/results/results.csv"

# host_var <host> <key> -> value from the host line in $INV (fallback to [all:vars])
host_var() {
  [ -f "$INV" ] || return 0
  awk -v h="$1" -v k="$2" '
    { sub(/\r$/, "") }
    /^[[:space:]]*(#|$)/ { next }
    /^\[/ { in_all = ($0 == "[all:vars]"); next }
    $1 == h {
      for (i = 2; i <= NF; i++) {
        split($i, kv, "=")
        if (kv[1] == k) {
          sub(/^[^=]*=/, "", $i)
          print $i
          found = 1
          exit
        }
      }
    }
    in_all {
      split($0, kv, "=")
      if (kv[1] == k) {
        val = $0
        sub(/^[^=]*=/, "", val)
        fallback = val
      }
    }
    END { if (!found && fallback != "") print fallback }
  ' "$INV"
}

ip_of()   { host_var "$1" "ansible_host"; }
user_of() { host_var "$1" "ansible_user"; }
key_of()  { host_var "$1" "ansible_ssh_private_key_file"; }
conn_of() { host_var "$1" "ansible_connection"; }

members() {
  [ -f "$INV" ] || return 0
  awk -v g="$1" '
    { sub(/\r$/, "") }
    /^\[/ { f = ($0 == "[" g "]"); next }
    f && NF && $1 !~ /^#/ { print $1 }
  ' "$INV"
}

WEB1="$(members web | sed -n 1p)"
WEB2="$(members web | sed -n 2p)"
MON="$(members monitor | sed -n 1p)"
LB_NAME="$(members lb | sed -n 1p)"
LB="$(ip_of "$LB_NAME")"

# Run a command on a node: locally when ansible_connection=local, otherwise over SSH
# using that host's configured ansible_user and ansible_ssh_private_key_file.
rsh() {
  local h="$1"; shift
  if [[ "$(conn_of "$h")" == "local" ]]; then
    bash -c "$*"
  else
    local ip user key target
    local -a ssh_opts
    ip="$(ip_of "$h")"
    user="$(user_of "$h")"
    key="$(key_of "$h")"
    ssh_opts=(-o StrictHostKeyChecking=accept-new -o LogLevel=ERROR -o ConnectTimeout=5)
    [ -n "$key" ] && ssh_opts+=(-i "$key")
    target="${user:+$user@}$ip"
    ssh "${ssh_opts[@]}" "$target" "$@"
  fi
}

now()    { date +%s.%N; }
elapsed(){ awk -v a="$1" -v b="$(now)" 'BEGIN{printf "%.1f", b-a}'; }

record() { # scenario metric seconds notes
  mkdir -p "$(dirname "$RESULTS")"
  [ -f "$RESULTS" ] || echo "timestamp,scenario,metric,value,notes" > "$RESULTS"
  echo "$(date -Iseconds),$1,$2,$3,$4" >> "$RESULTS"
  printf '  %-22s %-28s %s\n' "$1" "$2" "$3"
}

# wait_until <timeout_s> <command...> ; prints elapsed seconds since function start, returns 1 on timeout
wait_until() {
  local timeout="$1"; shift; local t0; t0="$(now)"
  until "$@" >/dev/null 2>&1; do
    sleep 0.5
    if awk -v e="$(elapsed "$t0")" -v t="$timeout" 'BEGIN{exit !(e>t)}'; then echo "TIMEOUT"; return 1; fi
  done
  elapsed "$t0"
}

haproxy_status() { curl -s --max-time 3 "http://$LB:8404/stats;csv" | awk -F, -v s="$1" '$1=="web_back" && $2==s {print $18}'; }
haproxy_is()     { [[ "$(haproxy_status "$1")" == "$2"* ]]; }
plugin_rc()      { python3 "$ROOT/puppet/modules/nagios/files/check_haproxy_cluster.py" -H "$LB" >/dev/null 2>&1; echo $?; }

# nagios_state <host> <service>  -> "<current_state> <state_type>"  (state_type 0=SOFT 1=HARD)
nagios_state() {
  rsh "$MON" sudo python3 - "$1" "$2" <<'PY'
import sys
host, svc = sys.argv[1:3]
blk = None
for line in open('/var/lib/nagios4/status.dat'):
    line = line.strip()
    if line == 'servicestatus {': blk = {}
    elif line == '}' and blk is not None:
        if blk.get('host_name') == host and blk.get('service_description') == svc:
            print(blk['current_state'], blk['state_type']); break
        blk = None
    elif blk is not None and '=' in line:
        k, v = line.split('=', 1); blk[k] = v
PY
}
nagios_hard_critical() { [[ "$(nagios_state "$1" "$2")" == "2 1" ]]; }
nagios_ok()            { [[ "$(nagios_state "$1" "$2")" == "0 1" ]]; }

# Client-visible availability probe against the load balancer
PROBE_LOG=/tmp/infraforge_probe.log
start_probe() { : > "$PROBE_LOG"; ( while true; do curl -s -o /dev/null -w '%{http_code}\n' --max-time 2 "http://$LB/" >> "$PROBE_LOG"; sleep 0.2; done ) & PROBE_PID=$!; }
stop_probe()  { kill "$PROBE_PID" 2>/dev/null; wait "$PROBE_PID" 2>/dev/null; PROBE_TOTAL=$(wc -l < "$PROBE_LOG"); PROBE_FAIL=$(grep -vc '^200$' "$PROBE_LOG"); }

require_cluster() {
  [ -f "$INV" ] || { echo "No inventory ($INV) - run Terraform apply first"; exit 1; }
  [ -n "$WEB1" ] && [ -n "$WEB2" ] && [ -n "$MON" ] && [ -n "$LB" ] || {
    echo "Incomplete inventory ($INV) - expected two [web] nodes, [monitor], and [lb]."
    exit 1
  }
  [[ "$(plugin_rc)" == "0" ]] || { echo "Cluster is not healthy (plugin != OK). Run 'make deploy' first."; exit 1; }
}
