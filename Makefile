TF   = terraform -chdir=terraform
ANS  = cd ansible && ansible-playbook

.PHONY: init vm-up vm-status vm-destroy plan up bootstrap deploy update configure status test destroy

init:       ## One-time setup (Terraform providers + Ansible collections)
	$(TF) init
	cd ansible && ansible-galaxy collection install -r requirements.yml

vm-up:      ## Step 1a - Provision WEB02 via Vagrant (existing VMs untouched)
	vagrant up

vm-status:  ## Show Vagrant status for WEB02
	vagrant status

vm-destroy: ## Tear down Vagrant-managed WEB02 (interactive confirmation)
	vagrant destroy

plan:       ## Preview Terraform-generated inventory & Hiera changes
	$(TF) plan

up:         ## Step 1b - Generate Ansible inventory & Puppet Hiera (manual plan review)
	$(TF) apply

bootstrap:  ## Step 2 - Configure (publish Puppet code, sign web02, apply catalogs)
	$(ANS) playbooks/bootstrap.yml

deploy:     ## Step 3 - Deploy app (initial release 1.0 on web nodes)
	$(ANS) playbooks/deploy.yml

update:     ## Rolling update, one web node at a time (APP_VERSION=1.1)
	$(ANS) playbooks/rolling_update.yml $(if $(APP_VERSION),-e app_version=$(APP_VERSION),)

configure: bootstrap deploy status   ## Configure & deploy after Vagrant + Terraform

status:
	@$(TF) output

test:       ## Step 5 - Failure experiments (needs the 3-node cluster running)
	bash tests/run_all.sh

destroy:    ## Remove Terraform-generated files (manual plan review & confirmation)
	$(TF) destroy
