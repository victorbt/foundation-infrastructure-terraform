SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

# Uso: make plan ENV=staging LAYER=20-network
ENV   ?=
LAYER ?=

ROOT        := $(CURDIR)
COMMON_VARS := $(ROOT)/envs/common.tfvars
BACKEND_CFG := $(ROOT)/envs/backend.s3.tfbackend
SHARED_TMPL := $(ROOT)/layers/_shared/shared.tf.tmpl

# Lee un valor `clave = "valor"` de envs/common.tfvars (única fuente del proyecto, cuenta y región).
tfvar = $(shell sed -nE 's/^[[:space:]]*$(1)[[:space:]]*=[[:space:]]*"([^"]*)".*/\1/p' $(COMMON_VARS))

PROJECT      := $(call tfvar,project)
ACCOUNT_ID   := $(call tfvar,aws_account_id)
STATE_REGION ?= $(call tfvar,aws_region)
STATE_BUCKET ?= $(PROJECT)-tfstate-$(ACCOUNT_ID)-$(STATE_REGION)

LAYER_DIR := $(ROOT)/layers/$(LAYER)
VAR_FILE  := $(ROOT)/envs/$(ENV)/$(LAYER).tfvars
STATE_KEY := $(ENV)/$(LAYER)/terraform.tfstate
PLAN_FILE := $(ENV).tfplan

# Cada ambiente usa su propio TF_DATA_DIR dentro de la capa: cambiar de ENV nunca reutiliza el
# backend inicializado de otro ambiente. scope y layer salen de ENV/LAYER, no de los tfvars.
TF      := TF_DATA_DIR=$(LAYER_DIR)/.terraform/$(ENV) terraform -chdir=$(LAYER_DIR)
TF_VARS := -var-file=$(COMMON_VARS) -var-file=$(VAR_FILE) -var=scope=$(ENV) -var=layer=$(LAYER)

LAYERS  := $(patsubst %/shared.tf,%,$(wildcard layers/*/shared.tf))
MODULES := $(patsubst %/versions.tf,%,$(wildcard modules/*/versions.tf))
TESTED  := $(patsubst %/tests/,%,$(wildcard modules/*/tests/ layers/*/tests/))

.PHONY: help guard init plan apply output bootstrap-local-init new-layer sync-shared shared-check \
        fmt fmt-check validate lint test tfvars-check lock check

help: ## Muestra esta ayuda
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-22s %s\n", $$1, $$2}'

guard:
	@test -n "$(ENV)"       || { echo "Falta ENV (global|regional|development|staging|production)"; exit 1; }
	@test -n "$(LAYER)"     || { echo "Falta LAYER (p. ej. 20-network)"; exit 1; }
	@test -d "$(LAYER_DIR)" || { echo "No existe layers/$(LAYER)"; exit 1; }
	@test -f "$(VAR_FILE)"  || { echo "No existe envs/$(ENV)/$(LAYER).tfvars"; exit 1; }
	@[[ "$(ACCOUNT_ID)" =~ ^[0-9]{12}$$ ]] || { echo "Pon tu aws_account_id en envs/common.tfvars"; exit 1; }

init: guard ## terraform init de ENV/LAYER (MIGRATE=1 para mover el state al backend)
	$(TF) init -input=false \
	  -backend-config=$(BACKEND_CFG) \
	  -backend-config="bucket=$(STATE_BUCKET)" \
	  -backend-config="region=$(STATE_REGION)" \
	  -backend-config="key=$(STATE_KEY)" \
	  $(if $(MIGRATE),-migrate-state,)

plan: guard ## terraform plan de ENV/LAYER y guarda el plan
	$(TF) plan -input=false $(TF_VARS) -out=$(PLAN_FILE)

apply: guard ## Aplica exactamente el plan que guardó `make plan`
	@test -f "$(LAYER_DIR)/$(PLAN_FILE)" || { echo "Primero: make plan ENV=$(ENV) LAYER=$(LAYER)"; exit 1; }
	$(TF) apply -input=false $(PLAN_FILE)
	@rm -f "$(LAYER_DIR)/$(PLAN_FILE)"

output: guard ## terraform output de ENV/LAYER
	$(TF) output

bootstrap-local-init: ## Primer init de 00-bootstrap con backend local (ver local_backend_override.tf.example)
	@test -f layers/00-bootstrap/local_backend_override.tf || { echo "Copia antes layers/00-bootstrap/local_backend_override.tf.example a local_backend_override.tf"; exit 1; }
	TF_DATA_DIR=$(ROOT)/layers/00-bootstrap/.terraform/global terraform -chdir=$(ROOT)/layers/00-bootstrap init -input=false

new-layer: ## Crea layers/$(LAYER) con shared.tf y archivos vacíos
	@test -n "$(LAYER)" || { echo "Falta LAYER"; exit 1; }
	@[[ "$(LAYER)" =~ ^[0-9]{2}-[a-z0-9-]+$$ ]] || { echo "LAYER debe verse como 20-network"; exit 1; }
	@test ! -e "layers/$(LAYER)" || { echo "layers/$(LAYER) ya existe"; exit 1; }
	mkdir -p layers/$(LAYER)
	cp $(SHARED_TMPL) layers/$(LAYER)/shared.tf
	touch layers/$(LAYER)/{main,variables,outputs}.tf

sync-shared: ## Copia layers/_shared/shared.tf.tmpl a cada capa como shared.tf
	@for d in layers/*/; do d=$${d%/}; [ "$$d" = "layers/_shared" ] && continue; cp $(SHARED_TMPL) "$$d/shared.tf"; echo "synced $$d/shared.tf"; done

shared-check: ## Falla si algún shared.tf no coincide con la plantilla
	@for d in $(LAYERS); do cmp -s $(SHARED_TMPL) $$d/shared.tf || { echo "$$d/shared.tf no coincide con la plantilla: corre make sync-shared"; exit 1; }; done
	@echo "shared.tf OK en $(words $(LAYERS)) capas"

fmt: ## Formatea todo el repo
	terraform fmt -recursive

fmt-check: ## Falla si algo no está formateado
	terraform fmt -recursive -check -diff

validate: ## terraform validate de todas las capas y módulos (sin backend)
	@for d in $(LAYERS) $(MODULES); do \
	  echo "==> validate $$d"; \
	  TF_DATA_DIR=$(ROOT)/$$d/.terraform/_validate terraform -chdir=$(ROOT)/$$d init -input=false -backend=false >/dev/null; \
	  TF_DATA_DIR=$(ROOT)/$$d/.terraform/_validate terraform -chdir=$(ROOT)/$$d validate -no-color; \
	done

lint: ## tflint en todo el repo
	tflint --init --config=$(ROOT)/.tflint.hcl
	tflint --recursive --config=$(ROOT)/.tflint.hcl

test: ## terraform test de módulos y capas que tienen tests/ (provider mockeado, sin AWS)
	@for d in $(TESTED); do \
	  echo "==> test $$d"; \
	  TF_DATA_DIR=$(ROOT)/$$d/.terraform/_test terraform -chdir=$(ROOT)/$$d init -input=false -backend=false >/dev/null; \
	  TF_DATA_DIR=$(ROOT)/$$d/.terraform/_test terraform -chdir=$(ROOT)/$$d test -no-color; \
	done

tfvars-check: ## Plan (contra mocks) de cada capa con cada envs/<scope>/<capa>.tfvars
	@for d in $(patsubst %/tests/tfvars/,%,$(wildcard layers/*/tests/tfvars/)); do \
	  layer=$${d#layers/}; \
	  TF_DATA_DIR=$(ROOT)/$$d/.terraform/_test terraform -chdir=$(ROOT)/$$d init -input=false -backend=false >/dev/null; \
	  for f in envs/*/$$layer.tfvars; do \
	    env=$$(basename $$(dirname $$f)); \
	    printf '==> tfvars %-12s %-16s ' "$$env" "$$layer"; \
	    if out=$$(TF_DATA_DIR=$(ROOT)/$$d/.terraform/_test terraform -chdir=$(ROOT)/$$d test -no-color -test-directory=tests/tfvars \
	        -var-file=$(COMMON_VARS) -var-file=$(ROOT)/$$f -var=scope=$$env -var=layer=$$layer 2>&1); then \
	      echo ok; \
	    else \
	      echo FAIL; echo "$$out"; exit 1; \
	    fi; \
	  done; \
	done

lock: ## Regenera .terraform.lock.hcl de las capas para macOS y Linux (CI)
	@for d in $(LAYERS); do \
	  echo "==> lock $$d"; \
	  TF_DATA_DIR=$(ROOT)/$$d/.terraform/_validate terraform -chdir=$(ROOT)/$$d providers lock -platform=darwin_arm64 -platform=linux_amd64; \
	done

check: fmt-check shared-check validate lint test tfvars-check ## Todo lo que corre el CI en un PR
