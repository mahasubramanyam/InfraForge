#!/usr/bin/env bash
# Scenario 3: ship a release that has no health file. The rolling update must
# detect it on the first node, roll back, and never reach the second node.
source "$(dirname "$0")/lib.sh"; require_cluster
S="bad-deployment"; echo "== $S =="
start_probe; T0="$(now)"
( cd "$ROOT/ansible" && ansible-playbook playbooks/rolling_update.yml -e app_version=bad-$$ -e break_health=true ) >/tmp/infraforge_bad_deploy.log 2>&1
rc=$?
stop_probe
[ $rc -ne 0 ] && verdict="update aborted as intended" || verdict="UNEXPECTED: bad release was accepted"
record $S rollout_aborted_s "$(elapsed "$T0")" "$verdict"
record $S client_failed_requests "$PROBE_FAIL" "of $PROBE_TOTAL requests during the bad rollout"
all_up=$(for n in $(members web); do haproxy_status "$n"; done | grep -vc '^UP')
record $S nodes_not_up_after "$all_up" "0 means every web node is back in rotation on the old release"
