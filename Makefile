SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

# Uso: make plan CLOUD=aws ENV=staging LAYER=20-network
CLOUD ?=
ENV   ?=
LAYER ?=

ROOT := $(CURDIR)

# Una nube es cualquier carpeta de layers/ que tenga su plantilla _shared.
CLOUDS := $(patsubst layers/%/_shared/shared.tf.tmpl,%,$(wildcard layers/*/_shared/shared.tf.tmpl))

COMMON_VARS := $(ROOT)/envs/$(CLOUD)/common.tfvars
LAYER_DIR   := $(ROOT)/layers/$(CLOUD)/$(LAYER)
VAR_FILE    := $(ROOT)/envs/$(CLOUD)/$(ENV)/$(LAYER).tfvars
PLAN_FILE   := $(ENV).tfplan

# Lee un valor `clave = "valor"` de envs/<nube>/common.tfvars (única fuente del proyecto y de la
# cuenta o proyecto de la nube).
tfvar = $(shell sed -nE 's/^[[:space:]]*$(1)[[:space:]]*=[[:space:]]*"([^"]*)".*/\1/p' $(COMMON_VARS) 2>/dev/null)

# --- Backend de cada nube ------------------------------------------------------------------------
# Cada bloque define el bucket de state, los argumentos de `terraform init` y cómo se reconoce que
# common.tfvars ya no tiene el placeholder. El state siempre queda en <ENV>/<LAYER>, así que nunca
# se apunta al state de otro ambiente por error.

ifeq ($(CLOUD),aws)
PROJECT      := $(call tfvar,project)
ACCOUNT_ID   := $(call tfvar,aws_account_id)
STATE_REGION ?= $(call tfvar,aws_region)
STATE_BUCKET ?= $(PROJECT)-tfstate-$(ACCOUNT_ID)-$(STATE_REGION)
BACKEND_ARGS  = -backend-config=$(ROOT)/envs/aws/backend.s3.tfbackend \
                -backend-config="bucket=$(STATE_BUCKET)" \
                -backend-config="region=$(STATE_REGION)" \
                -backend-config="key=$(ENV)/$(LAYER)/terraform.tfstate"
ID_VALUE := $(ACCOUNT_ID)
ID_REGEX := ^[0-9]{12}$$
ID_HINT  := Pon tu aws_account_id en envs/aws/common.tfvars
endif

ifeq ($(CLOUD),gcp)
PROJECT        := $(call tfvar,project)
GCP_PROJECT_ID := $(call tfvar,gcp_project_id)
STATE_BUCKET   ?= $(PROJECT)-tfstate-$(GCP_PROJECT_ID)
BACKEND_ARGS    = -backend-config="bucket=$(STATE_BUCKET)" \
                  -backend-config="prefix=$(ENV)/$(LAYER)"
ID_VALUE := $(GCP_PROJECT_ID)
ID_REGEX := ^[a-z][a-z0-9-]{4,28}[a-z0-9]$$
ID_HINT  := Pon tu gcp_project_id en envs/gcp/common.tfvars
endif

# Cada ambiente usa su propio TF_DATA_DIR dentro de la capa: cambiar de ENV nunca reutiliza el
# backend inicializado de otro ambiente. scope y layer salen de ENV/LAYER, no de los tfvars.
TF      := TF_DATA_DIR=$(LAYER_DIR)/.terraform/$(ENV) terraform -chdir=$(LAYER_DIR)
TF_VARS := -var-file=$(COMMON_VARS) -var-file=$(VAR_FILE) -var=scope=$(ENV) -var=layer=$(LAYER)

# Las revisiones (validate, test, ...) recorren todas las nubes; con CLOUD=<nube> solo esa.
SEL     := $(if $(CLOUD),$(CLOUD),*)
LAYERS  := $(patsubst %/shared.tf,%,$(wildcard layers/$(SEL)/*/shared.tf))
MODULES := $(patsubst %/versions.tf,%,$(wildcard modules/$(SEL)/*/versions.tf))
TESTED  := $(patsubst %/tests/,%,$(wildcard modules/$(SEL)/*/tests/ layers/$(SEL)/*/tests/))

.PHONY: help guard-cloud guard init plan apply output bootstrap-local-init new-layer sync-shared \
        shared-check fmt fmt-check validate lint test tfvars-check lock check

help: ## Muestra esta ayuda
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-22s %s\n", $$1, $$2}'
	@echo; echo "  Nubes disponibles: $(CLOUDS)"

guard-cloud:
	@test -n "$(CLOUD)" || { echo "Falta CLOUD ($(CLOUDS))"; exit 1; }
	@test -f "layers/$(CLOUD)/_shared/shared.tf.tmpl" || { echo "Nube desconocida: $(CLOUD). Disponibles: $(CLOUDS)"; exit 1; }
	@test -n "$(ID_REGEX)" || { echo "El Makefile no tiene un bloque de backend para $(CLOUD)"; exit 1; }

guard: guard-cloud
	@test -n "$(ENV)"       || { echo "Falta ENV (global|regional|development|staging|production)"; exit 1; }
	@test -n "$(LAYER)"     || { echo "Falta LAYER (p. ej. 20-network)"; exit 1; }
	@test -d "$(LAYER_DIR)" || { echo "No existe layers/$(CLOUD)/$(LAYER)"; exit 1; }
	@test -f "$(VAR_FILE)"  || { echo "No existe envs/$(CLOUD)/$(ENV)/$(LAYER).tfvars"; exit 1; }
	@[[ "$(ID_VALUE)" =~ $(ID_REGEX) ]] || { echo "$(ID_HINT)"; exit 1; }

init: guard ## terraform init de CLOUD/ENV/LAYER (MIGRATE=1 para mover el state al backend)
	$(TF) init -input=false $(BACKEND_ARGS) $(if $(MIGRATE),-migrate-state,)

plan: guard ## terraform plan de CLOUD/ENV/LAYER y guarda el plan
	$(TF) plan -input=false $(TF_VARS) -out=$(PLAN_FILE)

apply: guard ## Aplica exactamente el plan que guardó `make plan`
	@test -f "$(LAYER_DIR)/$(PLAN_FILE)" || { echo "Primero: make plan CLOUD=$(CLOUD) ENV=$(ENV) LAYER=$(LAYER)"; exit 1; }
	$(TF) apply -input=false $(PLAN_FILE)
	@rm -f "$(LAYER_DIR)/$(PLAN_FILE)"

output: guard ## terraform output de CLOUD/ENV/LAYER
	$(TF) output

bootstrap-local-init: guard-cloud ## Primer init de 00-bootstrap con backend local (ver local_backend_override.tf.example)
	@test -f layers/$(CLOUD)/00-bootstrap/local_backend_override.tf || { echo "Copia antes layers/$(CLOUD)/00-bootstrap/local_backend_override.tf.example a local_backend_override.tf"; exit 1; }
	TF_DATA_DIR=$(ROOT)/layers/$(CLOUD)/00-bootstrap/.terraform/global terraform -chdir=$(ROOT)/layers/$(CLOUD)/00-bootstrap init -input=false

new-layer: guard-cloud ## Crea layers/$(CLOUD)/$(LAYER) con shared.tf y archivos vacíos
	@test -n "$(LAYER)" || { echo "Falta LAYER"; exit 1; }
	@[[ "$(LAYER)" =~ ^[0-9]{2}-[a-z0-9-]+$$ ]] || { echo "LAYER debe verse como 20-network"; exit 1; }
	@test ! -e "layers/$(CLOUD)/$(LAYER)" || { echo "layers/$(CLOUD)/$(LAYER) ya existe"; exit 1; }
	mkdir -p layers/$(CLOUD)/$(LAYER)
	cp layers/$(CLOUD)/_shared/shared.tf.tmpl layers/$(CLOUD)/$(LAYER)/shared.tf
	touch layers/$(CLOUD)/$(LAYER)/{main,variables,outputs}.tf

sync-shared: ## Copia layers/<nube>/_shared/shared.tf.tmpl a cada capa de esa nube como shared.tf
	@for d in layers/$(SEL)/*/; do d=$${d%/}; [ "$${d##*/}" = "_shared" ] && continue; cp "$${d%/*}/_shared/shared.tf.tmpl" "$$d/shared.tf"; echo "synced $$d/shared.tf"; done

shared-check: ## Falla si algún shared.tf no coincide con la plantilla de su nube
	@for d in $(LAYERS); do cmp -s "$${d%/*}/_shared/shared.tf.tmpl" $$d/shared.tf || { echo "$$d/shared.tf no coincide con la plantilla: corre make sync-shared"; exit 1; }; done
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

test: ## terraform test de módulos y capas que tienen tests/ (provider mockeado, sin credenciales)
	@for d in $(TESTED); do \
	  echo "==> test $$d"; \
	  TF_DATA_DIR=$(ROOT)/$$d/.terraform/_test terraform -chdir=$(ROOT)/$$d init -input=false -backend=false >/dev/null; \
	  TF_DATA_DIR=$(ROOT)/$$d/.terraform/_test terraform -chdir=$(ROOT)/$$d test -no-color; \
	done

tfvars-check: ## Plan (contra mocks) de cada capa con cada envs/<nube>/<scope>/<capa>.tfvars
	@for d in $(patsubst %/tests/tfvars/,%,$(wildcard layers/$(SEL)/*/tests/tfvars/)); do \
	  layer=$${d##*/}; cloud=$${d%/*}; cloud=$${cloud#layers/}; \
	  TF_DATA_DIR=$(ROOT)/$$d/.terraform/_test terraform -chdir=$(ROOT)/$$d init -input=false -backend=false >/dev/null; \
	  for f in envs/$$cloud/*/$$layer.tfvars; do \
	    env=$$(basename $$(dirname $$f)); \
	    printf '==> tfvars %-5s %-12s %-16s ' "$$cloud" "$$env" "$$layer"; \
	    if out=$$(TF_DATA_DIR=$(ROOT)/$$d/.terraform/_test terraform -chdir=$(ROOT)/$$d test -no-color -test-directory=tests/tfvars \
	        -var-file=$(ROOT)/envs/$$cloud/common.tfvars -var-file=$(ROOT)/$$f -var=scope=$$env -var=layer=$$layer 2>&1); then \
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
