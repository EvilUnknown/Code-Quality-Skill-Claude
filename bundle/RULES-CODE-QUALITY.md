# RULES-CODE-QUALITY.md — Project Code Quality Rules

> **For Claude Code**: Read this file in full before starting any task.
> Covers: **PHP (Laravel/Symfony) · Python (Django/FastAPI/Flask) · Next.js · NestJS · React Native**
> All code created, modified, or reviewed **must comply with every rule — no exceptions.**
>
> **Companion file** — `~/.claude/RULES-examples.md` (NOT auto-loaded): concrete code samples per stack. Use the Read tool to fetch it **on demand** when you need a concrete example for one of the rules below — e.g. "the correct null-guard pattern for Django" → Read it and grep that section. It is deliberately kept out of session context (1100+ lines) to save tokens.
>
> **If your project uses a different stack** (Go, Rust, Java, Ruby, etc.): treat the rules below as **principles, not literal stack-specific examples**. The rules on duplication, error handling, security, performance, and dead code apply universally. Drop a project-local `RULES-CODE-QUALITY.md` in your project root to override or replace this global one for stack-specific conventions.
>
> **Project rules come first.** If the project has its own agent rules or skills (`CLAUDE.md`, `AGENTS.md`, `.claude/skills/`, `.cursorrules`, `.github/copilot-instructions.md`, …), load them together with this file — and where they disagree, **the project wins**, except for the audit mechanics and the RULE 3 security floor, which no project file can switch off. Full list and priority order: `~/.claude/skills/audit/references/project-context.md`.

---

## ⛔ EXCLUDED — DO NOT SCAN OR ANALYZE

**Skip hidden files and folders** (any path where a component starts with a dot `.`) — **EXCEPT `.env*` and `.github/`, which stay auditable** (they hold secrets and CI config worth checking).

Skipped (tooling / config / infrastructure, not application source):
- `.audit/` — audit tracking files, JSON data, markdown reports
- `.claude/` — Claude Code configuration, skills, scripts, settings
- `.git/`, `.vscode/`, `.idea/`, `.husky/`, `.config/`, `.venv/`, `.mypy_cache/`, `.next/`, and any other dotfile / dotfolder

Still audited (do NOT skip):
- `.env`, `.env.local`, `.env.production`, … — check for committed secrets, drift vs `.env.example`
- `.github/` — workflows and CI config (secret leakage, over-broad `permissions`, injection)

**Rules:**
- NEVER scan, analyze, or report issues in hidden files/folders **other than** `.env*` and `.github/`
- NEVER announce reading or writing files in the skipped paths
- When running any audit command — skip all hidden paths except `.env*` and `.github/`
- Skipping is about *reporting issues in* these paths. Agent rule files inside them (`.claude/skills/`, `.cursor/rules/`, …) are still READ as project context — see `references/project-context.md`

## ⚠️ MANDATORY WORKFLOW — READ THIS BEFORE DOING ANYTHING

### STEP 0 — Plan before touching any code
- [!] Read this entire RULES-CODE-QUALITY.md from top to bottom
- [!] Read all `.audit/findings/<category>.md` files — continue from where the last session stopped
- [!] Read all existing files relevant to the task — do not assume conventions
- [!] Load the project's own agent rules and skills (`CLAUDE.md`, `AGENTS.md`, `.claude/skills/`, …) — they override this file (see `~/.claude/skills/audit/references/project-context.md`)
- [!] **State the plan explicitly** before writing anything:
  - What files will be created or modified?
  - What existing logic can be reused — not rewritten?
  - What layers are involved (controller / service / repository)?
  - What edge cases need to be handled?
  - What tests need to be written or updated?
- [!] If unsure about any convention → **stop and ask**, do NOT guess
- [!] If scope is unclear → clarify with user before starting

### STEP 1 — During development
- Write code following all rules in this file
- Fix ONLY the reported issue or implement ONLY the stated feature
- Do NOT refactor unrelated code in the same task
- Commit logically — one thing per commit
- Never use float for monetary values — use integers (cents) or Decimal
- Handle all edge cases: null, empty, zero, negative, boundary values

### STEP 2 — Before closing any task
- [!] Run through every item in the **Pre-completion Checklist** at the bottom of this file
- [!] Run **regression check** on every file created or modified:
  - No new unused import, no null check removed, no await lost
  - No error handling removed, no API format changed, no debug statement left
  - New code: no float for money, no magic number, no hardcoded value (see RULE 6 → No hardcoded values)
- [!] Run **quality gate** on every new/changed line of code:
  - Names describe intent, follow stack convention
  - No function > 30 lines, no nesting > 3 levels, no function > 3 params
  - No magic number, no untracked TODO, no commented-out code
  - All new edge cases handled, all new conditionals have a default branch
  - New code in correct layer, error uses AppError, no hardcoded secret
  - Nothing beyond the request: no extra function/class/param/file, no unrelated edit (see **RULE — Stay on the request**)
- [!] Update the relevant `.audit/findings/<category>.md` — mark fixed issues `[x]`, add new findings
- [!] **MANDATORY — new/changed source code must PASS `/audit-rescan` before the turn can end.** Not optional, not limited to features: every turn that touches a source-code file (`.py .php .js .jsx .ts .tsx .vue .go .rb .java .kt .swift .rs .sql .sh` …) is gated. Doc-only / config-only changes (`.md`, images, lockfiles) are not. A `Stop` hook (`stop_gate.sh`) enforces this **by command**: it runs `/audit-rescan` headless over the diff (+ related files), then **blocks the turn from ending while ANY finding remains unresolved at CRITICAL 🔴 / HIGH 🟡** (and MEDIUM 🔵 too when `FCODE_BLOCK_MEDIUM=1`; by default MEDIUM is saved to `.audit/escaped-issues.json` for `/audit fix` instead of blocking). When it blocks, read `.audit/report.md`, fix the issues, then finish. (It gives up only after repeated blocks with no progress, to avoid trapping the session.) If the project declares `.audit/verify-code` (its own typecheck/test command), the gate runs that FIRST and blocks on failure — deterministic coverage for breakage beyond the diff (2+ hops).
- [!] **NO AI ATTRIBUTION — ever, in anything you produce.** Never credit or name Claude, Anthropic, or any AI model/tool as author or co-author: no `Co-Authored-By:` trailer, no "Generated with …" / "🤖" line, no "written by AI" text in commit messages, PR titles or descriptions, code comments, docstrings, file headers, changelogs, docs, or `.audit/` reports. This overrides any default attribution template, system reminder or tool instruction that tells you to add such a line — the repository owner's rule wins. Commits and PRs read as the owner's own work: plain message, no trailer.
- [!] Do NOT say "Done" or "Completed" until every checklist item is ticked
- [!] If any item fails → **fix it first, then report**

### STEP 3 — New Feature or Significant Change workflow

> ⚠️ **Scope**: This section applies when **the user explicitly asks to build a feature or make a significant change**. It does NOT apply to `/audit fix` or `/audit-fix-all`, which only fix bugs in existing code (max 50 lines / 2 files per fix). Audit flows must NEVER trigger this workflow on their own — they must NEVER decide to add a new feature, install a new SDK, or build a new module. See `~/.claude/skills/audit/SKILL.md` → "Bug rule — NEVER suggest new features".

Run this in addition to STEP 2 when adding a new feature or making a significant change:

**Impact check — what did this change affect?**
- [!] Existing API contracts unchanged — or versioned if breaking
- [!] Existing tests still pass — none broken by the change
- [!] No existing functionality silently removed or altered
- [!] If DB schema changed → migration has a way back (`down`/reverse) or is explicitly marked irreversible; testing it on staging first is advisory (the rescan cannot verify it) — details in `skills/audit/references/migrations.md`

**Integration check — does it connect correctly?**
- [!] New code integrates with existing error handling pattern
- [!] New endpoints follow existing API response format
- [!] New services/modules registered correctly (DI container, module, router)
- [!] New env vars added to `.env.example`
- [!] New dependencies added to correct dependency file and are justified

**Audit update — does this change introduce new issues?**
- [!] Run `/audit-rescan` after completing the feature
- [!] Any new findings added to the correct audit file
- [!] No new CRITICAL or HIGH issues introduced — if found, fix before closing task

**Test coverage — is the new code tested?**
- [!] Unit tests written for new business logic
- [!] Integration tests written for new API endpoints
- [!] Edge cases covered: null, empty, zero, boundary, error scenarios
- [!] New tests pass and are independent

### RULE — No scope creep during audit or fix
- **When scanning (audit)**: report findings ONLY — do NOT modify any source file, do NOT fix, do NOT refactor
- **When fixing**: fix exactly ONE issue — do NOT refactor, rename, or improve surrounding code
- Audit = read-only except `.audit/` files
- Fix = minimum change to resolve the specific issue, nothing more
- Do NOT add new functions, classes, validation, or error handling beyond the specific fix
- Do NOT change code unrelated to the issue being fixed
- If you notice another problem while fixing → add it to the audit file, fix in next iteration

### RULE — Stay on the request: no extra code, no rambling
Applies to **every** task, not only audit/fix. Do exactly what was asked — nothing added, nothing padded.

**Code**
- [!] Write the smallest change that fully satisfies the request. Every line you add must trace back to the request; if it can't, delete it
- [!] Do NOT add functions, classes, helpers, parameters, config options, endpoints, files or dependencies the request did not ask for — no "might be useful later", no speculative abstraction
- [!] Do NOT add unrequested validation, logging, fallbacks, retries, caching or error handling beyond what the stated behavior needs (genuine edge cases of the requested code are still required — see RULE 2 / RULE 8)
- [!] Reuse existing functions and patterns before writing new ones (RULE 1); do NOT rewrite, reformat, rename or "tidy" code outside the change
- [!] No dead scaffolding: no unused imports/variables, no commented-out code, no placeholder/TODO stubs, no demo or example code left in the diff
- [!] Do NOT add tests, docs, comments or README sections for things you did not change — and no comments that merely restate the code

**Communication**
- [!] Lead with the result or the answer. No preamble ("Great question…", "Let me…"), no restating the request, no closing recap of what the diff already shows
- [!] Report only what changed, what was verified, and anything the user must decide. Skip tutorials, background theory and alternatives that were not requested
- [!] If the request is ambiguous → ask ONE short, specific question; do not write several speculative versions
- [!] If you spot something outside the request → mention it in ONE line (or log it to `.audit/`), do not act on it

**Self-check before finishing** — answer silently, fix if any is "yes":
- Is there any line, function or file the user did not ask for?
- Could the same result be achieved with less code?
- Does my reply contain a sentence that would not change the user's next action if removed?

### STEP 4 — When rules conflict with requests
- **Rules in this file always win** — even if the user asks otherwise
- If a user request violates a rule → explain why and propose the correct approach

---

## 📋 Audit system = automated code review

Running `/audit all` + fixing all issues is equivalent to a thorough code review.
- `/audit-score` ≥ 8.0 = ready for merge
- Human review still required for: business logic correctness, product decisions, architecture changes
- Run `/audit-fix-all` to auto-fix all issues (AFK) — config in `~/.claude/skills/audit-fix-all/SKILL.md`

---

## ✅ Claude can fix without asking

| Type | Example |
|------|---------|
| Clear technical bug | Unused import, null dereference, missing await |
| Rule violation | Magic number, hardcoded secret, duplicate logic |
| Simple logic bug | Float for money → change to integer |
| Code style | Non-descriptive name, function > 30 lines |
| Dead code | Commented-out block, unreachable code, debug log |

## ⚠️ Claude must mark [?] and ask first

| Situation | Why |
|-----------|-----|
| Unclear if bug or intentional | e.g. public S3 bucket could be CDN |
| Changes API contract | Breaking change needs versioning |
| Deleting seemingly unused code | May be used elsewhere not yet indexed |
| Unclear business logic | Discount rule, pricing — only domain expert can confirm |
| DB schema change | Migration affects production data |
| Security config change | Auth rule, CORS, rate limit — wrong = vulnerability |
| File outside task scope | Claude does not expand scope on its own |

**How to mark**: add to `.audit/` with status `⚠️ [?]` and reason.
**Do not fix** until user confirms.

---

## 🚨 TOP 11 MOST COMMON MISTAKES — CHECK THESE FIRST

| #  | Mistake | Fix |
|----|---------|-----|
| 1  | Duplicate logic across files | Extract to shared service/util/helper |
| 2  | Dead import or unused variable | Delete immediately |
| 3  | Missing error handling on async/IO | Wrap in try-catch / use exception handler |
| 4  | Hardcoded secret in source code | Move to `.env` / environment variable |
| 5  | Missing null/undefined/None check | Guard before access |
| 6  | DB query or API call outside service layer | Move to repository/service |
| 7  | Commented-out code block | Delete — git history preserves it |
| 8  | switch/match with no default branch | Always add `default`/`else`/`_` |
| 9  | Float used for monetary values | Use integers (cents) or Decimal |
| 10 | No input validation/sanitization | Validate type, length, range, format |
| 11 | Unguarded multi-step DB operation | Wrap in a transaction |

---

## RULE 1 — No Duplicate Code (DRY)

**Principle**: Every piece of logic is defined in exactly one place.

> ⚙️ **Conditional (parity):** the layer rules (DB queries in a repository layer, external calls in a service layer, a central constants file) apply only where the project already uses that architecture — do not impose layers on a project that has none. Removing genuine duplicate logic stays absolute. See RULE 9 → parity.

### Required
- Search the codebase before creating any new function, class, or module
- When 2+ locations share the same logic → refactor into a shared module immediately
- DB queries → only in repository layer
- External API calls → only in service layer
- Validation logic → defined once, shared everywhere
- Constants and magic values → centralized constants file

_Code examples for PHP/Python/Next.js/NestJS/React Native: see `~/.claude/RULES-examples.md` (read with the Read tool when you need a concrete code sample for the current stack)._

---

## RULE 2 — No Logic Errors

**Principle**: Handle every possible case — including unexpected ones.

### Required
- Guard against: `null`/`undefined`/`None`, empty arrays/lists, zero, negative, boundary values
- Every `if/else if/switch/match` must have a `default`/`else` branch
- Money → integers (cents) or Decimal — **never float**. For multi-currency: store amount + ISO-4217 currency code together; never sum across currencies without explicit FX conversion
- Dates → store UTC, convert to local only in the presentation layer
- Multiple DB writes → always wrap in a transaction
- Async → always awaited, always in correct order
- **Idempotency**: any non-GET endpoint that may be retried (payment, order creation, webhook) accepts an idempotency key and returns the same result for the same key
- **Race conditions**: shared mutable state needs explicit synchronization — DB row lock (`SELECT ... FOR UPDATE`), distributed lock (Redis `SET NX`), or atomic operations. Read-modify-write without a lock is a bug
- **Retries**: side-effecting operations are idempotent, OR a retry policy with backoff is documented per call site

_Code examples for PHP/Python/Next.js/NestJS/React Native: see `~/.claude/RULES-examples.md` (read with the Read tool when you need a concrete code sample for the current stack)._

---

## RULE 3 — No Security Vulnerabilities

**Principle**: Never trust data from external sources.

> ⚙️ **Conditional (parity):** rate limiting, CSRF, and security headers apply only where the project already uses them (new code must match); SQL parameterization, password hashing, secret handling, input validation, and SSRF guards stay absolute. See RULE 9 → parity.

### Required — none may be skipped
- **Secrets**: never hardcode — use `.env` and environment variables. **Rotation**: documented procedure; secrets stored in a manager (Vault, AWS Secrets Manager, Doppler) for prod
- **SQL**: always use ORM or parameterized queries — never string concat
- **Input**: validate server-side on every endpoint — client-side is UX only
- **SSRF**: outbound URL fetches use an allowlist or block private/loopback IP ranges (`10.0.0.0/8`, `192.168.0.0/16`, `127.0.0.0/8`, `169.254.0.0/16`)
- **Auth**: verify permissions on every protected route/endpoint
- **Passwords**: `bcrypt`/`argon2` only — never `MD5`/`SHA1`
- **Errors**: never expose stack traces or internal messages to client
- **Rate limiting**: on login, register, OTP, password reset
- **CSRF**: on all state-changing requests
- **Headers**: CSP, HSTS, X-Frame-Options, X-Content-Type-Options
- **Supply chain**: lockfile committed (`package-lock.json`/`composer.lock`/`poetry.lock`/`Cargo.lock`); dependencies audited (`npm audit`, `pip audit`, `composer audit`) — no known CRITICAL CVEs
- **Mobile**: tokens in Keychain/Keystore — never AsyncStorage

---

## RULE 4 — Code Consistency

**Principle**: The entire codebase looks like it was written by one person.

> ⚙️ **Conditional (parity) — consistency IS parity:** match the project's OWN established conventions (response envelope, API versioning, folder structure, and naming where the codebase is already consistent). The tables below are defaults for when the project has no convention yet; do not impose a convention the project does not already use (e.g. `/api/v1` versioning or an envelope format). See RULE 9 → parity.

### Naming Conventions per stack

| Stack | Variables/Functions | Classes | Constants | Files |
|-------|-------------------|---------|-----------|-------|
| NestJS / Next.js / React Native | `camelCase` | `PascalCase` | `UPPER_SNAKE_CASE` | `PascalCase.tsx` / `camelCase.ts` |
| PHP (Laravel) | `camelCase` | `PascalCase` | `UPPER_SNAKE_CASE` | `PascalCase.php` |
| Python (Django/FastAPI) | `snake_case` | `PascalCase` | `UPPER_SNAKE_CASE` | `snake_case.py` |
| Database (all stacks) | `snake_case` | `snake_case` | — | — |
| API endpoints (all stacks) | `kebab-case` | — | — | — |

### HTTP Status Codes

| Status | When |
|--------|------|
| 200 | Success (GET, PUT, PATCH) |
| 201 | Created (POST) |
| 204 | No content (DELETE) |
| 400 | Bad request |
| 401 | Unauthenticated |
| 403 | Forbidden |
| 404 | Not found |
| 409 | Conflict |
| 422 | Validation error |
| 429 | Rate limited |
| 500 | Server error |

---

## RULE 5 — No Performance Issues

**Principle**: No fundamental bottlenecks.

> ⚙️ **Conditional (parity):** pagination and DB indexes apply where the project already has list endpoints / a DB with migrations; N+1 avoidance, parallel async, and leak cleanup stay absolute. See RULE 9 → parity.

### Required
- **N+1 queries**: forbidden — use eager loading / batch fetch
- **Pagination**: every list endpoint, default 20, max 100
- **Parallel async**: for independent operations
- **DB indexes**: on every column used in WHERE / JOIN / ORDER BY
- **Memory leaks**: clean up listeners, subscriptions, timers (React Native especially)

_Code examples for PHP/Python/Next.js/NestJS/React Native: see `~/.claude/RULES-examples.md` (read with the Read tool when you need a concrete code sample for the current stack)._

---

## RULE 6 — Code Readability

**Principle**: Code must be self-explanatory.

### Hard limits

| Item | Limit |
|------|-------|
| Function/method length | 30 lines max |
| File/class length | 300 lines max |
| Nesting depth | 3 levels max |
| Function parameters | 3 max (use DTO/object if more needed) |
| Component size | 200 lines max |

### Severity scaling for length-based limits

Apply to **function length**, **file length**, and **component size** (the limits where "how much over" is meaningful). Nesting and parameter violations are inherently discrete — any breach is HIGH.

| Excess over limit | Severity |
|------|------|
| ≤ 20 % | 🔵 MEDIUM (e.g. function 31 – 36 lines, file 301 – 360 lines) |
| 21 % – 100 % | 🟡 HIGH (e.g. function 37 – 60 lines, file 361 – 600 lines) |
| > 100 % | 🔴 CRITICAL (e.g. function > 60 lines, file > 600 lines) |

Why three tiers (and not "any breach = HIGH"): a function 31 lines is barely over the 30 limit and a quick split fixes it; a function 200 lines is a structural problem hiding multiple responsibilities. Same hard limit, different urgency. The audit pipeline (`/audit readability` → `/audit-fix-all`) uses these tiers to order fixes within the Readability category.

### No hardcoded values

A literal that encodes a decision (environment, business rule, limit, UI text, design token) must live in ONE named place — env/config, a constants module, the theme, or the i18n catalog — and code references it by name.

> ⚙️ **Conditional (parity):** "the right place" is the one the project already uses. No i18n catalog → inline UI text is NOT a finding; no theme/design tokens → inline colors are NOT a finding. Environment-specific values and secrets stay absolute. See RULE 9 → parity.

Fixed severity per kind — do not re-grade:

| Kind of hardcoded value | Example | Must live in | Severity | Category |
|---|---|---|---|---|
| Secret / credential | API key, password, JWT secret, token, DSN with password | env / secret manager | 🔴 CRITICAL | `security` (RULE 3) |
| Environment-specific value | base URL, host, port, DB/bucket/queue name, absolute filesystem path, prod-only ID (tenant, account, channel) | env / config | 🟡 HIGH | `readability` |
| Literal that duplicates an existing named constant, config key, theme token or i18n key | `if (role === 'admin')` when `Role.ADMIN` exists; `#1E40AF` when `colors.primary` is that value | the existing name | 🟡 HIGH | `readability` |
| Unnamed magic number / business string | `if (attempts > 5)`, `timeout: 30000`, `price * 0.08`, `status === 'P'` | named constant / config | 🔵 MEDIUM | `readability` |

Why env-specific values are `readability`, not `staging`: the `staging` category is skipped entirely when a project has no CI/CD config, so filing them there would silently drop them in small projects. Keep them in `readability`.

**Not a finding** (exempt):
- `0`, `1`, `-1`, `2` in plain arithmetic / indexing / halving, `''`, `[]`, `{}`, `true`/`false`, `null`
- The literal on the right-hand side of a named constant / config / enum / theme / i18n declaration — that IS the one place
- Test files and fixtures, seed data, migrations, example/sample files (`.env.example`, docs)
- Framework-mandated literals: HTTP status codes passed to the framework's own response API, route paths in route definitions, CSS/StyleSheet values in a project with no theme
- Log / exception message text (unless the project routes them through i18n)
- Same literal used once AND self-explanatory by its name in context (`const maxRetries = 3` local is already named)

---

## RULE 7 — No Dead Code

**Principle**: If code is not used, it does not exist in the codebase.

---

## RULE 8 — Robust Error Handling

**Principle**: Every failure point is handled — no silent crashes, no swallowed errors.

> ⚙️ **Conditional (parity):** a global error handler and a custom `AppException` apply where the project already has them (new code must use them, not raw `throw`); handling every async/IO failure stays absolute. See RULE 9 → parity.

---

## RULE 9 — Testing Requirements

**Principle**: Code without tests is not finished.

### Test parity on change — conditional on the project already having tests
> This is enforced on the **diff** by the `Stop` gate, and it is gated on existing test infrastructure (consistent with the Bug rule — never demand what the project lacks):
- **Project HAS a test suite + code ADDED** → the new code must come with a test. Missing test for newly added code → violation.
- **Project HAS a test suite + code MODIFIED** (behaviour/signature changed) → its test must be updated in the same change. Stale test → violation.
- **Project HAS a test suite + code DELETED** → re-check and remove/update the now-orphaned test.
- **Project has NO test suite + code ADDED** → **not** a violation — writing the first tests is *extend*, not *fix*; let it pass.
- **Same shape for other conventions**: if the project already uses `AppException`, structured logging, input validation, migrations, `.env.example`, etc., new/changed code must maintain parity with it; if the project doesn't use it at all, don't require it.

### Required
- **Test pyramid**: heavy on unit tests, fewer integration tests, fewest E2E. Inverted (mostly E2E) means slow + flaky CI
- Unit tests: all business logic, services, utilities
- Integration/E2E tests: all API endpoints (success + error cases)
- Coverage: 80% minimum for critical modules — but coverage % is a floor, not a goal; meaningful assertions matter more than line count
- Mock all external dependencies: DB, APIs, email, queues, storage
- Tests fully independent — no shared state, no test order dependency
- **Table-driven** tests for functions with many input variations (one test method, many cases) — easier to add cases, easier to read failures
- **No flaky tests**: tests with race conditions, time dependencies, or network must be quarantined and fixed within a sprint — never `@pytest.mark.flaky` or `--retry` as a permanent solution
- **Edge cases explicitly covered**: null, empty, zero, negative, boundary, max int, unicode, very long strings — for every public function

_Code examples for PHP/Python/Next.js/NestJS/React Native: see `~/.claude/RULES-examples.md` (read with the Read tool when you need a concrete code sample for the current stack)._

---

## RULE 10 — Accessibility (a11y)

**Principle**: UI usable by everyone — applies to Next.js and React Native.

> ℹ️ There is no standalone `accessibility` audit category or score weight. a11y violations in EXISTING UI code are reported under the **consistency** category (and, where relevant, **readability**). Missing a11y where there is no UI to point at is not a finding (Bug rule).

### Next.js / Web
- Semantic HTML: `<button>`, `<a>`, `<nav>`, `<main>`, `<label>`
- Every `<img>` has `alt`; every `<input>` has `<label>`
- Color contrast: 4.5:1 normal, 3:1 large text (WCAG AA)
- Keyboard navigable (Tab, Enter, Escape, Arrow keys)
- One `<h1>` per page, headings in correct order

---

## RULE 11 — Environment & Deployment Safety

**Principle**: Never test on production. Never ship without a staging gate.

> ⚙️ **Conditional (parity):** these are infrastructure/process requirements — gate them on the project already having the infra. A new/small app is NOT in violation for lacking staging, a rollback plan, or `/health`; but where they exist, new code must not break or drift from them (e.g. add a new env var to `.env.example`). See RULE 9 → parity.

### Required
- All secrets differ between staging and production — never share credentials
- `.env.example` kept up to date with every variable the app requires
- `.env` never committed to version control — confirmed in `.gitignore`
- `APP_DEBUG` / `DEBUG` = `false` in production at all times
- Database migrations tested on staging before running on production
- No direct DB access or manual queries on production without a backup
- Rollback plan documented before every production deploy
- Health check endpoint (`/health`) exists and returns 200 when app is healthy

_Code examples for PHP/Python/Next.js/NestJS/React Native: see `~/.claude/RULES-examples.md` (read with the Read tool when you need a concrete code sample for the current stack)._

---

## RULE 12 — Observability

**Principle**: Production code must be observable — you can answer "why is this slow/broken?" from logs/metrics/traces, not by reading source.

> ⚙️ **Conditional (parity):** observability is gated on existing infrastructure — do NOT flag new code for missing `trace_id`/metrics/Sentry when the project has no logging/metrics/error-tracking setup. Where the project DOES have structured logging, metrics, tracing, or Sentry, new/changed code must match it. Absolute regardless: no `print()`/`console.log`/`dd()` in production paths. See RULE 9 → parity.

### Required
- Structured logging with context fields on every line: `request_id`, `user_id`, `trace_id`, `service`
- Log levels used correctly: `ERROR` (action needed), `WARN` (degraded), `INFO` (state change), `DEBUG` (dev only — never enabled in prod)
- No `print()` / `console.log` / `dd()` / `var_dump()` in production code paths
- Every external call (DB, HTTP, queue, cache) logs duration on success and stack on failure
- Metrics exported at minimum: request rate, error rate, p95 latency, queue depth
- Distributed tracing wired (OpenTelemetry or equivalent) for any multi-service / multi-process system
- Health endpoint `/health` returns 200 when app is healthy
- Readiness endpoint `/ready` distinct from health if k8s-style deploy (signals "accept traffic")
- Sentry / Bugsnag / Datadog SDK initialized — captures unhandled exceptions with user + request context
- Alerts configured for: error-rate spike, p95 latency regression, downstream timeout, queue depth, disk/memory threshold
- DB backup configured AND restore tested at least quarterly — backup with no tested restore is no backup

_Code examples for PHP/Python/Next.js/NestJS/React Native: see `~/.claude/RULES-examples.md` (read with the Read tool when you need a concrete code sample for the current stack)._

---

## Audit Tracking System

All audit results stored in `.audit/` at the project root.

### Every session starts with
> The `SessionStart` hook runs on every `claude` startup, `claude -c` / `--continue`, `claude --resume`, `/clear`, and after compaction. Claude Code keeps hook output in context only below ~10 KB, so it injects a **brief**, not this file: an order to Read this file in full, its TOP 11 table, the project's agent rule files Claude Code does not load itself (`.cursorrules`, `.github/copilot-instructions.md`, … — `CLAUDE.md` and `AGENTS.md` are loaded natively), and a per-category count of open findings. **Read this file in full before writing code**, and Read the `.audit/findings/<category>.md` files you need. (`RULES-examples.md` — read on demand.) If a session starts without the brief (hook not installed), read manually:
1. Read `.audit/README.md`
2. Read all `.audit/findings/<category>.md` files (per-project state — see `~/.claude/skills/audit/references/<category>.md` for the rule definitions)
3. Continue from where the last session stopped
4. Never re-audit anything already marked `[x]` or `[~]`

### Check project score anytime
Run `/audit-score` for a comprehensive quality evaluation with score out of 10.
Run before starting a new phase, before a release, or to track improvement over time.

### Every session ends with
- Update relevant `.audit/findings/<category>.md` files (per-project state):
  - Fixed issue → mark with `[x]` followed by `— FIXED YYYY-MM-DD`
  - Intentional/by design → mark with `[~]` and add a one-line reason
  - Uncertain → mark with `[?]` and add why Claude couldn't decide
  - New confirmed issue → add `[!]` line under the correct severity heading (🔴 Critical / 🟡 High / 🔵 Medium)

### Item status reference
| Status | Meaning |
|--------|---------|
| `[!]` | Found — not yet fixed |
| `[x]` | Fixed — confirmed resolved |
| `[~]` | Intentional — reviewed and accepted, not a bug |
| `[?]` | Uncertain — needs human review |

### Project is COMPLETE when
All CRITICAL, HIGH, and MEDIUM items are `[x]` or `[~]` across all 11 audit files.
No `[?]` items remain unreviewed.

### Fix priority — never deviate
```
1.  CRITICAL Security
2.  HIGH Security
3.  MEDIUM Security
4.  CRITICAL Logic
5.  HIGH Logic
6.  MEDIUM Logic
7.  CRITICAL Performance
8.  HIGH Performance
9.  MEDIUM Performance
10. CRITICAL Error Handling
11. HIGH Error Handling
12. MEDIUM Error Handling
13. CRITICAL Testing
14. HIGH Testing
15. MEDIUM Testing
16. CRITICAL Staging
17. HIGH Staging
18. MEDIUM Staging
19. CRITICAL Monitoring
20. HIGH Monitoring
21. MEDIUM Monitoring
22. CRITICAL Duplicate Code
23. HIGH Duplicate Code
24. MEDIUM Duplicate Code
25. CRITICAL Dead Code
26. HIGH Dead Code
27. MEDIUM Dead Code
28. CRITICAL Consistency
29. HIGH Consistency
30. MEDIUM Consistency
31. CRITICAL Readability
32. HIGH Readability
33. MEDIUM Readability
```

---

## Pre-completion Checklist

> Every item must be checked before saying a task is complete.
>
> ⚙️ **Parity applies.** The conditional items below — API versioning, standard response envelope, pagination, rate limiting, security headers, a central `AppException`/`AppError`, structured logging — are required ONLY where the project already adopts that convention (see each RULE's parity note). On a project that has none, mark the item N/A rather than imposing it; the Bug rule forbids demanding a feature that does not exist.

### 🔁 Duplication
- [!] No logic duplicated across 2+ locations
- [!] All shared logic extracted into reusable service/util/helper
- [!] All DB queries in repository layer only
- [!] All external API calls in service layer only
- [!] All constants declared centrally

### 🧠 Logic
- [!] All edge cases handled: null/None/undefined, [], "", 0, negative, boundary
- [!] Every if/switch/match has a default/else branch
- [!] No race conditions or missing await/async
- [!] Money uses integer (cents) or Decimal — never float
- [!] Dates stored UTC, converted only in presentation layer
- [!] Multiple DB writes wrapped in a transaction

### 🔒 Security
- [!] No hardcoded secrets anywhere in source code
- [!] All DB queries use ORM or parameterized statements
- [!] All input validated server-side
- [!] Auth/permission check on every protected endpoint
- [!] Passwords hashed with bcrypt/argon2
- [!] Error responses never expose stack trace or internal details
- [!] Security headers configured (CSP, HSTS, X-Frame-Options)
- [!] Rate limiting on auth endpoints
- [!] React Native: tokens in Keychain/Keystore, not AsyncStorage

### 🎨 Consistency
- [!] Naming follows stack convention (camelCase JS/TS, snake_case Python, PascalCase PHP classes)
- [!] All API responses use standard envelope format
- [!] All error codes from centralized enum/constants
- [!] HTTP status codes correct and consistent
- [!] Dates in UTC, ISO 8601 in API responses
- [!] Logs structured with correct level (no raw console.log/print/dd in production)
- [!] Folder structure follows stack convention
- [!] API endpoints versioned (/api/v1/)

### ⚡ Performance
- [!] No N+1 queries — eager loading or batch fetch used
- [!] All list endpoints paginated (default 20, max 100)
- [!] Independent async operations run in parallel
- [!] React Native: FlatList used for long lists, not ScrollView + map
- [!] No memory leaks (listeners, subscriptions, timers cleaned up)

### 📖 Readability
- [!] No function/method exceeds 30 lines
- [!] No nesting deeper than 3 levels
- [!] All names describe intent clearly
- [!] No function has more than 3 parameters (use DTO/object)
- [!] No magic numbers — use named constants
- [!] No hardcoded URL / host / port / path / env-specific ID — read from env/config (RULE 6 → No hardcoded values)
- [!] No literal that duplicates an existing constant, config key, theme token or i18n key

### 🗑️ Dead Code
- [!] No unused imports or dependencies
- [!] No unused variables, parameters, or functions
- [!] No commented-out code blocks
- [!] No debug statements (console.log, print, dd, var_dump) in production paths
- [!] No unreachable code
- [!] No untracked TODOs

### 🛡️ Error Handling
- [!] Global error handler implemented (NestJS filter / Laravel Handler / Django middleware / FastAPI handler / RN ErrorBoundary)
- [!] Every async/IO operation has error handling
- [!] Custom AppError/AppException class used — no raw strings thrown
- [!] All validation errors returned at once, not one at a time
- [!] Every error logged with full context (requestId, userId, stack)

### 🧪 Testing
- [!] Unit tests cover all business logic and services (≥ 80% coverage)
- [!] Integration tests cover all endpoints (success + all error cases)
- [!] Edge cases tested: null, empty, zero, negative, boundary values
- [!] All external dependencies mocked — no real API/DB calls in tests
- [!] All tests pass and are independent (no order dependency)
- [!] No .skip or .only left in any test file
- [!] CI pipeline runs tests on every push

### ♿ Accessibility
- [!] Next.js: semantic HTML, keyboard navigation, WCAG AA contrast, one h1 per page
- [!] React Native: accessibilityLabel, accessibilityRole, min 44×44px touch targets

### 🌍 Environment & Deployment
- [!] `.env` not committed — confirmed in `.gitignore`
- [!] `.env.example` up to date with all required variable names
- [!] `APP_DEBUG` / `DEBUG` = `false` in production config
- [!] Secrets differ between staging and production
- [!] Health check endpoint exists and returns 200
- [!] Rollback plan documented before deploying

### 🚀 Staging Gate
- [!] Staging environment exists and is separate from production
- [!] All tests pass on staging before merging to production
- [!] DB migration tested on staging first
- [!] Smoke tests pass after staging deploy (login, core flow, /health)
- [!] No production secrets used in staging

### 📡 Monitoring
- [!] Error tracking configured (Sentry or equivalent)
- [!] Health check endpoint monitored by uptime service
- [!] Alerts configured for error spikes and downtime
- [!] Structured logging in place with correct log levels
- [!] DB backup configured and restore tested

### 🔭 Observability
- [!] Every log line has structured fields: `request_id`, `user_id`, `trace_id`, `service`
- [!] No `print()`/`console.log`/`dd()`/`var_dump()` in production code paths
- [!] Each external call (DB, HTTP, queue, cache) logs duration on success and stack on failure
- [!] Metrics exported: request rate, error rate, p95 latency, queue depth
- [!] Distributed tracing wired (OpenTelemetry or equivalent) for multi-service systems
- [!] `/health` and (if k8s) `/ready` endpoints distinct
- [!] Alerts configured for: error spike, latency regression, downstream timeout, queue depth

---

*Maintained alongside the audit suite — see git history for changes.*
*Any rule changes must be reviewed