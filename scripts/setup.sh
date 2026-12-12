#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SUT_DIR="${PROJECT_ROOT}/SUT"

echo "=== OWASP ZAP Security Testing Demo: Environment Setup ==="

# 1. Verify required tools
if ! command -v docker >/dev/null 2>&1 && [[ -x "/Applications/Docker.app/Contents/Resources/bin/docker" ]]; then
  export PATH="/Applications/Docker.app/Contents/Resources/bin:${PATH}"
fi
for cmd in docker python3; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "[ERROR] Required command '${cmd}' not found in PATH."
    exit 1
  fi
done

if ! docker compose version >/dev/null 2>&1; then
  echo "[ERROR] 'docker compose' v2 is required."
  exit 1
fi

# 2. Initialize .env files from .env.example if missing
if [[ ! -f "${SUT_DIR}/.env" ]]; then
  cp "${SUT_DIR}/.env.example" "${SUT_DIR}/.env"
  echo "[OK] Created SUT/.env from SUT/.env.example"
else
  echo "[SKIP] SUT/.env already exists"
fi

SERVICES=(auth-service job-service application-service cv-service notification-service)
for svc in "${SERVICES[@]}"; do
  env_file="${SUT_DIR}/services/${svc}/.env"
  example_file="${SUT_DIR}/services/${svc}/.env.example"
  if [[ ! -f "${env_file}" ]]; then
    cp "${example_file}" "${env_file}"
    echo "[OK] Created SUT/services/${svc}/.env from .env.example"
  else
    echo "[SKIP] SUT/services/${svc}/.env already exists"
  fi
done

# 3. Ensure output directories exist
mkdir -p "${PROJECT_ROOT}/reports" "${PROJECT_ROOT}/screenshots"

# 4. Ensure scripts are executable
chmod +x "${PROJECT_ROOT}"/scripts/*.sh

# 5. Check Python dependencies for tests/
if python3 -c "import pytest, yaml" >/dev/null 2>&1; then
  echo "[OK] Python test dependencies (pytest, PyYAML) are installed."
else
  echo "[INFO] Installing Python test dependencies from requirements.txt..."
  python3 -m pip install --quiet -r "${PROJECT_ROOT}/requirements.txt"
  echo "[OK] Python test dependencies installed."
fi

echo "=== Setup complete. Run ./scripts/start_sut.sh to start the SUT. ==="
