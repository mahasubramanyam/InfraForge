# InfraForge — Automated Highly-Available Web Hosting Platform
Terraform · Puppet · Ansible · HAProxy · Nagios Core on Ubuntu VMs in Oracle VirtualBox
(INT333 – DevOps Advance Configuration Management, CA2)

## Approved 3-VM Architecture

InfraForge runs on **exactly three VirtualBox VMs** on the `192.168.56.0/24` host-only network:

```
                      host machine (vagrant, terraform, git, browser)
                                      │ vagrant up (creates ONLY web02)
                                      │ terraform apply (writes hosts.ini + common.yaml)
 ┌────────────────────────────────────┼──────────────── VirtualBox host-only 192.168.56.0/24 ─┐
 │  puppet-master.lab.local (existing)│            users ──HTTP──▶ HAProxy :80                │
 │  192.168.56.10                     │                              │ round-robin + /health  │
 │  • Puppet Server + Ansible control │                    ┌─────────┴──────────┐             │
 │  • Nagios Core + cluster plugin    │        puppet-agent.lab.local      web02.lab.local    │
 │  • HAProxy load balancer           │        192.168.56.11 (existing)    (DHCP via Vagrant) │
 │                                    │        Puppet Agent + Nginx #1     Puppet Agent + Nginx #2
 └────────────────────────────────────────────────────────────────────────────────────────────┘
```

| VM | Status | IP | Roles |
|---|---|---|---|
| `puppet-master.lab.local` | Existing VM (reused) | `192.168.56.10` | Puppet Server, Ansible control, Nagios monitoring, HAProxy load balancer |
| `puppet-agent.lab.local` | Existing VM (reused) | `192.168.56.11` | Puppet Agent, Nginx web backend 1 |
| `web02.lab.local` | Created by Vagrant | DHCP (`192.168.56.101–254`) | Puppet Agent, Nginx web backend 2 |

> **Important:** `puppet-master.lab.local` and `puppet-agent.lab.local` already exist in VirtualBox and are **never** recreated, renamed, or destroyed. Vagrant provisions **only `web02.lab.local`** (`ubuntu/jammy64`) and writes its verified DHCP IP to `terraform/web02_ip.txt`. Terraform then validates that IP and generates `ansible/inventory/hosts.ini` and `puppet/data/common.yaml`.

| Tool | Role | Where |
|---|---|---|
| Vagrant | Provisions only `web02.lab.local` (NAT + host-only DHCP, `infra` user, SSH key, IP handoff) | `Vagrantfile`, `scripts/provision_web02.sh` |
| Terraform | Validates `web02_ip.txt` and **writes** 3-node Ansible inventory + Puppet Hiera data (`hashicorp/local`) | `terraform/` |
| Puppet | Desired state: packages, Nginx, HAProxy, Nagios, base; reverts drift | `puppet/` |
| Ansible | Bootstraps Puppet safely; deploys app; **rolling updates** with automatic rollback | `ansible/` |
| HAProxy | Round-robin LB on `puppet-master.lab.local`, `/health` checks, admin socket for draining | `puppet/modules/haproxy` |
| Nagios Core | Host/SSH/HTTP checks on `puppet-master.lab.local`, soft→hard states, custom cluster plugin | `puppet/modules/nagios` |
| Tests | Stop-service, config-drift, bad-deployment experiments with timings | `tests/` |

## Synopsis → code map
| Synopsis module | Implementation |
|---|---|
| 1 Provisioning | `Vagrantfile` + `scripts/provision_web02.sh` (`web02` only); Terraform `local.existing_nodes` + `web02_ip.txt` merged into `local_file` outputs (`hosts.ini`, `common.yaml`) |
| 2 Configuration | `puppet/modules/{base,nginx,haproxy,nagios}`, ERB templates using Facter facts + Hiera node data |
| 3 Load balancing | `haproxy.cfg.erb`: `balance roundrobin`, `option httpchk GET /health`, `fall 2 rise 2` |
| 4 Deployment | `ansible/roles/webapp` (variables, handler `reload nginx`), `playbooks/rolling_update.yml` (`serial: 1`, pre-check → drain → update → health check → enable, or rollback) |
| 5 Monitoring | `infraforge.cfg.erb` (`max_check_attempts 3` ⇒ soft→hard) + `check_haproxy_cluster.py` (exit 0/1/2/3) |
| 6 Testing | `tests/test_*.sh` → `tests/results/results.csv` |

## Prerequisites
- VirtualBox 7.2.22 with the existing `puppet-master.lab.local` (`192.168.56.10`) and `puppet-agent.lab.local` (`192.168.56.11`) VMs and `VirtualBox Host-Only Ethernet Adapter` DHCP (`192.168.56.101–254`) enabled
- Vagrant 2.4.9 and Terraform ≥ 1.3 (on the Windows host); Ansible ≥ 2.14 (on `puppet-master.lab.local`)
- Dedicated InfraForge SSH keypair (`~/.ssh/infraforge_lab` / `~/.ssh/infraforge_lab.pub`)

## Run it (with explicit Terraform plan review)

### Step 1 — Provision `web02.lab.local` & generate config (from the host)
```bash
vagrant up                             # creates ONLY web02.lab.local, writes terraform/web02_ip.txt
make init                              # terraform init + ansible collections
terraform -chdir=terraform plan        # review the plan: local_file outputs with verified web02 IP
terraform -chdir=terraform apply       # review plan again and type 'yes' to write hosts.ini + common.yaml
```

### Step 2 & 3 — Bootstrap Puppet & deploy the web app (from `puppet-master.lab.local`)
```bash
make bootstrap                         # publishes Puppet code, signs ONLY web02.lab.local, applies catalogs
make deploy                            # deploys release 1.0 to puppet-agent.lab.local and web02.lab.local
make status                            # prints Terraform outputs (LB, HAProxy stats, Nagios URLs)
```
Open the URLs printed by `make status`:
- Site (HAProxy): `http://192.168.56.10`
- HAProxy stats: `http://192.168.56.10:8404/stats`
- Nagios Core: `http://192.168.56.10/nagios4`

Set the Nagios UI password once on `puppet-master.lab.local`:
```bash
sudo htdigest -c /etc/nagios4/htdigest.users Nagios4 nagiosadmin
```

### Step 4 & 5 — Rolling updates & failure experiments
```bash
make update APP_VERSION=1.1            # zero-downtime rolling update (one web node at a time)
make test                              # failure experiments -> tests/results/results.csv
```

### Tear down `web02.lab.local` (manual review)
Destruction requires explicit commands and confirmation (no `-auto-approve`):
```bash
terraform -chdir=terraform plan -destroy
terraform -chdir=terraform destroy     # review plan and type 'yes' (removes generated files)
vagrant destroy                        # confirm to destroy ONLY web02.lab.local
```

## Failure experiments (Module 6)
| Script | What it breaks | What it records |
|---|---|---|
| `test_stop_web.sh` | `systemctl stop nginx` on `$WEB1` (`puppet-agent.lab.local`) | HAProxy failover time, plugin detection, Nagios soft→hard time, failed client requests, Puppet self-heal + alert-clear time |
| `test_drift.sh` | Appends a line to `/etc/nginx/sites-available/infraforge` on `$WEB1` | Time until Puppet reverts it (`runinterval 60s`) |
| `test_bad_deploy.sh` | Releases a build without `health.txt` | Rollout aborted + rolled back on first node, second node untouched, failed client requests |

For the "compared with manual handling" part of the synopsis, do each fault once by hand and add your own timings next to `results.csv`. The scripts don't invent a manual baseline.

## Design notes
- **Single source of truth:** Terraform merges the two existing VMs with `module.web02` to generate `ansible/inventory/hosts.ini` and `puppet/data/common.yaml` (both git-ignored).
- **Safe Puppet bootstrapping:** `ansible/playbooks/bootstrap.yml` preserves existing `puppet-master.lab.local` and `puppet-agent.lab.local` certnames and server configuration, never uses wildcard autosigning or `ca sign --all`, and signs only `web02.lab.local` when pending.
- **Roles don't overlap:** Puppet owns config files and services; Ansible owns release content (`/var/www/infraforge/releases/*` + `current` symlink). A rollback re-points the symlink and reloads Nginx.
- **Plugin:** `-w` = warn if healthy servers < N (default all), `-c` = critical if < N (default 1). Offline unit test: `python3 tests/test_plugin.py`.

## Known caveats (for viva / demo)
1. **Terraform VirtualBox provider:** Uses `terra-farm/virtualbox` (`0.2.2-alpha.1`), which is lightly maintained and sensitive to VirtualBox 7.x, host-only adapter names, and guest NIC naming (`enp0s8` in `modules/vm/cloud-init.tpl`). Verify `terraform plan` carefully before applying.
2. Package names assume Ubuntu 20.04/22.04 (`nagios4`, `monitoring-plugins-*`, Puppet 8 apt repo).
3. Nagios timings: with `retry_interval 1`, a hard state needs ~3 minutes by design.
