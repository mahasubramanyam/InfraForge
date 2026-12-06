#!/usr/bin/env bash
# Run ON puppet-master, from the repo root:   bash lab/run.sh <stage>
set -uo pipefail
cd "$(dirname "$0")/.."

PUPPET=/opt/puppetlabs/bin/puppet
INV=ansible/inventory/hosts.ini
HIERA=puppet/data/common.yaml

A() { ansible -i "$INV" "$@"; }
say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

require_generated_files() {
  if [ ! -f "$INV" ]; then
    echo "ERROR: Missing Terraform-generated inventory: $INV" >&2
    echo "Run 'terraform -chdir=terraform plan' and 'terraform -chdir=terraform apply' first." >&2
    exit 1
  fi
  if [ ! -f "$HIERA" ]; then
    echo "ERROR: Missing Terraform-generated Hiera data: $HIERA" >&2
    echo "Run 'terraform -chdir=terraform plan' and 'terraform -chdir=terraform apply' first." >&2
    exit 1
  fi
}

lb_ip() {
  awk '
    { sub(/\r$/, "") }
    /^\[/ { in_lb = ($0 == "[lb]"); next }
    in_lb && NF && $1 !~ /^#/ {
      for (i = 2; i <= NF; i++) {
        split($i, kv, "=")
        if (kv[1] == "ansible_host") {
          sub(/^[^=]*=/, "", $i)
          print $i
          exit
        }
      }
    }
  ' "$INV"
}

case "${1:-help}" in
prepare)   # 1) verify Terraform-generated inventory/Hiera + SSH + sudo across all 3 nodes
  require_generated_files
  ansible-doc -t module community.general.haproxy >/dev/null 2>&1 \
    || ansible-galaxy collection install -r ansible/requirements.yml
  say "SSH + sudo check (all three nodes must say SUCCESS)"
  A all -b -m ping
  say "Existing Puppet certnames (if Puppet is already installed)"
  A all -b -m shell -a "if [ -x $PUPPET ]; then $PUPPET config print certname; else echo 'puppet not installed yet'; fi"
  ;;
puppet)    # 2) run Ansible bootstrap (publishes Puppet code, signs ONLY web02.lab.local if pending, applies catalogs)
  require_generated_files
  say "Bootstrapping Puppet via ansible/playbooks/bootstrap.yml"
  (cd ansible && ansible-playbook playbooks/bootstrap.yml)
  ;;
deploy)    # 3) deploy the website on both web nodes
  require_generated_files
  (cd ansible && ansible-playbook playbooks/deploy.yml)
  ;;
update)    # zero-downtime rolling update:  bash lab/run.sh update 1.1
  require_generated_files
  (cd ansible && ansible-playbook playbooks/rolling_update.yml -e "app_version=${2:-1.1}")
  ;;
status)
  require_generated_files
  LB="$(lb_ip)"
  if [ -z "$LB" ]; then
    echo "ERROR: Could not find [lb] host IP in $INV" >&2
    exit 1
  fi
  say "Site via load balancer (run a few times: X-Served-By should alternate)"
  for i in 1 2 3 4; do curl -sI "http://$LB/" | grep -i -E '^(HTTP|X-Served-By)' | tr '\r\n' ' '; echo; done
  say "HAProxy server states"
  curl -s "http://$LB:8404/stats;csv" | awk -F, '$1=="web_back"&&$2!="BACKEND"&&$2!="FRONTEND"{print $2": "$18}'
  say "Cluster plugin"
  python3 puppet/modules/nagios/files/check_haproxy_cluster.py -H "$LB"
  echo; echo "Browser:  http://$LB   |   http://$LB:8404/stats   |   http://$LB/nagios4"
  ;;
test)
  require_generated_files
  bash tests/run_all.sh
  ;;
*)
  echo "stages: prepare | puppet | deploy | status | update [version] | test"
  ;;
esac
