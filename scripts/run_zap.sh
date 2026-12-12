#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ZAP_IMAGE="${ZAP_IMAGE:-ghcr.io/zaproxy/zaproxy:stable}"
ZAP_MODE="${ZAP_MODE:-auto}" # auto | docker | local
TARGET_URL="${TARGET_URL:-http://localhost:8080}"

echo "=== Running OWASP ZAP Automated Security Scan ==="

if ! curl -sf "${TARGET_URL}/health" >/dev/null 2>&1; then
  echo "[ERROR] SUT is not reachable at ${TARGET_URL}/health."
  echo "        Start the SUT first with: ./scripts/start_sut.sh"
  exit 1
fi

mkdir -p "${PROJECT_ROOT}/reports"

run_local_zap() {
  local zap_bin="$1"
  echo "[INFO] Using local ZAP binary: ${zap_bin}"
  echo "[INFO] Executing plan: ZAP/automation.yaml (target: http://localhost:8080)"
  (cd "${PROJECT_ROOT}" && "${zap_bin}" -cmd -autorun "${PROJECT_ROOT}/ZAP/automation.yaml")
}

run_docker_zap() {
  if ! command -v docker >/dev/null 2>&1 && [[ -x "/Applications/Docker.app/Contents/Resources/bin/docker" ]]; then
    export PATH="/Applications/Docker.app/Contents/Resources/bin:${PATH}"
  fi
  if ! docker info >/dev/null 2>&1; then
    echo "[ERROR] Docker daemon is not running."
    exit 1
  fi
  local os_name
  os_name="$(uname -s)"
  if [[ "${os_name}" == "Linux" ]]; then
    echo "[INFO] Running Docker ZAP (${ZAP_IMAGE}) with --network host (target: http://localhost:8080)..."
    docker run --rm --network host \
      -w /zap/wrk \
      -v "${PROJECT_ROOT}:/zap/wrk/:rw" \
      "${ZAP_IMAGE}" \
      zap.sh -cmd -autorun /zap/wrk/ZAP/automation.yaml
  else
    echo "[INFO] Running Docker ZAP (${ZAP_IMAGE}) on ${os_name} (target: http://host.docker.internal:8080)..."
    docker run --rm \
      -w /zap/wrk \
      -v "${PROJECT_ROOT}:/zap/wrk/:rw" \
      "${ZAP_IMAGE}" \
      zap.sh -cmd -autorun /zap/wrk/ZAP/automation-docker.yaml
  fi
}

if [[ "${ZAP_MODE}" == "local" ]]; then
  if command -v zap.sh >/dev/null 2>&1; then
    run_local_zap "$(command -v zap.sh)"
  elif [[ -x "/Applications/ZAP.app/Contents/Java/zap.sh" ]]; then
    run_local_zap "/Applications/ZAP.app/Contents/Java/zap.sh"
  else
    echo "[ERROR] ZAP_MODE=local requested, but neither zap.sh nor /Applications/ZAP.app was found."
    exit 1
  fi
elif [[ "${ZAP_MODE}" == "docker" ]]; then
  run_docker_zap
else
  if command -v zap.sh >/dev/null 2>&1; then
    run_local_zap "$(command -v zap.sh)"
  elif [[ -x "/Applications/ZAP.app/Contents/Java/zap.sh" ]]; then
    run_local_zap "/Applications/ZAP.app/Contents/Java/zap.sh"
  else
    run_docker_zap
  fi
fi

REPORT_PATH="${PROJECT_ROOT}/reports/zap-scan-report.html"
if [[ -f "${REPORT_PATH}" ]]; then
  echo "[OK] ZAP HTML report generated: ${REPORT_PATH}"
else
  echo "[WARN] Expected report not found at ${REPORT_PATH}. Check ZAP logs above."
  exit 1
fi
