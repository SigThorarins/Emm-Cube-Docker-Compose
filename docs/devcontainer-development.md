# Devcontainer Development Guide

How to develop a single project locally in a VS Code devcontainer while the rest of the Emm-Cube system runs in Docker Compose.

---

## Table of Contents

1. [Overview](#overview)
2. [Existing Devcontainers](#existing-devcontainers)
3. [Development Workflow](#development-workflow)
4. [Per-Project Instructions](#per-project-instructions)
5. [Connectivity: host.docker.internal](#connectivity-hostdockerinternal)
6. [Troubleshooting](#troubleshooting)

---

## Overview

Each project in the Emm-Cube system can be developed independently using VS Code devcontainers. The workflow is:

1. **Start the compose stack _without_ the service you're developing** (using an override file)
2. **Open the project folder in its devcontainer** in VS Code
3. **Connect your local service to the compose stack** via `host.docker.internal`

This gives you the full editor experience (debugging, hot reload, IntelliSense) while the rest of the system runs in Docker.

---

## Existing Devcontainers

| Project | Devcontainer | Type | Base |
|---------|-------------|------|------|
| `python-loader/` | `.devcontainer/devcontainer.json` | Standalone (Dockerfile) | Go 1.24 |
| `emm-cube-db/` | `.devcontainer/devcontainer.json` | Compose-based | Postgres + tools |
| `MetaDataCube-Client_2024/` | `.devcontainer/devcontainer.json` | Standalone (Dockerfile) | Node 20 |
| `DataloaderPerfClient/Analysis/` | `.devcontainer/devcontainer.json` | Standalone (Dockerfile) | Python 3.12 |
| `PhotoCube-Server/` | `.devcontainer/devcontainer.json` | Standalone (image) | .NET 9 SDK |
| `DataloaderPerfClient/` (root) | `.devcontainer/devcontainer.json` | Standalone (image) | .NET 9 SDK |

---

## Development Workflow

### Step 1: Start the stack without your service

Use the appropriate override file:

```bash
# Developing go-server locally
docker compose -f docker-compose.yml -f docker-compose.override.no-go-server.yml up --build

# Developing photocube-server locally
docker compose -f docker-compose.yml -f docker-compose.override.no-photocube-server.yml up --build

# Developing angular-frontend locally
docker compose -f docker-compose.yml -f docker-compose.override.no-angular-frontend.yml up --build
```

### Step 2: Open the project in its devcontainer

In VS Code:
1. Open the project folder (e.g., `python-loader/`)
2. Press `Ctrl+Shift+P` → "Dev Containers: Reopen in Container"
3. VS Code builds the devcontainer and attaches to it

### Step 3: Configure your local service to connect to the stack

Inside the devcontainer, other compose services are reachable at `host.docker.internal:<port>`:

| Service | Address from devcontainer |
|---------|--------------------------|
| PostgreSQL | `host.docker.internal:5432` |
| RabbitMQ (AMQP) | `host.docker.internal:5672` |
| RabbitMQ (Management) | `host.docker.internal:15672` |
| go-server (gRPC) | `host.docker.internal:50051` |
| go-server (HTTP) | `host.docker.internal:8080` |
| photocube-server | `host.docker.internal:5002` |
| angular-frontend | `host.docker.internal:4200` |

> **Note:** `host.docker.internal` is automatically available on Docker Desktop (Windows/macOS). On Linux, add `--add-host=host.docker.internal:host-gateway` to your devcontainer's `runArgs`.

---

## Per-Project Instructions

### python-loader (Go server)

The existing devcontainer at `python-loader/.devcontainer/` is pre-configured:

- **Ports forwarded:** 50051 (gRPC), 8080 (HTTP)
- **Environment:** Loaded from `.devcontainer/devcontainer.env`
- **DB_HOST** is already set to `host.docker.internal` in `devcontainer.env`

**Steps:**
```bash
# 1. From Emm-Cube root, start stack without go-server
docker compose -f docker-compose.yml -f docker-compose.override.no-go-server.yml up --build

# 2. Open python-loader/ in VS Code → Reopen in Container
# 3. Inside devcontainer, the Go server starts and connects to:
#    - DB at host.docker.internal:5432
#    - RabbitMQ at localhost:5672 (adjust to host.docker.internal if needed)
```

The `devcontainer.env` already contains the correct environment variables. If you need to adjust RabbitMQ to point to the compose stack, change `RABBITMQ_HOST=localhost` to `RABBITMQ_HOST=host.docker.internal` in `devcontainer.env`.

### MetaDataCube-Client_2024 (Angular)

The existing devcontainer uses Node 20 with Angular CLI.

**Steps:**
```bash
# 1. From Emm-Cube root, start stack without angular-frontend
docker compose -f docker-compose.yml -f docker-compose.override.no-angular-frontend.yml up --build

# 2. Open MetaDataCube-Client_2024/ in VS Code → Reopen in Container
# 3. Inside devcontainer:
ng serve --host 0.0.0.0
```

The Angular dev server runs on port 4200 with hot reload. API calls are proxied to `photocube-server` via the existing `proxy.conf.json` (update the target to `http://host.docker.internal:5002` if the default `localhost:5002` doesn't resolve from the devcontainer).

### PhotoCube-Server (ASP.NET Core)

The devcontainer uses the `mcr.microsoft.com/devcontainers/dotnet:9.0` image with C# Dev Kit and EF Core tooling.

**Steps:**
```bash
# 1. From Emm-Cube root, start stack without photocube-server
docker compose -f docker-compose.yml -f docker-compose.override.no-photocube-server.yml up --build

# 2. Open PhotoCube-Server/ in VS Code → Reopen in Container
# 3. Inside devcontainer:
dotnet run
```

The server will start on port 5002 (forwarded automatically). Set the connection string to point at the compose PostgreSQL via `host.docker.internal`:

```json
"ConnectionStrings": {
  "DefaultConnection": "Server=host.docker.internal;Port=5432;Database=emm-cube;User Id=postgres;Password=root;"
}
```

Or set the environment variable:
```bash
export ConnectionStrings__DefaultConnection="Server=host.docker.internal;Port=5432;Database=emm-cube;User Id=postgres;Password=root;"
dotnet run
```

### DataloaderPerfClient (.NET 9 benchmark)

The devcontainer uses the `mcr.microsoft.com/devcontainers/dotnet:9.0` image with C# Dev Kit and Protobuf support.

**Steps:**
```bash
# 1. From Emm-Cube root, start the core stack + go-server
docker compose up --build

# 2. Open DataloaderPerfClient/ in VS Code → Reopen in Container
# 3. Update appsettings.json to point at the compose services:
#    GrpcBaseAddress → http://host.docker.internal:50051
#    OldHttpBaseAddress → http://host.docker.internal:5002
# 4. Run the benchmark:
dotnet run
```

### emm-cube-db (PostgreSQL schema)

The existing devcontainer uses Docker Compose to spin up its own PostgreSQL instance alongside a `tools` container. This is **self-contained** — it does not interact with the Emm-Cube compose stack.

Use this devcontainer for schema development and testing SQL changes in isolation.

### DataloaderPerfClient/Analysis (Python analysis)

The existing devcontainer at `DataloaderPerfClient/Analysis/.devcontainer/` is for Jupyter notebook analysis of benchmark results. It is **self-contained** and does not require the compose stack to be running.

---

## Connectivity: host.docker.internal

`host.docker.internal` is a special DNS name that resolves to the host machine's IP address from inside a Docker container.

### How it works

```
┌──────────────────────┐     host.docker.internal:5432     ┌─────────────┐
│  Your devcontainer   │ ─────────────────────────────────→│             │
│  (go-server dev)     │                                    │  Host       │
│                      │     host.docker.internal:5672     │  machine    │
│                      │ ─────────────────────────────────→│             │
└──────────────────────┘                                    │  ↕ ports    │
                                                            │  mapped     │
                                                            │             │
                                                            │  localhost  │
                                                            │  :5432 ──→ postgres container
                                                            │  :5672 ──→ rabbitmq container
                                                            └─────────────┘
```

The devcontainer connects to `host.docker.internal:<port>`, which reaches the host, which has ports mapped to the compose containers.

### Platform notes

- **Docker Desktop (Windows/macOS):** `host.docker.internal` works out of the box.
- **Linux:** Add to your devcontainer.json:
  ```json
  "runArgs": ["--add-host=host.docker.internal:host-gateway"]
  ```

---

## Troubleshooting

### "Connection refused" from devcontainer to compose service

1. Verify the compose stack is running: `docker compose ps`
2. Verify the port is mapped to the host: look for `0.0.0.0:<port>` in the ps output
3. From the devcontainer terminal: `curl http://host.docker.internal:<port>`
4. On Linux, ensure `--add-host=host.docker.internal:host-gateway` is in `runArgs`

### Devcontainer can't resolve host.docker.internal

This happens on Linux without the `host-gateway` flag. See the Platform notes section above.

### Port conflicts

If a compose service uses the same port as your devcontainer's forwarded port, either:
- Use an override file to exclude the conflicting service from compose
- Change the host port mapping in `.env` (e.g., `PHOTOCUBE_PORT=5003`)

### Database init scripts didn't run

The SQL files in `emm-cube-db/sql.init/` only run when the `pgdata` volume is empty. Reset with:
```bash
docker compose down -v
docker compose up --build
```
