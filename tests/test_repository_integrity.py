"""Static integrity, configuration, and credential-hygiene tests for the repository."""

from __future__ import annotations

import os
from pathlib import Path
import xml.etree.ElementTree as ET

import pytest
import yaml

REPO_ROOT = Path(__file__).resolve().parent.parent


def test_required_files_and_directories_exist() -> None:
    expected_paths = [
        "README.md",
        "requirements.txt",
        ".gitignore",
        "SUT/docker-compose.yml",
        "SUT/.env.example",
        "SUT/gateway/nginx.conf",
        "SUT/gateway/snippets/cors_headers.conf",
        "ZAP/automation.yaml",
        "ZAP/automation-docker.yaml",
        "ZAP/context.context",
        "scripts/setup.sh",
        "scripts/start_sut.sh",
        "scripts/check_target.sh",
        "scripts/run_zap.sh",
        "scripts/stop_sut.sh",
        "reports/original-zap-report.pdf",
        "reports/SECURITY_TESTING_SUMMARY.md",
        "reports/README.md",
        "screenshots/README.md",
    ]
    for rel_path in expected_paths:
        assert (REPO_ROOT / rel_path).exists(), f"Missing required path: {rel_path}"


def test_scripts_are_executable() -> None:
    for script in (REPO_ROOT / "scripts").glob("*.sh"):
        assert os.access(script, os.X_OK), f"Script is not executable: {script.name}"


@pytest.mark.parametrize(
    ("filename", "expected_url"),
    [
        ("ZAP/automation.yaml", "http://localhost:8080"),
        ("ZAP/automation-docker.yaml", "http://host.docker.internal:8080"),
    ],
)
def test_zap_automation_yaml_is_valid(filename: str, expected_url: str) -> None:
    data = yaml.safe_load((REPO_ROOT / filename).read_text(encoding="utf-8"))
    assert "env" in data and "jobs" in data
    contexts = data["env"]["contexts"]
    assert len(contexts) >= 1
    assert expected_url in contexts[0]["urls"]

    job_types = [job["type"] for job in data["jobs"]]
    for required_job in ("passiveScan-config", "spider", "passiveScan-wait", "activeScan", "report"):
        assert required_job in job_types, f"{required_job} missing in {filename}"


def test_zap_context_xml_is_valid() -> None:
    tree = ET.parse(REPO_ROOT / "ZAP/context.context")
    root = tree.getroot()
    context = root.find("context")
    assert context is not None
    assert context.findtext("name") == "JobRecruitmentPlatform"
    incregexes = [el.text for el in context.findall("incregexes") if el.text]
    assert any("localhost:8080" in item for item in incregexes)
    assert any("host\\.docker\\.internal:8080" in item for item in incregexes)


def test_sut_docker_compose_is_valid() -> None:
    compose = yaml.safe_load((REPO_ROOT / "SUT/docker-compose.yml").read_text(encoding="utf-8"))
    services = compose["services"]
    expected_services = {
        "auth-db",
        "job-db",
        "application-db",
        "notification-db",
        "cv-db",
        "rabbitmq",
        "mailpit",
        "auth-service",
        "job-service",
        "application-service",
        "cv-service",
        "notification-service",
        "notification-worker",
        "notification-consumer",
        "nginx",
    }
    assert expected_services.issubset(set(services.keys()))
    assert "${GATEWAY_PORT:-8080}:80" in services["nginx"]["ports"]


def test_no_exposed_real_credentials_in_templates() -> None:
    gitignore_text = (REPO_ROOT / ".gitignore").read_text(encoding="utf-8")
    assert ".env" in gitignore_text
    assert "SUT/.env" in gitignore_text
    assert "SUT/services/*/.env" in gitignore_text

    notif_example = (
        REPO_ROOT / "SUT/services/notification-service/.env.example"
    ).read_text(encoding="utf-8")
    assert "@gmail.com" not in notif_example
    assert "SMTP_PASSWORD=\n" in notif_example
