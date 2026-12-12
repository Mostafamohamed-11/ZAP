# OWASP ZAP Security Testing Demo

A complete, reproducible **Dynamic Application Security Testing (DAST)** demonstration repository built around an existing **Job Recruitment & Internship Platform** microservices application (`SUT/`) and tested with **OWASP ZAP** (`2.17.1` / Automation Framework).

---

## 1. Project Overview & Objectives

This repository demonstrates how to perform repeatable, automated security testing against a containerized multi-service web application using **OWASP ZAP**:

- **Preserve & Run the Existing SUT:** Orchestrate the 15-container microservices stack (`SUT/docker-compose.yml`) locally at `http://localhost:8080`.
- **Automate ZAP Scanning:** Define a declarative scan context (`ZAP/context.context`) and Automation Framework plans (`ZAP/automation.yaml` for host/Linux, `ZAP/automation-docker.yaml` for Docker Desktop on macOS/Windows).
- **Verify Target & Security Baseline:** Provide repeatable shell scripts and `pytest` suites (`tests/`) to validate configuration integrity, service health, gateway isolation, and security header posture.
- **Document Real Findings:** Summarize the actual detected alerts, evidence, impact, remediation guidance, and scan limitations from [`reports/original-zap-report.pdf`](reports/original-zap-report.pdf) in [`reports/SECURITY_TESTING_SUMMARY.md`](reports/SECURITY_TESTING_SUMMARY.md).
- **15-Minute Reproduction:** Enable any reviewer or classmate to clone the repo, launch the SUT, execute the ZAP scan, and inspect the generated HTML report in under 15 minutes.

---

## 2. SUT Architecture & Technologies

The System Under Test (located in [`SUT/`](SUT/)) is a **Job Recruitment & Internship Platform** with a database-per-service microservices architecture:

- **API Gateway & Static Frontend:** `nginx:1.27-alpine` (`api-gateway`, port `8080 -> 80`) serving Vanilla HTML/CSS/ES-Module JS (`SUT/frontend/`) and proxying `/api/v1/*`.
- **5 FastAPI Microservices (Python):**
  - `auth-service` (`:8001`) — Registration, login, RS256 JWT issuance, JWKS endpoint (`/.well-known/jwks.json`)
  - `job-service` (`:8002`) — Job & internship vacancy CRUD and search
  - `application-service` (`:8003`) — Job application submission, duplicate prevention, status transitions, event publishing
  - `cv-service` (`:8005`) — PDF/DOCX CV upload, storage (`cv_storage`), and recruiter access authorization
  - `notification-service` (`:8004`) + `notification-consumer` + `notification-worker` (Celery) — Asynchronous email notifications
- **5 Isolated MySQL 8.0 Databases:** `auth-db` (`:3307`), `job-db` (`:3308`), `application-db` (`:3309`), `notification-db` (`:3310`), `cv-db` (`:3311`), each isolated on an `internal: true` Docker bridge network.
- **Messaging & Dev SMTP:** `rabbitmq:3.13-management-alpine` (`:5672`, UI `:15672`) and `axllent/mailpit` (`:1025`, UI `:8025`).

For full SUT API documentation, see [`SUT/README.md`](SUT/README.md).

---

## 3. Repository Structure

```text
OWASP-ZAP-Security-Testing-Demo/
├── README.md
├── requirements.txt
├── .gitignore
├── SUT/                              # Existing Job Recruitment Platform (unmodified app)
│   ├── docker-compose.yml
│   ├── .env.example
│   ├── frontend/                     # Vanilla HTML/CSS/JS portal (Applicant & Recruiter)
│   ├── gateway/                      # Nginx config + CORS & proxy header snippets
│   ├── rabbitmq/                     # RabbitMQ broker config
│   ├── services/                     # 5 FastAPI microservices + Dockerfiles + unit tests
│   └── tests/                        # Original SUT end-to-end integration test suite
├── ZAP/
│   ├── automation.yaml               # ZAP Automation Framework plan (http://localhost:8080)
│   ├── automation-docker.yaml        # ZAP Automation Framework plan (http://host.docker.internal:8080)
│   └── context.context               # ZAP XML Context definition for GUI/CLI import
├── tests/
│   ├── test_repository_integrity.py  # Static config, YAML/XML, and secret-hygiene tests
│   └── test_security_baseline.py     # Live endpoint health, RBAC, and header baseline tests
├── scripts/
│   ├── setup.sh                      # Prerequisite check, .env initialization, Python deps
│   ├── start_sut.sh                  # Build/start 15 Docker containers and wait for health
│   ├── check_target.sh               # Verify endpoints, internal route blocking, and headers
│   ├── run_zap.sh                    # Execute OWASP ZAP Automation scan & generate HTML report
│   └── stop_sut.sh                   # Stop containers (optional --clean removes volumes)
├── reports/
│   ├── README.md
│   ├── SECURITY_TESTING_SUMMARY.md   # Full analysis of uploaded ZAP scan results
│   └── original-zap-report.pdf       # Original uploaded OWASP ZAP 2.17.1 report
└── screenshots/
    └── README.md                     # Genuine environment & ZAP execution screenshots
```

---

## 4. Prerequisites & Installation

### Required Software
- **Docker** & **Docker Compose v2** (`docker compose version`)
- **Python 3.10+** (`python3 --version`)
- **curl**
- **OWASP ZAP** — either:
  - Docker image `ghcr.io/zaproxy/zaproxy:stable` (pulled automatically by `./scripts/run_zap.sh`), **or**
  - Local OWASP ZAP CLI/Desktop (`zap.sh` in `PATH` or `/Applications/ZAP.app`)

### Initial Setup
```bash
chmod +x scripts/*.sh
./scripts/setup.sh
```
This script:
1. Verifies `docker`, `docker compose`, and `python3`.
2. Creates `SUT/.env` and `SUT/services/*/.env` from `.env.example` templates (if not already present).
3. Installs Python test dependencies (`pytest`, `PyYAML`) from `requirements.txt` if needed.

> **Security Note:** `.env` files are excluded via `.gitignore` so local secrets are never committed. All `.env.example` templates use safe development placeholders with no real credentials.

---

## 5. Starting the Application (SUT)

```bash
./scripts/start_sut.sh
```
This builds and starts all 15 containers in `SUT/docker-compose.yml` and waits for `http://localhost:8080/health` to return `HTTP 200`.

Useful URLs once started:
- **Web Frontend:** `http://localhost:8080`
- **API Gateway Base:** `http://localhost:8080/api/v1`
- **Mailpit UI:** `http://localhost:8025`
- **RabbitMQ UI:** `http://localhost:15672`

---

## 6. Verifying the Target

Before scanning, confirm all microservices and Nginx routing rules are healthy:

```bash
./scripts/check_target.sh
```
This checks:
- Frontend `/` (`200`)
- Gateway `/health` (`200`)
- All 5 microservice `/api/v1/*/health` endpoints (`200`)
- External blocking of internal endpoints `/api/v1/internal/jobs/1` (`403`)
- Public jobs listing `/api/v1/jobs` (`200`) and prints sample response headers (`Server`, CORS headers).

---

## 7. Configuring and Running OWASP ZAP

### Networking Behavior
- **Host-based ZAP (`ZAP/automation.yaml`):** Targets `http://localhost:8080` (used with local `zap.sh` / ZAP Desktop or Linux Docker `--network host`).
- **Docker-based ZAP on macOS/Windows (`ZAP/automation-docker.yaml`):** Targets `http://host.docker.internal:8080` so the ZAP container reaches the host-published Nginx port `8080`.
- **Scan Context (`ZAP/context.context`):** Defines scope regexes (`localhost:8080`, `127.0.0.1:8080`, `host.docker.internal:8080`), excludes binary CV downloads and static media extensions, and specifies technology stack hints (`MySQL`, `Python`, `JavaScript`, `Linux`).

### Automation Jobs Configured
1. `passiveScan-config` — Scope-restricted passive scanning (`maxAlertsPerRule: 10`).
2. `spider` — Traditional web spider (`maxDepth: 5`, `maxDuration: 2` mins, parses comments, `robots.txt`, and `sitemap.xml`).
3. `openapi` — Imports `/api/v1/auth/openapi.json` and `/api/v1/jobs/openapi.json`.
4. `passiveScan-wait` — Flushes passive scanner queue.
5. `activeScan` — Non-destructive bounded active scan (`Default Policy`, `maxRuleDurationInMins: 1`, `maxScanDurationInMins: 5`, `threadPerHost: 2`).
6. `report` — Generates `reports/zap-scan-report.html` (`traditional-html`).

### Run the Automated Scan
```bash
./scripts/run_zap.sh
```
Optional mode overrides:
```bash
ZAP_MODE=docker ./scripts/run_zap.sh   # Force Docker ZAP (ghcr.io/zaproxy/zaproxy:stable)
ZAP_MODE=local  ./scripts/run_zap.sh   # Force local zap.sh / ZAP.app
```

---

## 8. Executing Supporting Tests

Run static repository, configuration, and credential-hygiene tests (works anytime, even without Docker running):
```bash
python3 -m pytest -v tests/test_repository_integrity.py
```

Run live baseline security and health verification against the running SUT:
```bash
python3 -m pytest -v tests/test_security_baseline.py
```
To fail instead of skipping if the SUT is offline:
```bash
REQUIRE_LIVE_SUT=1 python3 -m pytest -v tests/test_security_baseline.py
```

To run the original SUT microservices unit and end-to-end tests:
```bash
python3 SUT/tests/e2e_integration_test.py
```

---

## 9. Generating & Reviewing Reports

- **Original Uploaded Report:** [`reports/original-zap-report.pdf`](reports/original-zap-report.pdf) (`ZAP 2.17.1`, generated `Sat, 12 Dec 2026 21:24:32`)
- **Newly Generated Report:** `reports/zap-scan-report.html` (created by `./scripts/run_zap.sh`)
- **Full Security Analysis:** [`reports/SECURITY_TESTING_SUMMARY.md`](reports/SECURITY_TESTING_SUMMARY.md)

### Summary of Uploaded ZAP Findings

| Risk Level | Count | Detected Alerts |
|---|---:|---|
| **High** | 1 | `nginx Version with Known Vulnerabilities` (`nginx/1.27.5`, 2 instances) |
| **Medium** | 3 | `Content Security Policy (CSP) Header Not Set`, `Cross-Domain Misconfiguration` (`Access-Control-Allow-Origin: *`), `Missing Anti-clickjacking Header` |
| **Low** | 2 | `Server Leaks Version Information via "Server" HTTP Response Header Field`, `X-Content-Type-Options Header Missing` |
| **Informational** | 4 | `Authentication Request Identified`, `Information Disclosure - Sensitive Information in URL`, `Information Disclosure - Suspicious Comments`, `Modern Web Application` |

---

## 10. Screenshots & Results

- Captured browser evidence: [`screenshots/01-app-running-browser.png`](screenshots/01-app-running-browser.png)
- See [`screenshots/README.md`](screenshots/README.md) for the complete screenshot checklist (including which ZAP GUI/Docker captures require local OWASP ZAP execution).

---

## 11. Troubleshooting & Cleanup

### Common Issues
- **`Cannot connect to the Docker daemon`:** Ensure Docker Desktop (macOS/Windows) or `dockerd` (Linux) is running before calling `./scripts/start_sut.sh`.
- **`Connection refused` inside Docker ZAP container:** On macOS/Windows, ensure `ZAP/automation-docker.yaml` (`http://host.docker.internal:8080`) is used rather than `localhost:8080`. `./scripts/run_zap.sh` handles this automatically.
- **Port `8080` already in use:** Change `GATEWAY_PORT` in `SUT/.env` or stop the conflicting process.
- **`95% 4xx responses` in ZAP Insights:** Expected when ZAP imports FastAPI's OpenAPI paths (`/api/jobs/...`) under `/api/v1`, causing Nginx to return `404` on `/api/v1/api/jobs/...`.

### Cleanup
Stop containers while preserving database and CV volumes:
```bash
./scripts/stop_sut.sh
```
Stop containers **and** delete all Docker volumes (`mysql` data, `rabbitmq`, `cv_storage`):
```bash
./scripts/stop_sut.sh --clean
```
