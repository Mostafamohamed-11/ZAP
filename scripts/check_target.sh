#!/usr/bin/env bash
set -euo pipefail

TARGET_URL="${TARGET_URL:-http://localhost:8080}"
FAILED=0

check_endpoint() {
  local name="$1"
  local url="$2"
  local expected_code="$3"
  local actual_code

  actual_code="$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 "${url}" || echo "000")"
  if [[ "${actual_code}" == "${expected_code}" ]]; then
    echo "[PASS] ${name}: ${url} -> HTTP ${actual_code}"
  else
    echo "[FAIL] ${name}: ${url} -> HTTP ${actual_code} (expected ${expected_code})"
    FAILED=1
  fi
}

echo "=== Verifying Target SUT at ${TARGET_URL} ==="

check_endpoint "Frontend Index"       "${TARGET_URL}/"                              "200"
check_endpoint "Gateway Health"       "${TARGET_URL}/health"                        "200"
check_endpoint "Auth Health"          "${TARGET_URL}/api/v1/auth/health"            "200"
check_endpoint "Jobs Health"          "${TARGET_URL}/api/v1/jobs/health"            "200"
check_endpoint "Applications Health"  "${TARGET_URL}/api/v1/applications/health"    "200"
check_endpoint "CVs Health"           "${TARGET_URL}/api/v1/cvs/health"             "200"
check_endpoint "Notifications Health" "${TARGET_URL}/api/v1/notifications/health"   "200"
check_endpoint "Internal Route Block" "${TARGET_URL}/api/v1/internal/jobs/1"        "403"
check_endpoint "Jobs Public API"      "${TARGET_URL}/api/v1/jobs"                   "200"

echo ""
echo "=== Sample HTTP Response Headers (${TARGET_URL}/api/v1/jobs) ==="
curl -sI --max-time 5 "${TARGET_URL}/api/v1/jobs" || true

if [[ "${FAILED}" -ne 0 ]]; then
  echo "[ERROR] One or more target checks failed."
  exit 1
fi

echo "=== Target verification passed. Ready for OWASP ZAP scan. ==="
