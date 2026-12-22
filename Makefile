# CLI toolkit del Lab. La memoria DuckDB è controllata da safe_connect
# (lab-connectors) via env DUCKDB_MEMORY_LIMIT (default 2GB); nei runner CI
# con RAM ridotta il pipeline imposta limiti conservativi.
# TOOLKIT_ALLOW_SCRIPT_SOURCE: serve per i dataset che usano source type
# "script" (partecipazioni, ordini-mepa, cataloghi) — il server CONSIP
# tronca i file grandi, lo script usa download chunked via Range requests.
TOOLKIT = toolkit
export TOOLKIT_ALLOW_SCRIPT_SOURCE := 1

# Selezione anni: vuoto = tutti gli anni configurati;
# "latest" = ultimo anno configurato per ogni dataset; oppure lista
# esplicita comma-separated (es. 2026,2025).
# In CI arriva dal reusable (input `years` -> DCL_PIPELINE_YEARS).
YEARS ?= $(DCL_PIPELINE_YEARS)
STEP ?= all

# --- Dataset del repo -------------------------------------------------------
# Convenzione (ADR-001, modello multi-dataset):
#   datasets/  = dataset principali (una dir per dataset, ognuna con dataset.yml)
#   support/   = anagrafiche/support dataset usati dai principali
DATASETS := $(shell find datasets -name dataset.yml 2>/dev/null | sort)
SUPPORT  := $(shell find support -name dataset.yml 2>/dev/null | sort)
COMPOSES := $(shell find compose -name dataset.yml 2>/dev/null | sort)

SUPPORT_BATCH := .tmp/support.txt
DATASET_BATCH := .tmp/datasets.txt
COMPOSE_BATCH := .tmp/compose.txt
CHECK_BATCH := .tmp/check.txt
YEAR_FLAG = $(if $(strip $(YEARS)),--years "$(strip $(YEARS))",)

config_for = $(firstword $(wildcard datasets/$(1)/dataset.yml compose/$(1)/dataset.yml support/$(1)/dataset.yml))

.PHONY: seeds run run-all run-batch run-raw run-clean run-mart run-compose \
        compose batch-all run/% status/% check clean clean-runs clean-temp \
        registry registry-write help FORCE

$(SUPPORT_BATCH): FORCE
	@mkdir -p .tmp
	@printf '%s\n' $(SUPPORT) > $@

$(DATASET_BATCH): FORCE
	@mkdir -p .tmp
	@printf '%s\n' $(DATASETS) > $@

$(COMPOSE_BATCH): FORCE
	@mkdir -p .tmp
	@printf '%s\n' $(COMPOSES) > $@

$(CHECK_BATCH): FORCE
	@mkdir -p .tmp
	@printf '%s\n' $(SUPPORT) $(DATASETS) $(COMPOSES) > $@

# --- Support seeds ----------------------------------------------------------

seeds: $(SUPPORT_BATCH)
	@if grep -q . $(SUPPORT_BATCH); then \
		$(TOOLKIT) run --batch $(SUPPORT_BATCH) --step all; \
	else \
		echo "Nessun support dataset"; \
	fi

# --- Dataset principali -----------------------------------------------------

run: $(DATASET_BATCH)
	@$(TOOLKIT) run --batch $(DATASET_BATCH) --step all $(YEAR_FLAG)

run-all: seeds run run-compose

# --- Compose ---------------------------------------------------------------

run-compose: $(COMPOSE_BATCH)
	@if grep -q . $(COMPOSE_BATCH); then \
		$(TOOLKIT) run --batch $(COMPOSE_BATCH) --step all; \
	else \
		echo "Nessun compose dataset"; \
	fi

compose: run-compose

# --- Batch selettivo -------------------------------------------------------

run-batch:
	@if [ -s batch.txt ]; then \
		$(TOOLKIT) run --batch batch.txt --step $(STEP) $(YEAR_FLAG); \
	else \
		echo "Nessun dataset da processare"; \
	fi

batch-all:
	@printf '%s\n' $(DATASETS) $(COMPOSES) > batch.txt
	@echo "📦 $$(grep -c . batch.txt) dataset in batch.txt"

# --- Fasi del batch --------------------------------------------------------
# Richiedono gli input del layer in locale (raw per clean, clean per mart).
run-raw: $(DATASET_BATCH)
	@$(TOOLKIT) run --batch $(DATASET_BATCH) --step raw $(YEAR_FLAG)

run-clean: $(DATASET_BATCH)
	@$(TOOLKIT) run --batch $(DATASET_BATCH) --step clean $(YEAR_FLAG)

run-mart: $(DATASET_BATCH)
	@$(TOOLKIT) run --batch $(DATASET_BATCH) --step mart $(YEAR_FLAG)

run/% run-%:
	@cfg="$(call config_for,$*)"; \
	test -n "$$cfg" || { echo "❌ Dataset '$*' non trovato"; exit 1; }; \
	$(TOOLKIT) run --config "$$cfg" $(YEAR_FLAG)

status/% status-%:
	@cfg="$(call config_for,$*)"; \
	test -n "$$cfg" || { echo "❌ Dataset '$*' non trovato"; exit 1; }; \
	$(TOOLKIT) inspect runs --config "$$cfg"

# --- Validazione config -------------------------------------------------------

check: $(CHECK_BATCH)
	@$(TOOLKIT) run preflight --batch $(CHECK_BATCH)

# --- Pulizia -----------------------------------------------------------------

clean:
	rm -rf out/data/_runs out/data/probe out/data/raw out/data/clean out/data/mart out/data/cross .tmp/ batch.txt

clean-runs:
	rm -rf out/data/_runs/

# Pulisce i CSV temporanei lasciati dallo script source type nelle dir dataset
clean-temp:
	find datasets -maxdepth 2 -name '*.csv' ! -name 'raw_input.csv' -delete 2>/dev/null || true

# --- Registry (artifact catalogo — dry-run di default) -----------------------

registry:
	$(TOOLKIT) registry build

registry-write:
	$(TOOLKIT) registry build --prefix open-consip --write

FORCE:

help:
	@echo "open-consip — Makefile (toolkit)"
	@echo ""
	@echo "  make check                       preflight aggregato (support + dataset + compose)"
	@echo "  make run-all                     seeds + batch dataset + compose"
	@echo "  make run                         batch dataset (senza seeds/compose)"
	@echo "  make run-compose | compose       batch compose"
	@echo "  make run-raw|run-clean|run-mart  batch dataset su un solo layer"
	@echo "  make run/<slug>                  pipeline di un dataset (es. run/consip-gare-asp)"
	@echo "  make status/<slug>               ultimo run e stato di un dataset"
	@echo "  make batch-all + run-batch       esecuzione selettiva da batch.txt"
	@echo "  make clean | clean-runs | clean-temp  pulizia output / run record / CSV temporanei"
	@echo "  make registry | registry-write   catalogo artifact"
	@echo ""
	@echo "Variabili: YEARS=latest|2026,2025  STEP=all|raw|clean|mart (run-batch)"
