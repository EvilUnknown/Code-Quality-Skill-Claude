# Monitoring Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/monitoring.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.

### Skip rules — auto-detected before scanning
Claude Code checks the codebase before auditing and skips irrelevant items:

| If project has NO... | Skip these checklist items |
|---------------------|---------------------------|
| Test files | All testing coverage and mock requirements |
| Staging / CI config | All staging environment checks |
| Monitoring SDK in deps | SDK-specific monitoring checks |
| React Native / mobile code | All mobile-specific checks |
| Frontend / UI code | Frontend, accessibility, component checks |
| Backend / API code | Backend, DB, auth endpoint checks |
| Database / ORM | All DB query and schema checks |
| File upload feature | File upload security checks |
| Queue / job system | Queue and worker checks |
| Multi-tenant architecture | Row-level security checks |

**Never add an issue for something that doesn't exist in this project.**
- Absent feature/file/class → drop the check silently (no finding, no `[!]`).
- Present feature/file/class with a bug → report it.
- The audit detects BUGS in existing code; it never proposes new features. See `SKILL.md` → "Bug rule — NEVER suggest new features".

Examples for this category (this is the highest-risk category for false "feature suggestions"):
- ❌ No Sentry / Bugsnag / Rollbar in deps → do NOT report "should install Sentry".
- ❌ No `/health` endpoint exists → do NOT report "should add `/health`".
- ❌ No structured logger (winston/pino/structlog) installed → do NOT report "should install structured logger".
- ❌ No alerting / PagerDuty / Slack-webhook integration → do NOT report "should add alerts".
- ❌ No APM / Datadog / New Relic → do NOT report "should install APM".
- ❌ No status page → do NOT report "should create status page".
- ❌ No DB backup tooling → do NOT report "should set up backups".
- ❌ No uptime monitor → do NOT report "should add uptime monitor".
- ❌ No `instrumentation.ts` (Next.js) → do NOT report "should add instrumentation".
- ✅ Sentry SDK IS initialized but PII is not filtered (`beforeSend` missing) → report.
- ✅ Sentry SDK IS initialized AFTER middleware (should be first) → report.
- ✅ `/health` endpoint EXISTS but doesn't actually check DB connection → report.
- ✅ Structured logger EXISTS but `console.log` is mixed in production paths → report.
- ✅ Existing logger logs sensitive data (password/token) → report.
- ✅ `DEBUG` log level enabled in production config → report.

**Rule for this category**: every check below assumes the relevant tool/file/endpoint already exists. If it doesn't, the check does not apply — do not turn it into a finding.

---

## Checklist — Production Monitoring

### Error Tracking
- [!] Error tracking service configured: Sentry / Bugsnag / Rollbar / equivalent
- [!] All unhandled exceptions captured and sent to error tracker
- [!] Error tracker notifies team immediately (Slack/email) on new error
- [!] Source maps uploaded so stack traces point to original code (not minified)
- [!] Errors grouped by type — not one alert per occurrence
- [!] Sensitive data (passwords, tokens, PII) filtered from error reports
- [!] Error tracker integrated in: backend API + frontend/mobile app

### Health Check Endpoint
- [!] `GET /health` endpoint exists and returns `200 OK` when app is healthy
- [!] Health check verifies: DB connection, Redis/cache connection, required services
- [!] Health check responds within 2 seconds
- [!] Uptime monitor pings `/health` every 1-5 minutes (UptimeRobot / Better Uptime / equivalent)
- [!] Alert sent to team within 5 minutes if health check fails

### Structured Logging
- [!] All logs are structured JSON — not plain text strings
- [!] Every log entry includes: `timestamp`, `level`, `service`, `request_id`, `message`
- [!] Log levels used correctly: ERROR (failures), WARN (potential issues), INFO (key events), DEBUG (dev only)
- [!] DEBUG logs disabled in production
- [!] Logs shipped to centralized system: Datadog / Papertrail / Logtail / CloudWatch / equivalent
- [!] Sensitive data never logged: passwords, tokens, card numbers, PII
- [!] Log retention policy set (e.g. 30 days for INFO, 90 days for ERROR)

### Alerting
- [!] Alert on: error rate spike (> X errors/minute)
- [!] Alert on: response time degradation (p95 > threshold)
- [!] Alert on: health check failure
- [!] Alert on: DB connection failure
- [!] Alert on: disk space > 80%
- [!] Alert on: memory usage > 85%
- [!] Alerts go to Slack/PagerDuty/email — not just a dashboard nobody watches
- [!] Alert fatigue avoided — alerts are actionable, not noisy

### Performance Monitoring
- [!] Response time tracked per endpoint (p50, p95, p99)
- [!] Slow queries logged (queries > 1000ms)
- [!] DB connection pool usage monitored
- [!] Memory usage tracked over time — detect leaks before they crash app
- [!] CPU usage tracked
- [!] APM tool configured if needed: Datadog APM / New Relic / Sentry Performance

### Database & Data Safety
- [!] Automated DB backups configured — daily minimum, hourly for critical data
- [!] Backup restoration tested — backup is useless if restore never tested
- [!] Backup stored in separate location from primary DB (different region/provider)
- [!] Backup retention period defined (e.g. 30 days)
- [!] Point-in-time recovery possible for critical databases
- [!] DB slow query log enabled

### Uptime & Availability
- [!] External uptime monitor configured (not self-hosted — must be independent)
- [!] Status page exists for users: status.yourapp.com or equivalent
- [!] Incident response process documented: who gets alerted, who responds, how to rollback
- [!] On-call rotation defined if production issues can occur outside business hours
- [!] SLA/SLO defined: e.g. 99.9% uptime = max 8.7 hours downtime/year

### Per Stack

**NestJS**
- [!] `@nestjs/terminus` health check module configured with `TypeOrmHealthIndicator`
- [!] Sentry SDK (`@sentry/node`) initialized before all middleware in `main.ts`
- [!] Winston or Pino logger configured with JSON output
- [!] Request ID propagated through all logs via middleware (`x-request-id` header)

**Next.js**
- [!] Sentry configured for both server (`sentry.server.config.ts`) and client (`sentry.client.config.ts`)
- [!] `instrumentation.ts` used for server-side monitoring hooks
- [!] Vercel Analytics / custom analytics configured for Core Web Vitals
- [!] API route error responses logged with full context before returning generic message to client

**PHP (Laravel)**
- [!] Sentry Laravel SDK configured in `config/sentry.php`
- [!] Laravel Telescope installed for local debugging (not production)
- [!] Laravel Horizon configured if using queues — monitor failed jobs
- [!] Failed queue jobs trigger alert after X retries exhausted
- [!] Slow query log enabled in MySQL/PostgreSQL config
- [!] Laravel log channel set to `stack` with daily rotation + external shipper

**Python (Django)**
- [!] `sentry_sdk.init()` called in `settings.py` with `integrations=[DjangoIntegration()]`
- [!] Django logging configured to output JSON to stdout (for log aggregator)
- [!] Celery task failures tracked — `CELERY_TASK_ALWAYS_EAGER=False` in production
- [!] Django admin change log enabled for audit trail on data modifications
- [!] `django-db-logger` or equivalent for slow query detection

**Python (FastAPI)**
- [!] `sentry_sdk.init()` with `FastApiIntegration()` configured in `main.py`
- [!] Structured logging with `structlog` or `python-json-logger`
- [!] Request ID middleware adds `x-request-id` to all requests and logs
- [!] Background task failures logged with full traceback

**React Native**
- [!] Sentry React Native SDK configured with `Sentry.init()` in app entry point
- [!] Crash reports include device info, OS version, app version
- [!] JS bundle source maps uploaded to Sentry for each release
- [!] `onError` boundary captures and reports unhandled React errors
- [!] Network request failures logged with endpoint and status code (no sensitive data)
- [!] App version and build number tracked in all error reports
