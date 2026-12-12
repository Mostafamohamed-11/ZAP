"""Live smoke and security-header baseline tests against the running SUT."""

from __future__ import annotations

import json
import os
from pathlib import Path
import urllib.error
import urllib.request

import pytest

TARGET_URL = os.environ.get("TARGET_URL", "http://localhost:8080").rstrip("/")
REQUIRE_LIVE_SUT = os.environ.get("REQUIRE_LIVE_SUT", "0") == "1"
REPO_ROOT = Path(__file__).resolve().parent.parent


def _http_get(path: str, *, origin: str | None = None) -> tuple[int, dict[str, str], bytes]:
    headers = {}
    if origin:
        headers["Origin"] = origin
    req = urllib.request.Request(f"{TARGET_URL}{path}", headers=headers, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=5.0) as resp:
            return resp.status, {k.lower(): v for k, v in resp.headers.items()}, resp.read()
    except urllib.error.HTTPError as err:
        return err.code, {k.lower(): v for k, v in err.headers.items()}, err.read()


@pytest.fixture(scope="module", autouse=True)
def ensure_sut_running() -> None:
    try:
        status, _, body = _http_get("/health")
        if status == 200:
            payload = json.loads(body.decode("utf-8"))
            if payload.get("service") == "api-gateway":
                return
        detail = f"unexpected response HTTP {status} from {TARGET_URL}/health"
    except Exception as exc:
        detail = str(exc)

    if REQUIRE_LIVE_SUT:
        pytest.fail(f"SUT is not reachable at {TARGET_URL}: {detail}")
    pytest.skip(f"Live SUT is not running at {TARGET_URL} ({detail})")


def test_gateway_and_microservice_health_endpoints() -> None:
    health_paths = [
        "/health",
        "/api/v1/auth/health",
        "/api/v1/jobs/health",
        "/api/v1/applications/health",
        "/api/v1/cvs/health",
        "/api/v1/notifications/health",
    ]
    for path in health_paths:
        status, _, body = _http_get(path)
        assert status == 200, f"{path} returned {status}"
        payload = json.loads(body.decode("utf-8"))
        assert payload.get("status") == "ok"


def test_frontend_pages_load() -> None:
    for path in ("/", "/applicant/login.html", "/applicant/jobs.html", "/recruiter/login.html"):
        status, headers, _ = _http_get(path)
        assert status == 200, f"Frontend page {path} returned {status}"
        assert "text/html" in headers.get("content-type", "")


def test_internal_endpoints_are_blocked_by_gateway() -> None:
    for path in ("/api/v1/internal/jobs/1", "/internal/cvs/1"):
        status, _, _ = _http_get(path)
        assert status == 403, f"Internal path {path} should return 403, got {status}"


def test_protected_endpoints_require_authentication() -> None:
    for path in (
        "/api/v1/auth/me",
        "/api/v1/jobs/mine",
        "/api/v1/applications/mine",
        "/api/v1/cvs/mine",
    ):
        status, _, _ = _http_get(path)
        assert status == 401, f"Protected path {path} should return 401 without JWT, got {status}"


def test_baseline_headers_match_zap_report_observations() -> None:
    """Verify the unmodified SUT exhibits the baseline header behavior captured in the ZAP report."""
    _, api_headers, _ = _http_get("/api/v1/jobs")
    assert "nginx" in api_headers.get("server", "").lower()
    assert api_headers.get("access-control-allow-origin") == "*"

    _, page_headers, _ = _http_get("/")
    assert "content-security-policy" not in page_headers
    assert "x-frame-options" not in page_headers
    assert "x-content-type-options" not in page_headers


def test_generated_zap_html_report_if_present() -> None:
    report_file = REPO_ROOT / "reports/zap-scan-report.html"
    if not report_file.exists():
        pytest.skip("reports/zap-scan-report.html has not been generated yet (run ./scripts/run_zap.sh)")
    content = report_file.read_text(encoding="utf-8", errors="replace")
    assert len(content) > 1000
    assert "ZAP" in content
