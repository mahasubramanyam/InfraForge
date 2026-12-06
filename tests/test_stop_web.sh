#!/usr/bin/env bash
# Scenario 1: stop Nginx on $WEB1. Measures HAProxy detection, Nagios detection
# (plugin + hard state), client-visible failed requests, and self-healing time.
source "$(dirname "$0")/lib.sh"; require_cluster
S="stop-nginx-$WEB1"
echo "== $S =="
start_probe
T0="$(now)"
rsh $WEB1 sudo systemctl stop nginx

t=$(wait_until 60 haproxy_is "$WEB1" DOWN);               record $S haproxy_failover_s "$t" "$WEB1 marked DOWN, removed from rotation"
t=$(wait_until 180 bash -c "[[ \$(source '$ROOT/tests/lib.sh'; plugin_rc) != 0 ]]"); record $S cluster_plugin_detect_s "$t" "custom plugin leaves OK"
t=$(wait_until 400 bash -c "source '$ROOT/tests/lib.sh'; nagios_hard_critical $WEB1 HTTP"); record $S nagios_hard_state_s "$t" "HTTP CRITICAL soft->hard (3 attempts x 1 min)"

# Puppet (runinterval 60s) should restart the stopped service by itself
t=$(wait_until 300 haproxy_is "$WEB1" UP);                record $S self_heal_s "$(elapsed "$T0")" "Puppet restarted nginx, HAProxy re-added $WEB1"
t=$(wait_until 400 bash -c "source '$ROOT/tests/lib.sh'; nagios_ok $WEB1 HTTP"); record $S nagios_recovery_s "$(elapsed "$T0")" "alert cleared in Nagios"

stop_probe
record $S client_failed_requests "$PROBE_FAIL" "of $PROBE_TOTAL requests through the load balancer"
echo "Manual baseline: stop nginx by hand, time how long until YOU notice and fix it; add it to the report."
