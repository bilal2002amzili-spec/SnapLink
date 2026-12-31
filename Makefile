# Infrastructure Azure de SnapLink. À lancer depuis WSL ; voir infra/README.md.
# Terraform demande confirmation avant d'agir, sauf avec AUTO=1.
SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c
.ONESHELL:
.DEFAULT_GOAL := help
.PHONY: help check bootstrap github plan infra kubeconfig configure deploy monitoring grafana up down rebuild stop start

BOOTSTRAP := infra/terraform/bootstrap
INFRA := infra/terraform/infra
CLUSTER := -g snaplink-infra -n snaplink
export KUBECONFIG := $(CURDIR)/infra/.kubeconfig
ifndef ARM_SUBSCRIPTION_ID
ARM_SUBSCRIPTION_ID := $(shell az account show --query id -o tsv 2>/dev/null)
endif
export ARM_SUBSCRIPTION_ID
APPROVE := $(if $(AUTO),-auto-approve)

# Même calcul que dans bootstrap/main.tf.
STATE := snaplinktf$(shell printf %s "$(ARM_SUBSCRIPTION_ID)" | sha256sum | cut -c1-10)
backend = -backend-config=storage_account_name=$(STATE) -backend-config=container_name=tfstate \
	-backend-config=use_azuread_auth=true -backend-config=key=$(1).tfstate

# Image à déployer : dernier commit de main, publié sur GHCR par la CI.
IMAGE_TAG ?= $(shell git rev-parse origin/main)

help: ## Affiche cette aide
	@grep -hE '^[a-z]+:.*##' $(MAKEFILE_LIST) | sed -E 's/:.*## /\t/' | expand -t 14

check:
	@[ -n "$(ARM_SUBSCRIPTION_ID)" ] || { echo "Connecte-toi d'abord : az login --use-device-code"; exit 1; }

bootstrap: check ## Crée le socle permanent (une seule fois)
	infra/bootstrap.sh $(call backend,bootstrap)

github: check ## Affiche les variables à créer dans GitHub (aucun secret)
	terraform -chdir=$(BOOTSTRAP) init -input=false -reconfigure $(call backend,bootstrap) > /dev/null
	echo "Variables du dépôt :"
	echo "  AZURE_TENANT_ID=$$(az account show --query tenantId -o tsv)"
	echo "  AZURE_SUBSCRIPTION_ID=$(ARM_SUBSCRIPTION_ID)"
	echo "  BASE_DOMAIN=$$(terraform -chdir=$(BOOTSTRAP) output -json infra_inputs | jq -r .ingress_ip.address).sslip.io"
	echo "Variable AZURE_CLIENT_ID de chaque environnement :"
	terraform -chdir=$(BOOTSTRAP) output -json github_client_ids | jq -r 'to_entries[] | "  \(.key) : \(.value)"'

$(INFRA)/bootstrap.auto.tfvars.json: check
	terraform -chdir=$(BOOTSTRAP) init -input=false -reconfigure $(call backend,bootstrap) > /dev/null
	terraform -chdir=$(BOOTSTRAP) output -json infra_inputs > $@.tmp
	mv $@.tmp $@
	terraform -chdir=$(INFRA) init -input=false -reconfigure $(call backend,infra)

plan: $(INFRA)/bootstrap.auto.tfvars.json ## Montre ce que "make up" changerait
	terraform -chdir=$(INFRA) plan -input=false

infra: $(INFRA)/bootstrap.auto.tfvars.json
	terraform -chdir=$(INFRA) apply -input=false $(APPROVE)

kubeconfig: check
	az aks get-credentials $(CLUSTER) --file "$$KUBECONFIG" --overwrite-existing
	kubelogin convert-kubeconfig -l azurecli
	# Le rôle administrateur met parfois quelques minutes à être actif.
	for i in $$(seq 40); do
	  kubectl auth can-i create namespaces > /dev/null 2>&1 && exit 0
	  echo "Droits pas encore actifs ($$i/40)"; sleep 15
	done
	exit 1

configure: kubeconfig ## Configure le cluster avec Ansible
	terraform -chdir=$(INFRA) output -json ansible_vars > infra/ansible/generated.json
	ansible-playbook -i localhost, infra/ansible/playbook.yml -e @infra/ansible/generated.json

deploy: kubeconfig ## Déploie l'application dans dev, recette et prod
	domain=$$(terraform -chdir=$(INFRA) output -raw base_domain)
	for env in dev recette prod; do
	  deploy/deploy.sh $$env $(IMAGE_TAG) $$env.$$domain
	done

monitoring: kubeconfig ## Installe Prometheus, Grafana, Alertmanager et Loki
	terraform -chdir=$(INFRA) output -json ansible_vars > infra/ansible/generated.json
	ansible-playbook -i localhost, infra/ansible/monitoring.yml -e @infra/ansible/generated.json

grafana: ## Ouvre Grafana sur http://localhost:3000
	@echo "Utilisateur : admin"
	echo "Mot de passe : voir le fichier ~/.config/snaplink/grafana-admin"
	kubectl port-forward -n monitoring svc/grafana 3000:80

up: ## Crée tout : cluster, configuration, application et supervision
	$(MAKE) infra
	$(MAKE) configure
	$(MAKE) deploy
	$(MAKE) monitoring

down: $(INFRA)/bootstrap.auto.tfvars.json ## Détruit le cluster et ses données, garde le socle
	terraform -chdir=$(INFRA) destroy -input=false $(APPROVE)

rebuild: ## Détruit puis recrée tout, sans confirmation
	$(MAKE) down AUTO=1
	$(MAKE) up AUTO=1

stop: check ## Arrête le cluster pour économiser, garde les données
	az aks stop $(CLUSTER)

start: check ## Redémarre le cluster
	az aks start $(CLUSTER)
