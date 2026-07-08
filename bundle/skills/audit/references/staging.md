# Staging Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/staging.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.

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

Examples for this category:
- ❌ Project has no CI/CD config files → entire category skipped (per Skip rules above). Do NOT report "should add CI/CD pipeline".
- ❌ Project has no staging environment → do NOT report "should set up staging".
- ❌ Project has no `.env.example` / `.env.staging` → do NOT report "should create env example files".
- ❌ Project has no DB migration files → do NOT report "should add migrations".
- ❌ Project has no health check endpoint → do NOT report "should add `/health`".
- ✅ CI config EXISTS but skips the test stage on `main` → report.
- ✅ DB migration file EXISTS but has no `down()` method → report.
- ✅ `.env.example` EXISTS but is missing variables that the code reads → report.
- ✅ Staging API key is hardcoded as production key in `.env.staging` → report.

---

## Checklist — Staging Gate

### Environment Setup
- [!] Staging environment exists and is separate from production
- [!] Staging has its own database — never shares production DB
- [!] Staging DB seeded with anonymized/fake data — no real user PII
- [!] `.env.staging` configured with staging-specific secrets — not production keys
- [!] Staging uses same infrastructure as production (same OS, PHP/Python/Node version, same DB engine)
- [!] Staging accessible only to team — not publicly reachable

### Deploy Pipeline
- [!] All merges to `main`/`master` trigger automatic staging deploy
- [!] Deploy pipeline runs in this order: tests → build → deploy staging → smoke test → (manual gate) → deploy production
- [!] Staging deploy fails loudly — broken deploy blocks production deploy
- [!] Rollback procedure documented and tested on staging
- [!] DB migration tested on staging before running on production
- [!] Zero-downtime deploy configured (if production requires it)

### Smoke Tests — run after every staging deploy
- [!] Health check endpoint returns 200: `GET /health`
- [!] Login flow works end-to-end
- [!] Core business flow works (e.g. create order, process payment)
- [!] API returns correct response format on key endpoints
- [!] Static assets load (CSS, JS, images)
- [!] No 500 errors in logs immediately after deploy

### Data & Migration Safety
- [!] Every DB migration is reversible — `down()` method exists and works
- [!] Migration tested on staging with production-size data volume (or representative sample)
- [!] No migration drops a column/table without a deprecation period
- [!] Seed data / fixtures available to reset staging DB to known state
- [!] Backup taken before every production migration

### Configuration Validation
- [!] All required env vars validated at app startup — app crashes fast if missing (fail-fast)
- [!] `.env.example` matches `.env.staging` and `.env.production` in variable names
- [!] No feature that works locally but fails in staging due to missing config
- [!] Third-party API keys for staging point to sandbox/test accounts — not live accounts
- [!] Email sending in staging uses a mail trap (Mailtrap, Mailhog) — never sends to real users

### Per Stack

**NestJS**
- [!] `NODE_ENV=production` set in staging and production — not `development`
- [!] `ConfigModule` validates all required env vars on startup with `validationSchema`
- [!] Health check module (`@nestjs/terminus`) configured with DB + memory checks
- [!] Swagger UI disabled in production (`if (process.env.NODE_ENV !== 'production')`)

**Next.js**
- [!] `NEXT_PUBLIC_*` vars reviewed — no secrets accidentally exposed to client bundle
- [!] `next build` runs without errors on staging before production deploy
- [!] Static generation (`getStaticProps`) tested with production data shape
- [!] Image optimization configured correctly for production CDN

**PHP (Laravel)**
- [!] `php artisan config:cache` and `php artisan route:cache` run after deploy
- [!] `APP_ENV=staging` / `APP_ENV=production` set correctly
- [!] `php artisan migrate --force` tested on staging before production
- [!] Queue workers restarted after deploy (`php artisan queue:restart`)
- [!] Storage symlink created (`php artisan storage:link`)
- [!] OPcache cleared after deploy

**Python (Django)**
- [!] `DEBUG=False` in staging and production settings
- [!] `python manage.py check --deploy` passes with no warnings
- [!] `python manage.py migrate` tested on staging before production
- [!] Static files collected (`python manage.py collectstatic`) as part of deploy
- [!] Gunicorn/uWSGI workers reloaded after deploy

**Python (FastAPI)**
- [!] `reload=False` in production Uvicorn config
- [!] Alembic migrations tested on staging before production
- [!] Worker processes restarted after deploy
- [!] OpenAPI docs disabled in production (`docs_url=None, redoc_url=None`)

**React Native**
- [!] Staging build uses staging API URL — not production
- [!] Test flight (iOS) / internal track (Android) used for staging distribution
- [!] Deep links tested on staging device before production release
- [!] Push notification certificates/keys are staging-specific
- [!] App version bumped before every release build
