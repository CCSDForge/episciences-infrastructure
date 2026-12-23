# Variables
COMPOSE_FILE   := infra-system/docker-compose.yml
DOCKER_COMPOSE := docker compose -f $(COMPOSE_FILE)

SOLR_CONTAINER  := episciences-solr
ZK_HOST         := episciences-zoo:2181
CONFIGSETS_DIR  := /opt/configsets

# Default target
.DEFAULT_GOAL := help

.PHONY: help up network build restart down logs ps urls \
        db-import-indexing db-import-citations db-import-inbox db-import \
        solr-upload-config solr-create-collection solr-setup \
        bombadil-prepare bombadil-test bombadil-fuzz bombadil-inspect bombadil-shrink

help: ## Show this help message
	@echo "📦 Episciences Infrastructure"
	@echo ""
	@echo "Usage: make [target]"
	@echo ""
	@echo "Targets:"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-28s\033[0m %s\n", $$1, $$2}'
	@echo ""
	@$(MAKE) -s urls

urls: ## Show all service and application URLs
	@echo "🌐 Infrastructure services:"
	@echo "  🛠️  Traefik:             https://traefik.episciences.org/dashboard/"
	@echo "  🔍 Solr:                https://solr.episciences.org"
	@echo "  🐘 phpMyAdmin:          https://pma.episciences.org"
	@echo "  📧 Mailpit:             https://mailpit.episciences.org"
	@echo "  📊 SonarQube:           https://sonar.episciences.org"
	@echo ""
	@echo "🚀 Connected applications (start each project separately):"
	@echo "  📰 Journal platform:    https://dev.episciences.org"
	@echo "  📡 OAI-PMH endpoint:   https://oai-dev.episciences.org"
	@echo "  📡 OAI-PMH Next Gen:    https://oaing-dev.episciences.org"
	@echo "  🌍 Portal / data site:  https://data-dev.episciences.org"
	@echo "  📚 Citations service:   https://citations-dev.episciences.org"
	@echo "  🔌 Platform API:        https://api-dev.episciences.org"
	@echo "  🖥️  Manager front-end:   https://manager-ng-dev.episciences.org"
	@echo "  📥 COAR Notify Inbox:   https://inbox-dev.episciences.org"
	@echo ""
	@echo "💡 All domains must resolve to 127.0.0.1 in /etc/hosts"
	@echo "   TLS is terminated by Traefik (self-signed cert — accept browser warning)"

network: ## Create shared epi-network if it does not exist
	@docker network inspect epi-network > /dev/null 2>&1 \
		|| (docker network create epi-network && echo "✅ epi-network created")

up: network ## Start all containers in detached mode
	@if [ -f /proc/sys/vm/max_map_count ]; then \
		MAP_COUNT=$$(cat /proc/sys/vm/max_map_count); \
		if [ $$MAP_COUNT -lt 262144 ]; then \
			echo "\033[33m⚠️  [Warning] vm.max_map_count is $$MAP_COUNT, which is too low for SonarQube.\033[0m"; \
			echo "   Elasticsearch (embedded in SonarQube) will likely crash."; \
			echo "   Please run the following command on your host to increase it:"; \
			echo "   \033[36msudo sysctl -w vm.max_map_count=524288\033[0m"; \
			echo ""; \
		fi; \
	fi
	$(DOCKER_COMPOSE) up -d
	@$(MAKE) -s urls

build: ## Pull or rebuild services
	$(DOCKER_COMPOSE) pull

restart: ## Restart containers
	$(DOCKER_COMPOSE) restart

down: ## Stop and remove containers (with confirmation)
	@echo "Are you sure you want to stop and remove containers? [y/N] " && read ans && [ "$${ans:-N}" = "y" ]
	$(DOCKER_COMPOSE) down

logs: ## View output from containers
	$(DOCKER_COMPOSE) logs -f

ps: ## List containers
	$(DOCKER_COMPOSE) ps

# ─── MySQL ────────────────────────────────────────────────────────────────────
# Note: episciences and cas_users schemas/dev datasets are owned and loaded by
# CCSDForge/episciences (`make dev-setup` / `make load-dev-db`).

db-import-indexing: ## Import Solr indexing queue database (resets existing data)
	@echo "⏳ Importing indexing DB..."
	@docker exec -i episciences-db-indexing \
		mysql -u solr_index -psolr_index solr_index \
		< infra-system/mysql/solr/solr_index_queue.sql
	@echo "✅ indexing DB imported"

db-import-citations: ## Import citations database (resets existing data)
	@echo "⏳ Importing citations DB..."
	@docker exec -i episciences-db-citations \
		mysql -u 'epi-citations' -p'epi-citations' 'epi-citations' \
		< infra-system/mysql/citations/citations.sql
	@echo "✅ citations DB imported"

db-import-inbox: ## Create and import inbox database on db-episciences (resets existing data)
	@echo "⏳ Importing inbox DB..."
	@docker exec -i episciences-db-episciences \
		mysql -h 127.0.0.1 -u root -proot -e "CREATE DATABASE IF NOT EXISTS \`inbox-local\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; GRANT ALL PRIVILEGES ON \`inbox-local\`.* TO 'episciences'@'%'; FLUSH PRIVILEGES;"
	@docker exec -i episciences-db-episciences \
		mysql -h 127.0.0.1 -u root -proot inbox-local \
		< infra-system/mysql/inbox/inbox.schema.sql
	@echo "✅ inbox DB imported"

db-import: db-import-indexing db-import-citations db-import-inbox ## Import shared auxiliary databases (indexing, citations, inbox)

# ─── Solr ─────────────────────────────────────────────────────────────────────

solr-upload-config: ## Upload episciences configset to ZooKeeper
	@echo "⏳ Uploading episciences configset to ZooKeeper..."
	@docker exec $(SOLR_CONTAINER) \
		/opt/solr/bin/solr zk upconfig \
		-d $(CONFIGSETS_DIR)/episciences \
		-n episciences \
		-z $(ZK_HOST)
	@echo "✅ Configset uploaded"

solr-create-collection: ## Create episciences Solr collection (skips if already exists)
	@echo "⏳ Creating episciences Solr collection..."
	@docker exec $(SOLR_CONTAINER) \
		curl -sf "http://localhost:8983/solr/admin/collections?action=CREATE&name=episciences&numShards=1&replicationFactor=1&collection.configName=episciences" \
		> /dev/null \
		&& echo "✅ Collection created" \
		|| echo "⚠️  Collection may already exist — check http://localhost:8983/solr/#/~collections"

solr-setup: solr-upload-config solr-create-collection ## Upload configset and create Solr collection

# ─── Bombadil ─────────────────────────────────────────────────────────────────

BOMBADIL_IMAGE      ?= antithesishq/bombadil:0.9.0
BOMBADIL_ORIGIN     ?= https://dev.episciences.org/
BOMBADIL_WORKDIR    ?= $(CURDIR)/tmp/bombadil
BOMBADIL_SPECS_DIR  ?= $(BOMBADIL_WORKDIR)
BOMBADIL_DURATION   ?= 2m
BOMBADIL_RUN_LIMIT  ?= 30s
# Bombadil refuses to overwrite a trace: default names are unique per run
BOMBADIL_OUT        ?=
BOMBADIL_STAMP      := $(shell date +%Y%m%d-%H%M%S)
BOMBADIL_PORT       ?= 1073
BOMBADIL_TRACE_PATH  = $(if $(filter /%,$(TRACE)),$(TRACE),/work/$(TRACE))
# Compose resolves relative paths from infra-system/, so make them absolute first
bombadil_abs         = $(if $(filter /%,$(firstword $(1))),$(1),$(CURDIR)/$(1))
BOMBADIL_COMPOSE     = BOMBADIL_IMAGE="$(BOMBADIL_IMAGE)" \
	BOMBADIL_WORKDIR="$(call bombadil_abs,$(BOMBADIL_WORKDIR))" \
	BOMBADIL_SPECS_DIR="$(call bombadil_abs,$(BOMBADIL_SPECS_DIR))" \
	$(DOCKER_COMPOSE) --profile bombadil
# Run as the host user so that traces can be written whatever the host UID/GID
BOMBADIL_RUN         = $(BOMBADIL_COMPOSE) run --rm --user "$$(id -u):$$(id -g)" -e HOME=/tmp

bombadil-prepare: network ## Prepare Bombadil container (network, image pull, Traefik aliases, writable workdir)
	@mkdir -p "$(BOMBADIL_WORKDIR)"
	@if [ ! -w "$(BOMBADIL_WORKDIR)" ]; then \
		echo "Error: BOMBADIL_WORKDIR ($(BOMBADIL_WORKDIR)) is not writable by the current user"; \
		exit 1; \
	fi
	@if ! docker image inspect "$(BOMBADIL_IMAGE)" >/dev/null 2>&1; then \
		echo "Pulling Bombadil image ($(BOMBADIL_IMAGE))..."; \
		$(BOMBADIL_COMPOSE) pull bombadil; \
	fi
	@$(DOCKER_COMPOSE) up -d traefik

bombadil-test: bombadil-prepare ## Run Bombadil property-based browser test (BOMBADIL_ORIGIN, BOMBADIL_WORKDIR, BOMBADIL_SPECS_DIR, BOMBADIL_DURATION, BOMBADIL_OUT, SPEC, EXTRA_ARGS)
	$(BOMBADIL_RUN) \
		bombadil browser test --headless --no-sandbox \
		--time-limit="$(BOMBADIL_DURATION)" \
		--output-path="$(or $(BOMBADIL_OUT),/work/out-$(BOMBADIL_STAMP).bin)" \
		$(EXTRA_ARGS) "$(BOMBADIL_ORIGIN)" $(SPEC)

bombadil-fuzz: bombadil-prepare ## Run Bombadil property-based browser fuzz campaign (BOMBADIL_ORIGIN, BOMBADIL_WORKDIR, BOMBADIL_SPECS_DIR, BOMBADIL_DURATION, BOMBADIL_RUN_LIMIT, BOMBADIL_OUT, SPEC, EXTRA_ARGS)
	$(BOMBADIL_RUN) \
		bombadil browser fuzz --headless --no-sandbox \
		--time-limit-fuzz="$(BOMBADIL_DURATION)" \
		--time-limit-run="$(BOMBADIL_RUN_LIMIT)" \
		--output-path="$(or $(BOMBADIL_OUT),/work/out-$(BOMBADIL_STAMP).bin)" \
		$(EXTRA_ARGS) "$(BOMBADIL_ORIGIN)" $(SPEC)

bombadil-inspect: bombadil-prepare ## Launch Bombadil Inspect UI on a trace file (TRACE=out.bin or /work/out.bin, BOMBADIL_WORKDIR, BOMBADIL_PORT)
	@if [ -z "$(TRACE)" ]; then \
		echo "Error: TRACE parameter is required (e.g. TRACE=out.bin or TRACE=/work/out.bin)"; \
		exit 1; \
	fi
	$(BOMBADIL_RUN) \
		-p "127.0.0.1:$(BOMBADIL_PORT):$(BOMBADIL_PORT)" \
		bombadil browser inspect --port "$(BOMBADIL_PORT)" --no-open "$(BOMBADIL_TRACE_PATH)"

bombadil-shrink: bombadil-prepare ## Shrink a failing Bombadil trace (TRACE=out-0.bin or /work/out-0.bin, PROPERTY, SPEC, BOMBADIL_WORKDIR, BOMBADIL_SPECS_DIR, BOMBADIL_DURATION, BOMBADIL_OUT, EXTRA_ARGS)
	@if [ -z "$(TRACE)" ]; then \
		echo "Error: TRACE parameter is required (e.g. TRACE=out-0.bin or TRACE=/work/out-0.bin)"; \
		exit 1; \
	fi
	$(BOMBADIL_RUN) \
		bombadil browser shrink --headless --no-sandbox \
		--trace "$(BOMBADIL_TRACE_PATH)" \
		$(if $(PROPERTY),--property "$(PROPERTY)") \
		--time-limit="$(BOMBADIL_DURATION)" \
		--output-path="$(or $(BOMBADIL_OUT),/work/shrunk-$(BOMBADIL_STAMP).bin)" \
		$(EXTRA_ARGS) "$(BOMBADIL_ORIGIN)" $(SPEC)
