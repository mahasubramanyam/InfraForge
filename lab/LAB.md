# InfraForge – Lab Edition (3 VMs)

| VM | Status | IP | Roles |
|---|---|---|---|
| `puppet-master.lab.local` | Existing VM (reused) | `192.168.56.10` | Puppet Server, Ansible control, Nagios monitoring, HAProxy load balancer |
| `puppet-agent.lab.local` | Existing VM (reused) | `192.168.56.11` | Puppet Agent, Nginx web server #1 |
| `web02.lab.local` | Created by Vagrant | DHCP (`192.168.56.101–254`) | Puppet Agent, Nginx web server #2 |

## Workflow

1. **Provision `web02.lab.local` & generate config from the Windows host** (existing master and agent VMs are never modified):
   ```bash
   vagrant up
   terraform -chdir=terraform init
   terraform -chdir=terraform plan
   terraform -chdir=terraform apply
   ```
   Vagrant creates only `web02.lab.local` and writes `terraform/web02_ip.txt`; Terraform validates that IP and writes `ansible/inventory/hosts.ini` and `puppet/data/common.yaml`.

2. **Run the lab stages on `puppet-master.lab.local`** (inside the repo folder):
   ```bash
   bash lab/run.sh prepare     # verify generated inventory/Hiera + SSH/sudo to all 3 VMs
   bash lab/run.sh puppet      # run bootstrap.yml (publish code, sign ONLY web02.lab.local, apply catalogs)
   bash lab/run.sh deploy      # deploy website on both web servers
   bash lab/run.sh status      # verify HAProxy round-robin + cluster plugin
   bash lab/run.sh update 1.1  # zero-downtime rolling update
   bash lab/run.sh test        # failure experiments -> tests/results/results.csv
   ```

3. **Tear down `web02.lab.local`** (explicit confirmation required):
   ```bash
   terraform -chdir=terraform plan -destroy
   terraform -chdir=terraform destroy
   vagrant destroy
   ```
