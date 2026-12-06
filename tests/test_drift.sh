#!/usr/bin/env bash
# Scenario 2: edit a Puppet-managed file by hand; time until Puppet reverts it.
source "$(dirname "$0")/lib.sh"; require_cluster
S="config-drift-$WEB1"; F=/etc/nginx/sites-available/infraforge; MARK="# MANUAL-DRIFT-$$"
echo "== $S =="
rsh $WEB1 "echo '$MARK' | sudo tee -a $F >/dev/null"
T0="$(now)"
gone() { ! rsh $WEB1 "grep -q '$MARK' $F"; }
t=$(wait_until 300 gone); record $S drift_correction_s "$t" "Puppet agent (runinterval 60s) restored $F"
