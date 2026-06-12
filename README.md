# Emm-Cube Orchestration

Docker Compose orchestration for the Emm-Cube research system.

## Prerequisites

- [Git](https://git-scm.com/)
- [Docker Desktop](https://www.docker.com/products/docker-desktop/) (includes Docker Compose)

## Quick Start

### 1. Clone this repository

```bash
git clone https://github.com/siggi-thorarins/Emm-Cube-Docker-Compose.git
cd Emm-Cube
```

### 2. Clone the project repositories

**Linux / macOS:**
```bash
chmod +x setup.sh
./setup.sh
```

**Windows (PowerShell):**
```powershell
.\setup.ps1
```

This clones all project repos into subfolders and creates a `.env` file from the template.

### 3. Start the system

```bash
docker compose up --build
```

### 4. Stop the system

```bash
docker compose down
```

To also delete the database volume (full reset):

```bash
docker compose down -v
```

## Services

### Default (always started)

| Service             | Port(s)                    | URL                            |
|---------------------|----------------------------|--------------------------------|
| `postgres`          | 5432                       | —                              |
| `rabbitmq`          | 5672, 15672                | http://localhost:15672 (mgmt)  |
| `go-server`         | 50051 (gRPC), 8080 (HTTP)  | http://localhost:8080           |
| `photocube-server`  | 5002                       | http://localhost:5002/swagger   |
| `angular-frontend`  | 4200                       | http://localhost:4200           |

### Data Loading Pipeline (`--profile loader`)

Start the data loading plugins alongside the default services:

```bash
docker compose --profile loader up --build
```

| Service                  | Description                     |
|--------------------------|---------------------------------|
| `python-client`          | CLI for loading media data      |
| `media-downloader`       | gRPC media download service     |
| `exif-extractor`         | EXIF metadata extraction plugin |
| `time-info`              | Time processing plugin          |
| `location-info`          | Location processing plugin      |
| `captioning`             | Image captioning plugin         |
| `classifier`             | Image classification plugin     |
| `face-recognition`       | Face detection plugin           |
| `date-hierarchy-builder` | Date hierarchy plugin           |

### Benchmark (`--profile benchmark`)

Run performance benchmarks against the running system:

```bash
docker compose --profile benchmark run perf-client
```

Results are written to the `./results/` directory. Edit `config/perf-client.appsettings.json` to configure benchmark parameters.

## Configuration

Copy `.env.example` to `.env` (the setup script does this automatically) and adjust values as needed. The defaults work out of the box.

## Project Repositories

Each subfolder is an independent git repository:

| Folder                       | Tech Stack         | Purpose                        |
|------------------------------|--------------------|---------------------------------|
| `python-loader/`             | Go, Python, gRPC   | Data loading pipeline + plugins |
| `emm-cube-db/`               | PostgreSQL, SQL     | Database schema and init scripts|
| `PhotoCube-Server/`          | ASP.NET Core / C#   | REST API backend               |
| `MetaDataCube-Client_2024/`  | Angular 17          | Web frontend                   |
| `DataloaderPerfClient/`      | .NET 9 / C#         | Benchmark client               |

> **Note:** Update the repository URLs in `setup.sh` / `setup.ps1` to point to your actual git hosting before distributing.

## Documentation

| File | Description |
|------|-------------|
| [docs/technical-reference.md](docs/technical-reference.md) | Comprehensive technical reference: architecture overview, service definitions, networking, volumes, health checks, environment variables, port map, profiles, and override files. |
| [docs/devcontainer-development.md](docs/devcontainer-development.md) | Guide for developing a single project locally in a VS Code devcontainer while the rest of the system runs in Docker Compose. |
