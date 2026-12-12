# Screenshots Directory

This directory stores genuine screenshots captured from the running environment.

## Captured Screenshots

- [`01-app-running-browser.png`](01-app-running-browser.png) — Genuine browser capture of the Job Recruitment & Internship Platform running at `http://localhost:8080/` (with live API listing fetched from `/api/v1/jobs`).

## Pending Captures (Require Local ZAP / Desktop GUI Execution)

The following screenshots were not captured during automated repository packaging because OWASP ZAP Desktop (`ZAP.app` / `zap.sh`) was not installed locally and `ghcr.io/zaproxy/zaproxy:stable` could not be pulled from `ghcr.io` (`context deadline exceeded` timeout):

- `02-docker-containers-running.png` — Terminal / Docker Desktop screenshot of `docker compose ps` showing the 15 SUT containers
- `03-zap-target-config.png` — OWASP ZAP target / context configuration (`JobRecruitmentPlatform`)
- `04-zap-spider-scan.png` — OWASP ZAP Spider scan progress / discovered URLs
- `05-zap-active-scan.png` — OWASP ZAP Active scan execution
- `06-zap-alerts.png` — OWASP ZAP Alerts panel showing detected findings
- `07-zap-html-report.png` — Newly generated OWASP ZAP HTML report (`reports/zap-scan-report.html`) viewed in browser
