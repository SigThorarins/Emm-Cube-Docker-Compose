#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

# ── Repository URLs ──
declare -A REPOS=(
  ["python-loader"]="https://github.com/Ok2610/python-loader.git"
  ["emm-cube-db"]="https://github.com/siggi-thorarins/emm-cube-postgres-devcontainer.git"
  ["PhotoCube-Server"]="https://github.com/Ok2610/PhotoCube-Server.git"
  ["MetaDataCube-Client_2024"]="https://github.com/biado/MetaDataCube-Client_2024.git"
  ["DataloaderPerfClient"]="https://github.com/siggi-thorarins/MSC-DataloaderPerfomaceClient.git"
)

for dir in "${!REPOS[@]}"; do
  repo="${REPOS[$dir]}"
  if [ -d "$dir" ]; then
    echo "  $dir/ already exists — skipping"
  else
    echo "  Cloning $dir ..."
    git clone "$repo" "$dir"
  fi
done

# Create .env from template if it doesn't exist
if [ ! -f .env ]; then
  cp .env.example .env
  echo "  Created .env from .env.example — review and adjust if needed"
fi

echo ""
echo "Setup complete. Run:  docker compose up --build"
