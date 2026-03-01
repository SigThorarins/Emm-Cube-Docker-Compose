# Emm-Cube Technical Reference

Comprehensive technical documentation for the Emm-Cube Docker orchestration layer.

---

## Table of Contents

1. [Architecture Overview](#architecture-overview)
2. [Repository Structure](#repository-structure)
3. [Docker Compose Services](#docker-compose-services)
4. [Networking & Service Discovery](#networking--service-discovery)
5. [Volumes & Persistent Data](#volumes--persistent-data)
6. [Health Checks](#health-checks)
7. [YAML Anchors & Shared Configuration](#yaml-anchors--shared-configuration)
8. [Per-Project Dockerfiles](#per-project-dockerfiles)
9. [Environment Variables](#environment-variables)
10. [Port Map](#port-map)
11. [Profiles](#profiles)
12. [Override Files](#override-files)
13. [Commands Reference](#commands-reference)

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│  Emm-Cube (orchestration repo)                              │
│                                                             │
│  docker-compose.yml                                         │
│  ┌─────────┐  ┌──────────┐  ┌─────────────┐                │
│  │ postgres │  │ rabbitmq │  │  go-server  │                │
│  │ :5432    │  │ :5672    │  │ :50051/:8080│                │
│  └────┬─────┘  └────┬─────┘  └──────┬──────┘                │
│       │              │               │                       │
│  ┌────┴──────────┐   │   ┌───────────┴─────────────┐        │
│  │ photocube-    │   │   │ 8× loader plugins       │        │
│  │ server :5002  │   │   │ (profile: loader)       │        │
│  └────┬──────────┘   │   └─────────────────────────┘        │
│       │              │                                       │
│  ┌────┴──────────┐   │   ┌──────────────────┐               │
│  │ angular-      │   │   │ perf-client      │               │
│  │ frontend :80  │   │   │ (profile:        │               │
│  └───────────────┘   │   │  benchmark)      │               │
│                      │   └──────────────────┘               │
└─────────────────────────────────────────────────────────────┘
```

The system is composed of five independent git repositories, each containing its own source code. The parent `Emm-Cube` repository provides only orchestration files — it does **not** contain application code.

**Key design decisions:**

- Each project folder has its own `.git` — they are independent repos, not submodules.
- The parent `.gitignore` excludes all project folders so the orchestration repo never tracks their contents.
- Docker Compose builds services directly from the source directories using `build.context`.
- YAML anchors avoid environment variable duplication for RabbitMQ and media settings.
- Docker Compose profiles separate the data-loading pipeline and benchmarks from the core application.

---

## Repository Structure

```
Emm-Cube/                          ← Orchestration repo (this repo)
├── docker-compose.yml              ← Central compose file (15 services)
├── .env.example                    ← Environment variable template
├── .env                            ← Local overrides (git-ignored)
├── .gitignore                      ← Excludes project folders + .env
├── setup.sh                        ← Clone script (bash)
├── setup.ps1                       ← Clone script (PowerShell)
├── README.md                       ← Quick-start guide
├── config/
│   └── perf-client.appsettings.json← Benchmark configuration
├── docs/
│   ├── technical-reference.md      ← This file
│   └── devcontainer-development.md ← Devcontainer workflow guide
├── docker-compose.override.no-go-server.yml
├── docker-compose.override.no-photocube-server.yml
├── docker-compose.override.no-angular-frontend.yml
│
├── python-loader/                  ← Go + Python data pipeline    (independent repo)
├── emm-cube-db/                    ← PostgreSQL schema + init SQL (independent repo)
├── PhotoCube-Server/               ← ASP.NET Core REST API        (independent repo)
├── MetaDataCube-Client_2024/       ← Angular 17 frontend          (independent repo)
└── DataloaderPerfClient/           ← .NET 9 benchmark client      (independent repo)
```

---

## Docker Compose Services

### Core Infrastructure (always started)

#### `postgres`

| Property | Value |
|----------|-------|
| Image | `postgres:15-alpine` |
| Internal port | 5432 |
| Shared memory | 1 GB (`shm_size: 1gb`) |
| Data volume | `pgdata` → `/var/lib/postgresql/data` |
| Init scripts | `./emm-cube-db/sql.init` → `/docker-entrypoint-initdb.d` |

The init scripts in `emm-cube-db/sql.init/` run **only on the first startup** (when `pgdata` is empty). To re-initialize the database, remove the volume:

```bash
docker compose down -v
```

#### `rabbitmq`

| Property | Value |
|----------|-------|
| Image | `rabbitmq:3.8.9-management-alpine` |
| AMQP port | 5672 |
| Management UI | 15672 |

Uses the management-alpine image for the browser-based admin panel at `http://localhost:15672`.

#### `go-server`

| Property | Value |
|----------|-------|
| Build context | `./python-loader/go-server` |
| Dockerfile | `python-loader/go-server/Dockerfile` (pre-existing) |
| gRPC port | 50051 |
| HTTP gateway port | 8080 |

A gRPC server written in Go that provides the data loading API and an HTTP gateway. It connects to both PostgreSQL and RabbitMQ.

### Application Services (always started)

#### `photocube-server`

| Property | Value |
|----------|-------|
| Build context | `./PhotoCube-Server` |
| Dockerfile | `PhotoCube-Server/Dockerfile` (created by orchestration) |
| Port | 5002 |
| Framework | ASP.NET Core (.NET 9) |

REST API backend. Connects to PostgreSQL via EF Core. The connection string is injected via the `ConnectionStrings__DefaultConnection` environment variable (ASP.NET Core's double-underscore convention for nested configuration).

#### `angular-frontend`

| Property | Value |
|----------|-------|
| Build context | `./MetaDataCube-Client_2024` |
| Dockerfile | `MetaDataCube-Client_2024/Dockerfile` (created by orchestration) |
| Port | 80 (mapped to host 4200) |
| Serve | nginx → static files + API proxy |

The Angular app is built at image build time and served as static files via nginx. An nginx reverse proxy routes `/api` requests to `photocube-server:5002`.

### Data Loading Pipeline (profile: `loader`)

These 9 services are only started with `--profile loader`:

| Service | Build Context | Description |
|---------|--------------|-------------|
| `python-client` | `./python-loader/client` | CLI data loader |
| `media-downloader` | `./python-loader/go-server/media_downloader` | gRPC media download service (port 50052) |
| `exif-extractor` | `./python-loader/go-server` (plugin Dockerfile) | EXIF metadata extraction |
| `time-info` | `./python-loader/go-server` (plugin Dockerfile) | Time metadata processing |
| `location-info` | `./python-loader/go-server` (plugin Dockerfile) | Location metadata processing |
| `captioning` | `./python-loader/go-server` (plugin Dockerfile) | Image captioning (ML model) |
| `classifier` | `./python-loader/go-server` (plugin Dockerfile) | Image classification (ML model) |
| `face-recognition` | `./python-loader/go-server` (plugin Dockerfile) | Face detection (ML model) |
| `date-hierarchy-builder` | `./python-loader/go-server` (plugin Dockerfile) | Date hierarchy construction |

All plugins communicate via RabbitMQ using a topic exchange (`topic_logs`). The ML-based plugins (`captioning`, `classifier`, `face-recognition`) mount a shared `model-cache` volume to avoid re-downloading models.

### Benchmark (profile: `benchmark`)

| Service | Build Context | Description |
|---------|--------------|-------------|
| `perf-client` | `./DataloaderPerfClient` | gRPC + HTTP benchmark runner |

Configuration is mounted from `config/perf-client.appsettings.json`. Results are written to `./results/` on the host.

---

## Networking & Service Discovery

All services are placed on Docker Compose's default bridge network. Services reference each other by **service name** as hostname:

| From | To | Address |
|------|----|---------|
| `photocube-server` | `postgres` | `postgres:5432` |
| `go-server` | `postgres` | `postgres:5432` |
| `go-server` | `rabbitmq` | `rabbitmq:5672` |
| `angular-frontend` (nginx) | `photocube-server` | `photocube-server:5002` |
| `perf-client` | `go-server` | `go-server:50051` / `go-server:8080` |
| `perf-client` | `photocube-server` | `photocube-server:5002` |
| All plugins | `rabbitmq` | `rabbitmq:5672` |
| Media plugins | `media-downloader` | `media-downloader:50052` |

**From host machine:** Services are accessible via `localhost:<mapped-port>`.

**From a devcontainer:** Use `host.docker.internal:<mapped-port>` to reach services running in the compose stack (see [devcontainer-development.md](devcontainer-development.md)).

---

## Volumes & Persistent Data

| Volume | Used by | Mount path | Purpose |
|--------|---------|------------|---------|
| `pgdata` | `postgres` | `/var/lib/postgresql/data` | Database files — survives `docker compose down` |
| `medias` | `python-client`, `media-downloader`, `exif-extractor`, `captioning`, `classifier`, `face-recognition` | `/app/medias` | Shared media files for the loading pipeline |
| `downloaded-medias` | `media-downloader`, `exif-extractor`, `captioning`, `classifier`, `face-recognition` | `/app/downloaded-medias` | Downloaded media cache |
| `model-cache` | `captioning` | `/root/.cache` | ML model weights cache |
| `known-faces` | `face-recognition` | `/app/known_faces` | Known face embeddings |

**Bind mounts:**

| Host path | Container path | Service | Purpose |
|-----------|---------------|---------|---------|
| `./emm-cube-db/sql.init` | `/docker-entrypoint-initdb.d` | `postgres` | Database initialization SQL |
| `./config/perf-client.appsettings.json` | `/app/appsettings.json` (read-only) | `perf-client` | Benchmark configuration |
| `./results` | `/app/Results` | `perf-client` | Benchmark output |

---

## Health Checks

| Service | Method | Command |
|---------|--------|---------|
| `postgres` | Shell | `pg_isready -U <user> -d <db>` |
| `rabbitmq` | CLI | `rabbitmq-diagnostics -q ping` |
| `go-server` | Binary | `grpc-health-probe -addr=:50051` |
| `media-downloader` | Binary | `grpc-health-probe -addr=:50052` |

All health checks use:
- **interval:** 10s
- **timeout:** 10s
- **retries:** 5
- **start_period:** 10–30s (30s for postgres due to large init SQL)

Services that depend on healthy infrastructure use `condition: service_healthy` in their `depends_on` block. This ensures:
1. `postgres` is accepting connections before `go-server` or `photocube-server` start
2. `rabbitmq` is responding before any plugin starts
3. `go-server` is serving gRPC before plugins that need it
4. `media-downloader` is ready before media-processing plugins start

---

## YAML Anchors & Shared Configuration

The compose file uses two YAML anchors to avoid repeating environment blocks:

### `x-rabbitmq-env`

```yaml
x-rabbitmq-env: &rabbitmq-env
  RABBITMQ_HOST: rabbitmq
  RABBITMQ_PORT: "5672"
  RABBITMQ_USER: ${RABBITMQ_USER:-guest}
  RABBITMQ_PASS: ${RABBITMQ_PASS:-guest}
  RABBITMQ_EXCHANGE_NAME: topic_logs
```

Used by: `go-server`, `time-info`, `location-info`, `date-hierarchy-builder`

### `x-media-env`

```yaml
x-media-env: &media-env
  <<: *rabbitmq-env
  MEDIA_DOWNLOADER_HOST: media-downloader
  MEDIA_DOWNLOADER_PORT: "50052"
```

Merges all RabbitMQ variables plus media-downloader connection info.

Used by: `exif-extractor`, `captioning`, `classifier`, `face-recognition`

---

## Per-Project Dockerfiles

### PhotoCube-Server/Dockerfile

**Multi-stage .NET 9 build**

| Stage | Base image | Purpose |
|-------|-----------|---------|
| `build` | `mcr.microsoft.com/dotnet/sdk:9.0` | Restore, build, publish |
| runtime | `mcr.microsoft.com/dotnet/aspnet:9.0` | Run the ASP.NET Core app |

- Copies `*.csproj` first for layer caching on restore
- Publishes in Release mode
- Sets `ASPNETCORE_URLS=http://+:5002` to bind port 5002
- Entrypoint: `dotnet ObjectCubeServer.dll`

### MetaDataCube-Client_2024/Dockerfile

**Multi-stage Node 20 + nginx build**

| Stage | Base image | Purpose |
|-------|-----------|---------|
| `build` | `node:20-alpine` | npm ci, Angular production build |
| runtime | `nginx:alpine` | Serve static files + API proxy |

- Uses `npm ci` for deterministic installs
- Builds with `ng build --configuration production`
- Copies the `browser/` directory (Angular 17 output path) to nginx html root
- Includes custom `nginx.conf` for SPA routing and API proxying

### MetaDataCube-Client_2024/nginx.conf

- Serves static files from `/usr/share/nginx/html`
- `location /api` → reverse proxy to `http://photocube-server:5002`
- `location /` → `try_files $uri $uri/ /index.html` for Angular SPA routing

### DataloaderPerfClient/Dockerfile

**Multi-stage .NET 9 build**

| Stage | Base image | Purpose |
|-------|-----------|---------|
| `build` | `mcr.microsoft.com/dotnet/sdk:9.0` | Restore, build, publish |
| runtime | `mcr.microsoft.com/dotnet/runtime:9.0` | Run the console app |

- Uses `runtime:9.0` (not `aspnet`) since this is a console application
- Contains a `sed` workaround: the `.csproj` has a hardcoded Windows NuGet path for `google.api.commonprotos`. The `sed` command rewrites it to the Linux NuGet cache path during build.
- Configuration is injected via a bind-mounted `appsettings.json`
- Entrypoint: `dotnet DataLoaderPerfClient.dll`

### Pre-existing Dockerfiles (not modified)

The following Dockerfiles existed in `python-loader/` before orchestration setup and are used as-is:

- `python-loader/go-server/Dockerfile` — Go server
- `python-loader/client/Dockerfile` — Python client
- `python-loader/go-server/media_downloader/Dockerfile` — Media downloader
- `python-loader/go-server/plugins/*/Dockerfile` — 7 plugin Dockerfiles

---

## Environment Variables

All variables are set via the `.env` file (copied from `.env.example`). Default values are baked into `docker-compose.yml` using `${VAR:-default}` syntax, so the system works without a `.env` file.

### PostgreSQL

| Variable | Default | Used by |
|----------|---------|---------|
| `DB_NAME` | `emm-cube` | `postgres`, `go-server`, `photocube-server` |
| `DB_USER` | `postgres` | `postgres`, `go-server`, `photocube-server` |
| `DB_PASSWORD` | `root` | `postgres`, `go-server`, `photocube-server` |
| `DB_PORT` | `5432` | Host port mapping only |

### RabbitMQ

| Variable | Default | Used by |
|----------|---------|---------|
| `RABBITMQ_USER` | `guest` | `rabbitmq`, all pipeline services |
| `RABBITMQ_PASS` | `guest` | `rabbitmq`, all pipeline services |
| `RABBITMQ_PORT` | `5672` | Host port mapping only |
| `RABBITMQ_MGMT_PORT` | `15672` | Host port mapping only |

### Application

| Variable | Default | Used by |
|----------|---------|---------|
| `GO_SERVER_GRPC_PORT` | `50051` | Host port mapping |
| `GO_SERVER_HTTP_PORT` | `8080` | Host port mapping |
| `GO_SERVER_BATCH_SIZE` | `5000` | `go-server` internal config |
| `PHOTOCUBE_PORT` | `5002` | Host port mapping |
| `FRONTEND_PORT` | `4200` | Host port mapping |

---

## Port Map

| Host Port | Container Port | Service | Protocol |
|-----------|---------------|---------|----------|
| 5432 | 5432 | `postgres` | TCP (PostgreSQL) |
| 5672 | 5672 | `rabbitmq` | TCP (AMQP) |
| 15672 | 15672 | `rabbitmq` | HTTP (Management UI) |
| 50051 | 50051 | `go-server` | gRPC |
| 8080 | 8080 | `go-server` | HTTP (gateway) |
| 5002 | 5002 | `photocube-server` | HTTP (REST) |
| 4200 | 80 | `angular-frontend` | HTTP (nginx) |
| 50052 | 50052 | `media-downloader` | gRPC (loader profile) |

---

## Profiles

Docker Compose profiles keep optional service groups from starting by default.

### `loader` — Data Loading Pipeline

```bash
docker compose --profile loader up --build
```

Starts the 5 default services **plus** 9 loader services (python-client, media-downloader, 7 plugins).

### `benchmark` — Performance Testing

```bash
docker compose --profile benchmark run perf-client
```

Runs the benchmark client. Use `run` instead of `up` for a one-shot execution. Results are written to `./results/`.

### Both profiles

```bash
docker compose --profile loader --profile benchmark up --build
```

---

## Override Files

Override files let you exclude a specific service from the compose stack — useful when developing that service locally in a devcontainer. See [devcontainer-development.md](devcontainer-development.md) for the full workflow.

### How overrides work

An override file reassigns a service to a `disabled` profile, which is never activated:

```yaml
services:
  some-service:
    profiles: ["disabled"]
```

Use the `-f` flag to layer the override on top of the main compose file:

```bash
docker compose -f docker-compose.yml -f docker-compose.override.no-go-server.yml up --build
```

### Available overrides

| File | Excludes | Notes |
|------|----------|-------|
| `docker-compose.override.no-go-server.yml` | `go-server` | Do not combine with `--profile loader` (plugins depend on go-server) |
| `docker-compose.override.no-photocube-server.yml` | `photocube-server` | Uses `!reset` to clear angular-frontend's dependency (requires Compose v2.24+) |
| `docker-compose.override.no-angular-frontend.yml` | `angular-frontend` | — |

---

## Commands Reference

### Start / Stop

```bash
# Start default services (postgres, rabbitmq, go-server, photocube-server, angular-frontend)
docker compose up --build

# Start in background
docker compose up --build -d

# Stop (preserves volumes)
docker compose down

# Stop and delete all volumes (full reset)
docker compose down -v
```

### Data Loading

```bash
# Start core + loader pipeline
docker compose --profile loader up --build

# View loader logs only
docker compose --profile loader logs -f python-client
```

### Benchmarking

```bash
# Run benchmark (one-shot)
docker compose --profile benchmark run perf-client

# Run with custom config
docker compose --profile benchmark run -v ./my-config.json:/app/appsettings.json:ro perf-client
```

### Development with overrides

```bash
# Run everything except go-server (developing it locally)
docker compose -f docker-compose.yml -f docker-compose.override.no-go-server.yml up --build

# Run everything except photocube-server
docker compose -f docker-compose.yml -f docker-compose.override.no-photocube-server.yml up --build
```

### Debugging

```bash
# View logs for a specific service
docker compose logs -f go-server

# Exec into a running container
docker compose exec postgres psql -U postgres -d emm-cube

# Rebuild a single service
docker compose build --no-cache photocube-server

# Check service health
docker compose ps
```

### Validation

```bash
# Validate compose file syntax
docker compose config

# List all services (including profiled)
docker compose --profile loader --profile benchmark config --services
```
