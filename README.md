# Episciences Infrastructure

[![Tests](https://github.com/CCSDForge/episciences-infrastructure/actions/workflows/tests.yml/badge.svg)](https://github.com/CCSDForge/episciences-infrastructure/actions/workflows/tests.yml)
[![Lint](https://github.com/CCSDForge/episciences-infrastructure/actions/workflows/lint.yml/badge.svg)](https://github.com/CCSDForge/episciences-infrastructure/actions/workflows/lint.yml)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![Renovate](https://img.shields.io/badge/renovate-enabled-brightgreen.svg)](https://renovatebot.com)

This repository contains the shared infrastructure configuration for the [Episciences](https://www.episciences.org/) platform.

## Project Structure

*   **`infra-system/`**: Docker Compose configuration for shared infrastructure (Traefik, Solr, MySQL 8.4, Mailpit, phpMyAdmin, SonarQube).
*   **`.github/workflows/`**: Global CI/CD pipelines (Tests, Lint, CodeQL).

## Architecture & Schema Ownership

This repository provides **shared infrastructure engines and networking** for the Episciences ecosystem; application repositories own their own database schemas and migrations.

| Repository | Responsibility |
| :--- | :--- |
| **`episciences-infrastructure`** *(this repository)* | Creates `epi-network` and runs shared services: **MySQL 8.4 LTS** (`db-episciences`, `db-auth`, `db-indexing`, `epi-citations-db`), Apache Solr + ZooKeeper, Traefik, Mailpit, phpMyAdmin, and SonarQube. Initializes auxiliary databases (`solr_index`, `epi-citations`, `inbox-local`). |
| **[CCSDForge/episciences](https://github.com/CCSDForge/episciences)** | Runs the main web/PHP containers and **owns the `episciences` and `cas_users` schemas, SQL migrations, and dev datasets**, loaded via `make dev-setup` / `make load-dev-db`. |

> The `db-episciences` and `db-auth` containers automatically create their empty databases and users from `mysql.env` on first start; populate them from `CCSDForge/episciences` (`make dev-setup` or `make load-dev-db`).

## Infrastructure (Root)

The root directory contains shared infrastructure configuration managed via a global `Makefile`.

### First-time Setup

```bash
make up          # creates epi-network, starts all containers (MySQL 8.4, Solr, Traefik, Mailpit, phpMyAdmin, SonarQube)
make db-import   # import shared auxiliary databases (indexing, citations, inbox)
make solr-setup  # upload configset to ZooKeeper + create Solr collection
```

Then initialize the `episciences` and `cas_users` schemas from [CCSDForge/episciences](https://github.com/CCSDForge/episciences) (`make dev-setup` or `make load-dev-db`).

### Key Commands

| Command | Description |
| :--- | :--- |
| `make up` | Create `epi-network` if absent, start all containers |
| `make network` | Create shared `epi-network` only |
| `make down` | Stop and remove containers |
| `make build` | Pull or rebuild infrastructure services |
| `make restart` | Restart infrastructure containers |
| `make logs` | View output from containers |
| `make ps` | List running containers |
| `make urls` | Show local service URLs |
| `make db-import` | Import shared auxiliary databases (`indexing`, `citations`, `inbox`) |
| `make db-import-indexing` | Import Solr indexing queue DB only |
| `make db-import-citations` | Import citations DB only |
| `make db-import-inbox` | Import inbox DB only |
| `make solr-upload-config` | Upload episciences configset to ZooKeeper |
| `make solr-create-collection` | Create Solr collection `episciences` |
| `make solr-setup` | Upload configset + create collection |
| `make bombadil-prepare` | Ensure `epi-network`, Bombadil image, Traefik, and writable workdir are ready |
| `make bombadil-fuzz` | Run Bombadil property-based browser fuzz campaign (auto-prepares container) |
| `make bombadil-test` | Run a single Bombadil browser test run (on-demand profile) |
| `make bombadil-inspect` | Open Bombadil Inspect web UI for a binary trace file |
| `make bombadil-shrink` | Shrink a failing Bombadil trace to a smaller reproducer |

### Service URLs (Local Development)

All URLs use HTTPS with Traefik's auto-signed certificate (browser will show a security warning — click "Advanced > Proceed").

| Service | URL | Notes |
| :--- | :--- | :--- |
| Traefik Dashboard | https://traefik.episciences.org/dashboard/ | Proxy routing overview |
| Solr | https://solr.episciences.org | Search index admin |
| Mailpit | https://mailpit.episciences.org | Local SMTP & email catch-all UI |
| phpMyAdmin | https://pma.episciences.org | MySQL 8.4 admin (all 4 DBs) |
| SonarQube | https://sonar.episciences.org | Code quality & security dashboard |

### Connected Applications

The following projects connect to this infrastructure via the shared `epi-network` Docker network.
Start this infra first (`make up`) before starting any application.

| Application | Repository | Dev URL | Description |
| :--- | :--- | :--- | :--- |
| episciences-gpl | CCSDForge/episciences | https://dev.episciences.org | Main journal platform |
| episciences-gpl | CCSDForge/episciences | https://manager-dev.episciences.org/dev/ | Journal manager (legacy) |
| episciences-gpl | CCSDForge/episciences | https://oai-dev.episciences.org | OAI-PMH endpoint |
| episciences-oai | CCSDForge/episciences-oai | https://oaing-dev.episciences.org | OAI-PMH Next Gen endpoint |
| episciences-gpl | CCSDForge/episciences | https://data-dev.episciences.org | Portal / data site |
| episciences-citations | CCSDForge/episciences-citations | https://citations-dev.episciences.org | Bibliographic references service |
| episciences-api | CCSDForge/episciences-api | https://api-dev.episciences.org | Platform REST API |
| episciences-manager-ng | CCSDForge/episciences-manager-ng | https://manager-ng-dev.episciences.org | Journal manager front-end |
| coar-notify-inbox | ccsd/coar-notify-inbox | https://inbox-dev.episciences.org | COAR Notify LDN Inbox |

## SonarQube Setup & Analysis

SonarQube is integrated to analyze code quality and security of local projects.

### System Configuration (Linux Host)
Since SonarQube embeds Elasticsearch, you must increase the virtual memory map count on your host machine:
```bash
sudo sysctl -w vm.max_map_count=524288
```
To make this setting persistent, add `vm.max_map_count=524288` to `/etc/sysctl.conf`.

### Default Credentials
*   **URL**: [https://sonar.episciences.org](https://sonar.episciences.org) (or [http://localhost:9000](http://localhost:9000))
*   **Login / Password**: `admin` / `admin` (you will be prompted to change it on first login).

### Analyzing other local Docker projects
To send reports from other local projects running inside Docker to this SonarQube instance, you have two options:

#### Option A: Using the shared `epi-network` Docker network (Recommended)
Attach the scanner container of the target project to the `epi-network` network.

1. Declare the external network in your project's `docker-compose.yml`:
   ```yaml
   networks:
     epi-network:
       external: true
   ```
2. Configure your scanner service to connect to the SonarQube server using its container name:
   ```yaml
   services:
     sonar-scanner:
       image: sonarsource/sonar-scanner-cli
       networks:
         - epi-network
       command: >
         sonar-scanner
         -Dsonar.host.url=http://episciences-sonarqube:9000
         -Dsonar.projectKey=my-project-key
         -Dsonar.sources=.
   ```

#### Option B: Connecting via the host gateway
If the scanner container runs outside `epi-network`, you can direct it to the host machine's port `9000` via the Docker host gateway:
```bash
sonar-scanner -Dsonar.host.url=http://host.docker.internal:9000 -Dsonar.projectKey=my-project-key -Dsonar.sources=.
```
*Note: Under Linux, ensure that the container configuration includes `extra_hosts: ["host.docker.internal:host-gateway"]` to resolve the host gateway.*

### `/etc/hosts` entries

Add all of the following to `/etc/hosts` to resolve local dev domains:

```
127.0.0.1 traefik.episciences.org
127.0.0.1 solr.episciences.org
127.0.0.1 mailpit.episciences.org
127.0.0.1 pma.episciences.org
127.0.0.1 sonar.episciences.org
127.0.0.1 dev.episciences.org
127.0.0.1 manager-dev.episciences.org
127.0.0.1 oai-dev.episciences.org
127.0.0.1 oaing-dev.episciences.org
127.0.0.1 data-dev.episciences.org
127.0.0.1 citations-dev.episciences.org
127.0.0.1 api-dev.episciences.org
127.0.0.1 manager-ng-dev.episciences.org
127.0.0.1 inbox-dev.episciences.org
```

## Bombadil (Property-Based UI Testing)

Bombadil (`antithesishq/bombadil:0.9.0`) is provided as an on-demand Compose service (`profiles: ["bombadil"]`) so it does not consume resources during normal `make up` usage. It is shared across all Episciences web front-ends on `epi-network`.

All `make bombadil-*` targets depend on `bombadil-prepare`, which automatically creates `epi-network` if absent, pulls the Bombadil image if missing locally (override with `BOMBADIL_IMAGE`), starts `episciences-traefik` or recreates it if its configuration changed, and checks that `BOMBADIL_WORKDIR` is writable.

Traces get a unique timestamped name by default (`out-<timestamp>.bin`, `shrunk-<timestamp>.bin`). Bombadil refuses to overwrite an existing trace, so use a new name each time if you set `BOMBADIL_OUT`.

### Networking & TLS
- Traefik exposes DNS aliases on `epi-network` for `dev.episciences.org`, `manager-dev.episciences.org`, `data-dev.episciences.org`, `manager-ng-dev.episciences.org`, `citations-dev.episciences.org`, `inbox-dev.episciences.org`, `api-dev.episciences.org`, `oai-dev.episciences.org`, and `oaing-dev.episciences.org`, so Bombadil reaches them directly without `--network=host` or `/etc/hosts`.
- Because `bombadil browser test`/`fuzz` in `0.9.0` does not accept `--browser-option`, the service wraps `/bin/chromium` using `BOMBADIL_CHROMIUM_ARGS` (default: `--ignore-certificate-errors`) to accept Traefik's self-signed dev certificate.
- Two volumes are mounted: `BOMBADIL_WORKDIR` -> `/work` (writable, for binary trace files) and `BOMBADIL_SPECS_DIR` -> `/specs:ro` (read-only, for TypeScript/JavaScript specifications). Relative paths are resolved from the repository root. The `make` targets run the container with your own UID/GID, so traces belong to you.

### Multi-Project Usage Examples

```bash
# Journal platform (episciences-gpl)
make bombadil-fuzz BOMBADIL_ORIGIN=https://dev.episciences.org/ BOMBADIL_DURATION=2m

# Legacy manager mode
make bombadil-fuzz BOMBADIL_ORIGIN=https://manager-dev.episciences.org/dev/ \
  BOMBADIL_WORKDIR=/path/to/episciences-gpl/tmp/bombadil \
  BOMBADIL_SPECS_DIR=/path/to/episciences-gpl/tests/bombadil \
  SPEC=/specs/specs/manager-mode.ts

# Other front-ends (data-dev, manager-ng-dev)
make bombadil-fuzz BOMBADIL_ORIGIN=https://data-dev.episciences.org/ BOMBADIL_DURATION=2m
make bombadil-fuzz BOMBADIL_ORIGIN=https://manager-ng-dev.episciences.org/ BOMBADIL_DURATION=2m

# Inspect a trace in your browser at http://localhost:1073
make bombadil-inspect BOMBADIL_WORKDIR=/path/to/tmp/bombadil TRACE=/work/<trace>.bin

# Shrink a failing trace
make bombadil-shrink BOMBADIL_WORKDIR=/path/to/tmp/bombadil \
  BOMBADIL_SPECS_DIR=/path/to/tests/bombadil \
  TRACE=/work/<trace>.bin PROPERTY=noDuplicateForwardParams \
  SPEC=/specs/specs/anonymous.ts BOMBADIL_DURATION=45s
```

---


**Developed by the [Center for Direct Scientific Communication (CCSD)](https://www.ccsd.cnrs.fr/en/)**
