#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
COMPOSE_FILE="${PROJECT_ROOT}/SUT/docker-compose.yml"

echo "=== Stopping System Under Test (SUT) ==="

if ! command -v docker >/dev/null 2>&1 && [[ -x "/Applications/Docker.app/Contents/Resources/bin/docker" ]]; then
  export PATH="/Applications/Docker.app/Contents/Resources/bin:${PATH}"
fi

if [[ "${1:-}" == "--clean" ]]; then
  echo "[INFO] Stopping containers and removing persistent volumes..."
  docker compose -f "${COMPOSE_FILE}" down -v
else
  echo "[INFO] Stopping containers (preserving database and CV volumes)..."
  docker compose -f "${COMPOSE_FILE}" down
fi

echo "=== SUT stopped. ==="
