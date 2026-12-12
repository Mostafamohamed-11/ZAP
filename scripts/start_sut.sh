#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SUT_DIR="${PROJECT_ROOT}/SUT"
COMPOSE_FILE="${SUT_DIR}/docker-compose.yml"
TARGET_URL="${TARGET_URL:-http://localhost:8080}"

echo "=== Starting System Under Test (SUT) ==="

# Ensure .env files exist before starting containers
if [[ ! -f "${SUT_DIR}/.env" ]]; then
  echo "[INFO] SUT/.env missing; running setup.sh first..."
  "${SCRIPT_DIR}/setup.sh"
fi

if ! command -v docker >/dev/null 2>&1 && [[ -x "/Applications/Docker.app/Contents/Resources/bin/docker" ]]; then
  export PATH="/Applications/Docker.app/Contents/Resources/bin:${PATH}"
fi

if ! docker info >/dev/null 2>&1; then
  echo "[ERROR] Docker daemon is not running. Start Docker Desktop / Docker Engine first."
  exit 1
fi

if curl -sf "${TARGET_URL}/health" >/dev/null 2>&1 && [[ -n "$(docker ps --filter name=^/api-gateway$ --filter status=running -q)" ]]; then
  echo "[OK] SUT is already running and healthy at ${TARGET_URL}."
  docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"
  echo "=== Run ./scripts/check_target.sh to verify all endpoints. ==="
  exit 0
fi

echo "[INFO] Building and starting SUT containers via Docker Compose..."
docker compose -f "${COMPOSE_FILE}" up -d --build

echo "[INFO] Waiting for API Gateway (${TARGET_URL}/health) to become ready..."
MAX_WAIT=120
ELAPSED=0
until curl -sf "${TARGET_URL}/health" >/dev/null 2>&1; do
  if [[ "${ELAPSED}" -ge "${MAX_WAIT}" ]]; then
    echo "[ERROR] Timed out waiting for ${TARGET_URL}/health after ${MAX_WAIT}s."
    docker compose -f "${COMPOSE_FILE}" ps
    exit 1
  fi
  sleep 3
  ELAPSED=$((ELAPSED + 3))
done

echo "[OK] API Gateway is responding at ${TARGET_URL}"
docker compose -f "${COMPOSE_FILE}" ps
echo "=== SUT started. Run ./scripts/check_target.sh to verify all endpoints. ==="
