# Security Testing Summary — OWASP ZAP Scan Analysis

This document summarizes the automated security scan performed against the **Job Recruitment & Internship Platform** (`http://localhost:8080` / `http://127.0.0.1:8080`) using **OWASP ZAP 2.17.1**, based strictly on the uploaded scan report ([original-zap-report.pdf](original-zap-report.pdf)).

---

## 1. Scan Metadata & Coverage Overview

- **Target Sites:** `http://localhost:8080` and `http://127.0.0.1:8080`
- **Scan Timestamp:** `Sat, 12 Dec 2026 21:24:32`
- **Scanner Version:** OWASP ZAP `2.17.1` (ZAP by Checkmarx)
- **Discovered Endpoints:**
  - `http://127.0.0.1:8080`: `23` endpoints (`100%` GET; `73%` `text/html`, `13%` `application/javascript`, `8%` `application/json`, `4%` `text/css`; `97%` 2xx responses, `1%` 3xx, `1%` 4xx)
  - `http://localhost:8080`: `10` endpoints (`70%` GET, `10%` POST, `10%` PUT, `10%` DELETE; `100%` `application/json`; `4%` 2xx responses, `95%` 4xx responses)

> **Why `http://localhost:8080` recorded 95% 4xx responses (Scan Insight):**  
> During API discovery (importing FastAPI's `/api/v1/jobs/openapi.json`), ZAP appended internal FastAPI paths (`/api/jobs/...`) to the `/api/v1` base path, sending requests such as `/api/v1/api/jobs/10` and `/api/v1/api/jobs/health`. Nginx intentionally returns `HTTP 404` (`{"detail":"API endpoint not found. Use the /api/v1 base path."}`) for unmatched `/api/*` paths.

---

## 2. Alert Risk Distribution

| Risk Level | Distinct Alert Types |
|---|---:|
| **High** | 1 |
| **Medium** | 3 |
| **Low** | 2 |
| **Informational** | 4 |
| **Total** | **10** |

---

## 3. Detailed Findings

### High Risk

#### 1. `nginx Version with Known Vulnerabilities` (Plugin ID `20020`, CWE-1395, WASC-13)
- **Instances:** `2`
- **Affected Endpoints:**
  - `GET http://127.0.0.1:8080/api/v1/jobs`
  - `GET http://localhost:8080/api/v1`
- **Evidence:** `Server: nginx/1.27.5`
- **Report Details:** ZAP identified `nginx/1.27.5` from the `Server` HTTP response header and flagged `32` known vulnerabilities (`0` critical, `4` high, `22` medium, `6` low), including High-severity CVEs `CVE-2026-113425`, `CVE-2026-118899`, `CVE-2026-123007`, and `CVE-2026-42533`.
- **Potential Security Impact:** If unpatched in the container image, known HTTP server vulnerabilities could expose the gateway to denial-of-service, request smuggling, or memory-corruption flaws; exposing the exact version helps attackers target specific CVEs.
- **Recommended Remediation:**
  1. Upgrade the Nginx Docker base image (`SUT/docker-compose.yml` currently uses `nginx:1.27-alpine`) to the latest patched stable/mainline release and verify Alpine package patch levels (`apk info` / security advisories).
  2. Suppress version disclosure by adding `server_tokens off;` inside `SUT/gateway/nginx.conf`.

---

### Medium Risk

#### 2. `Content Security Policy (CSP) Header Not Set` (Plugin ID `10038`, CWE-693, WASC-15)
- **Instances:** Systemic
- **Sample Affected Endpoints:**
  - `GET http://127.0.0.1:8080`
  - `GET http://127.0.0.1:8080/applicant/jobs.html`
  - `GET http://127.0.0.1:8080/applicant/register.html`
  - `GET http://127.0.0.1:8080/robots.txt`
  - `GET http://127.0.0.1:8080/sitemap.xml`
- **Evidence:** Absence of the `Content-Security-Policy` response header.
- **Potential Security Impact:** Without CSP, the browser has no policy restricting which scripts, styles, or frames can load/execute, increasing the impact of any Cross-Site Scripting (XSS) or content-injection flaw (especially important because the frontend stores JWTs in `sessionStorage`).
- **Recommended Remediation:** Add a restrictive `Content-Security-Policy` header in `SUT/gateway/nginx.conf` (e.g., `default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none';`).

#### 3. `Cross-Domain Misconfiguration` (Plugin ID `10098`, CWE-264, WASC-14)
- **Instances:** Systemic
- **Sample Affected Endpoints:**
  - `GET http://127.0.0.1:8080/api/v1`
  - `GET http://127.0.0.1:8080/api/v1/jobs`
  - `GET http://localhost:8080/api/v1`
  - `GET`, `PUT`, `DELETE` on `http://localhost:8080/api/v1/api/jobs/10`
  - `GET http://localhost:8080/api/v1/api/jobs/health`
- **Evidence:** `Access-Control-Allow-Origin: *`
- **Root Cause in SUT:** `SUT/gateway/nginx.conf` (`map $http_origin $cors_origin { default "*"; ... }`) paired with `SUT/gateway/snippets/cors_headers.conf` (`add_header Access-Control-Allow-Origin $cors_origin always;`) falls back to `*` when requests omit `Origin` or originate from non-localhost domains.
- **Potential Security Impact:** Permits arbitrary third-party web origins to make cross-origin read requests to unauthenticated endpoints (and weakens origin boundaries if sensitive internal/public endpoints are ever exposed).
- **Recommended Remediation:** Replace `default "*";` with an explicit allowlist of trusted frontend origins (e.g., `http://localhost:8080`) and only emit `Access-Control-Allow-Origin` when the `Origin` header matches an allowed origin.

#### 4. `Missing Anti-clickjacking Header` (Plugin ID `10020`, CWE-1021, WASC-15)
- **Instances:** Systemic
- **Sample Affected Endpoints:**
  - `GET http://127.0.0.1:8080`
  - `GET http://127.0.0.1:8080/applicant/jobs.html`
  - `GET http://127.0.0.1:8080/applicant/register.html`
  - `GET http://127.0.0.1:8080/robots.txt`
  - `GET http://127.0.0.1:8080/sitemap.xml`
- **Evidence:** Missing `X-Frame-Options` and CSP `frame-ancestors` directive.
- **Potential Security Impact:** Malicious third-party pages could embed login, registration, or job-application pages inside a transparent `<iframe>` to trick users into unintended actions (Clickjacking).
- **Recommended Remediation:** Set `add_header X-Frame-Options "DENY" always;` (or `SAMEORIGIN`) and CSP `frame-ancestors 'none';` in `SUT/gateway/nginx.conf`.

---

### Low Risk

#### 5. `Server Leaks Version Information via "Server" HTTP Response Header Field` (Plugin ID `10036`, CWE-497, WASC-13)
- **Instances:** Systemic
- **Sample Affected Endpoints:** Static assets (`/css/styles.css`, `/js/pages/auth-pages.js`, `/js/pages/home.js`, `/js/pages/jobs-list.js`) and API routes (`/api/v1/jobs`, `/api/v1`).
- **Evidence:** `Server: nginx/1.27.5`
- **Potential Security Impact:** Facilitates passive reconnaissance by revealing the exact Nginx version to potential attackers.
- **Recommended Remediation:** Configure `server_tokens off;` in Nginx.

#### 6. `X-Content-Type-Options Header Missing` (Plugin ID `10021`, CWE-693, WASC-15)
- **Instances:** Systemic
- **Sample Affected Endpoints:** `/`, `/applicant/register.html`, `/css/styles.css`, `/sitemap.xml`, `/api/v1/jobs/openapi.json`
- **Evidence:** Missing `X-Content-Type-Options: nosniff` header.
- **Potential Security Impact:** Older browsers may MIME-sniff response bodies and execute non-script responses (e.g., uploaded or error content) as active scripts/HTML.
- **Recommended Remediation:** Add `add_header X-Content-Type-Options "nosniff" always;` in `SUT/gateway/nginx.conf`.

---

### Informational

#### 7. `Authentication Request Identified` (Plugin ID `10111`)
- **Instances:** `2`
- **Endpoints:** `GET http://127.0.0.1:8080/applicant/login.html?email=zaproxy%40example.com&password=ZAP` and `GET http://127.0.0.1:8080/recruiter/login.html?email=zaproxy%40example.com&password=ZAP`
- **Evidence:** `password` (`userParam=email`, `passwordParam=password`)
- **Note:** Informational classification used by ZAP for authentication auto-detection; not a vulnerability.

#### 8. `Information Disclosure - Sensitive Information in URL` (Plugin ID `10024`, CWE-598, WASC-13)
- **Instances:** Systemic
- **Affected Endpoints:** `/applicant/login.html`, `/applicant/register.html`, `/recruiter/login.html` with `email` and `password` query parameters.
- **Technical Context:** In the SUT HTML pages (e.g., `SUT/frontend/applicant/login.html`), `<form id="auth-form">` omits `method="post"` because JavaScript (`auth-pages.js`) intercepts `submit` via `e.preventDefault()` and sends JSON over `fetch(".../api/v1/auth/login", { method: "POST" })`. When ZAP's non-JS traditional spider submits HTML forms directly, browsers/spiders default to `GET`, placing `email` and `password` into the URL query string.
- **Recommended Remediation:** Add `method="post"` (and `action="#"` or equivalent safe fallback) to auth HTML forms so non-JS clients never serialize credentials into URLs, server access logs, or browser history.

#### 9. `Information Disclosure - Suspicious Comments` (Plugin ID `10027`, CWE-615, WASC-13)
- **Instances:** `1`
- **Endpoint:** `GET http://127.0.0.1:8080/js/pages/auth-pages.js`
- **Evidence:** `// Login flow (verify role matches the portal the user logged into)` (matched `\bUSER\b`).
- **Recommended Remediation:** Strip developer comments from production JS bundles during build/minification; verify no secrets or internal logic details are exposed in comments.

#### 10. `Modern Web Application` (Plugin ID `10109`)
- **Instances:** `1`
- **Endpoint:** `GET http://127.0.0.1:8080/applicant/jobs.html`
- **Evidence:** `<script type="module" src="/js/pages/jobs-list.js"></script>`
- **Note:** Informational signal indicating client-side JavaScript ES modules are used and an AJAX/Client Spider may improve frontend DOM coverage.

---

## 4. Detected Alerts vs. Manually Confirmed Vulnerabilities

| Alert Name | Risk | Status | Verification Notes |
|---|---|---|---|
| `nginx Version with Known Vulnerabilities` | High | **Requires Version/Patch Verification** | `nginx/1.27.5` header is directly observable; actual CVE exploitability depends on Alpine package backports and whether affected modules/configs are active. |
| `Content Security Policy (CSP) Header Not Set` | Medium | **Confirmed Configuration Gap** | Directly verifiable in `SUT/gateway/nginx.conf` and HTTP response headers. |
| `Cross-Domain Misconfiguration` | Medium | **Confirmed Configuration Gap** | Directly verifiable in `SUT/gateway/nginx.conf` (`default "*";`) and `cors_headers.conf`. |
| `Missing Anti-clickjacking Header` | Medium | **Confirmed Configuration Gap** | Directly verifiable in `SUT/gateway/nginx.conf` and HTTP response headers. |
| `Server Leaks Version Information via "Server"` | Low | **Confirmed Configuration Gap** | `server_tokens off;` is not configured in `SUT/gateway/nginx.conf`. |
| `X-Content-Type-Options Header Missing` | Low | **Confirmed Configuration Gap** | Header is absent in `SUT/gateway/nginx.conf`. |
| `Information Disclosure - Sensitive Information in URL` | Info | **Confirmed Scanner Artifact / Form Hardening Opportunity** | Normal browser usage posts JSON via `fetch()`; only non-JS form fallback uses `GET` because `<form>` lacks `method="post"`. |
| `Information Disclosure - Suspicious Comments` | Info | **Confirmed Benign Comment** | Benign UI validation comment in `auth-pages.js`; no secrets exposed. |
| `Authentication Request Identified` / `Modern Web Application` | Info | **Informational** | Scanner metadata only. |

---

## 5. Limitations of Automated Scanning

1. **Unauthenticated Coverage:** Without configuring ZAP session/JWT authentication scripts, authenticated endpoints (`POST /api/v1/jobs`, `POST /api/v1/cvs/upload`, `POST /api/v1/applications`, recruiter approval workflows) return `HTTP 401` and are not deeply fuzz-tested.
2. **Traditional Spider vs. ES Module SPA Behavior:** ZAP noted `Modern Web Application` because pages load DOM behavior via `<script type="module">`; traditional HTML spidering misses dynamic JS-initiated API calls unless paired with OpenAPI definitions or AJAX Spidering.
3. **OpenAPI Base-Path Mismatch:** FastAPI services expose paths prefixed with `/api/<resource>` internally while Nginx rewrites `/api/v1/<resource>`, causing OpenAPI-driven requests to hit `/api/v1/api/...` (`404`).
4. **Banner-Based CVE Matching:** High-risk plugin `20020` relies solely on the `Server` version string (`nginx/1.27.5`) and does not test actual exploitability or OS vendor backports.
5. **Infrastructure & Business Logic Scope:** Automated DAST against `:8080` does not evaluate RabbitMQ/Celery queue permissions, MySQL network isolation (`internal: true`), IDOR/BOLA edge cases across authenticated users, or `.env.example` secret hygiene (note: during repository review, an unused Gmail credential in `SUT/services/notification-service/.env.example` was identified and scrubbed).
