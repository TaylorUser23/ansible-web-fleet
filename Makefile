TF      := terraform -chdir=terraform
COMPOSE := docker compose -f local-lab/docker-compose.yml
LB_URL   = http://$$($(TF) output -raw alb_dns_name)

.PHONY: help setup up deploy verify release down lab-up lab-deploy lab-verify lab-down lint

help:            ## List targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-12s %s\n", $$1, $$2}'

setup:           ## Install Ansible, linters and collections
	pip install -r requirements.txt
	ansible-galaxy collection install -r ansible/requirements.yml

# ---- AWS (costs money while it's up: run `make down` when done)
up:              ## Build the VPC, 8 EC2 instances and the ALB
	$(TF) init -upgrade
	$(TF) apply

deploy:          ## Configure all 8 servers with Ansible
	cd ansible && ansible-playbook site.yml

verify:          ## Check every server and the ALB
	cd ansible && ansible-playbook verify.yml -e lb_url=$(LB_URL)

release:         ## Roll out a new version: make release VERSION=v1.1.0
	cd ansible && ansible-playbook site.yml -e webserver_release=$(VERSION)
	cd ansible && ansible-playbook verify.yml -e lb_url=$(LB_URL) -e webserver_release=$(VERSION)

down:            ## Destroy everything in AWS
	$(TF) destroy

# ---- Local lab (free: 8 Docker containers + an nginx load balancer)
lab-up:          ## Start 8 bare Ubuntu containers + load balancer
	$(COMPOSE) up -d

lab-deploy:      ## Configure the containers with Ansible
	cd ansible && ansible-playbook -i inventories/local site.yml

lab-verify:      ## Check every container and the local load balancer
	cd ansible && ansible-playbook -i inventories/local verify.yml -e lb_url=http://localhost:8080

lab-down:        ## Remove the lab containers
	$(COMPOSE) down

lint:            ## ansible-lint (production profile) + terraform fmt
	cd ansible && ansible-lint --profile production site.yml verify.yml roles/
	terraform fmt -recursive terraform
