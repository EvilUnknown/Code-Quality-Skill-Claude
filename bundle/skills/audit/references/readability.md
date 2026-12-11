# Readability Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/readability.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.
>
> **Source of truth**: `RULES-CODE-QUALITY.md` → RULE 6. Numbers below are mirrored from there — if they ever drift, RULES-CODE-QUALITY.md wins.

This category is the detector for **RULE 6 — Code Readability**: the hard limits (measurable — line count, depth count, param count, no judgment required) and **No hardcoded values** (see the section below).

### Hard limits (from RULES-CODE-QUALITY.md RULE 6)

| Item | Limit | How to detect |
|---|---|---|
| Function / method length | **30 lines** | count between `def`/`function`/`fun` start and end of body |
| File / class length | **300 lines** | `wc -l` per file |
| Nesting depth | **3 levels** | count maximum indent / brace depth inside any function body |
| Function parameters | **3 max** | parse signature; named/keyword args count too |
| React / RN component size | **200 lines** | `wc -l` per `.tsx/.jsx` exporting a component |

Lines counted = non-blank, non-comment **logical lines** (what a reviewer would count). Use the project's existing linter if it already enforces a line-count rule; otherwise count manually with the same convention.

### Skip rules — auto-detected before scanning
Claude Code checks the codebase before auditing and skips irrelevant items:

| If project has NO... | Skip these checklist items |
|---------------------|---------------------------|
| React / Next.js / React Native code | `Component size 200` line check |
| Python files | Python-specific checks |
| PHP files | PHP-specific checks |
| TypeScript / JavaScript files | TS/JS-specific checks |
| Backend / API code | Service / repository layer checks |

**Never add an issue for something that doesn't exist in this project.**
- Absent feature/file/class → drop the check silently (no finding, no `[!]`).
- Present feature/file/class with a bug → report it.
- The audit detects BUGS in existing code; it never proposes new features. See `SKILL.md` → "Bug rule — NEVER suggest new features".

Examples for this category (every check below targets EXISTING code — that is the right shape):
- ✅ `UserService.handle()` is 67 lines → report as `🔴 CRITICAL` (37 over the 30-line limit = 123% over → >100% bracket) with split suggestion.
- ✅ `app.module.ts` is 412 lines → report as `🟡 HIGH` (112 over the 300-line limit = 37% over → 21–100% bracket).
- ✅ `process()` has 5 params (`id, name, email, phone, role`) → report — suggest DTO.
- ✅ React component `Dashboard.tsx` is 287 lines → report — extract sub-components.
- ✅ Inside `validateOrder()` there are 4 nested `if` levels → report.
- ❌ Project has only 3 files, all short → nothing to report. Do NOT suggest "split into more files".

### Severity assignment

See **`RULES-CODE-QUALITY.md` → RULE 6 → Severity scaling for length-based limits** — that's the source of truth. Summary: ≤ 20 % over → 🔵 MEDIUM, 21 – 100 % → 🟡 HIGH, > 100 % → 🔴 CRITICAL. Nesting and parameter breaches are discrete → always 🟡 HIGH.

If RULES-CODE-QUALITY.md and this file ever disagree, RULES-CODE-QUALITY.md wins.

### No hardcoded values (from RULES-CODE-QUALITY.md RULE 6)

Severity is fixed per kind — copy it, do not re-grade:

| Kind | Severity | Category |
|---|---|---|
| Secret / credential | 🔴 CRITICAL | `security` — leave to `security.md`, do not double-report here |
| Environment-specific value (URL, host, port, DB/bucket/queue name, absolute path, prod-only ID) | 🟡 HIGH | `readability` |
| Literal duplicating an existing constant / config key / theme token / i18n key | 🟡 HIGH | `readability` |
| Unnamed magic number / business string | 🔵 MEDIUM | `readability` |

Env-specific values stay in `readability` on purpose — `staging` is skipped when the project has no CI/CD config, which would drop them.

How to detect:
- Grep source for `https?://`, `localhost`, `127.0.0.1`, `:\d{4,5}\b`, absolute paths (`/home/`, `/var/`, `C:\\`), long numeric/UUID IDs.
- For each literal in a comparison, timeout, limit, rate, price or retry count, check whether a named constant/config already holds it (`grep` the constants/config/theme/i18n files for the same value).
- Skip the exemptions listed in RULE 6 → No hardcoded values (trivial `0/1/-1/2`, declaration right-hand sides, tests/fixtures/seeds/migrations/examples, framework-mandated literals, log text).

Examples:
- ✅ `fetch('https://api.prod.example.com/orders')` in a service while the project reads `API_BASE_URL` elsewhere → 🟡 HIGH, use the config value.
- ✅ `if (user.role === 'admin')` and `enum Role { ADMIN = 'admin' }` exists → 🟡 HIGH, use `Role.ADMIN`.
- ✅ `await sleep(30000)` with no name → 🔵 MEDIUM, extract `RETRY_DELAY_MS`.
- ❌ Project has no i18n library → inline button text is NOT a finding.
- ❌ `export const MAX_UPLOAD_MB = 10` → that IS the named place, not a finding.
- ❌ `expect(total).toBe(42)` in a test → exempt.

---

## Checklist — Per Stack

### NestJS
- [!] No `.ts` file exceeds 300 lines (split into modules / extract services)
- [!] No method on a `@Controller` / `@Injectable` exceeds 30 lines
- [!] No method body has nesting deeper than 3 levels (`if`/`for`/`try` combined)
- [!] No method takes more than 3 parameters — use a DTO when more state is needed
- [!] No DTO/entity class exceeds 300 lines — split related fields into sub-types
- [!] No module file (`*.module.ts`) exceeds 300 lines — break into feature modules

### Next.js
- [!] No `.ts` / `.tsx` file exceeds 300 lines (route handler, server action, util)
- [!] No React component exceeds 200 lines — extract sub-components or hooks
- [!] No custom hook exceeds 30 lines — split into smaller hooks
- [!] No utility / server action function exceeds 30 lines
- [!] No JSX block has nesting deeper than 3 levels — extract sub-component
- [!] No component / hook / util takes more than 3 props/params — use a props object / DTO
- [!] No page component (`page.tsx` / `layout.tsx`) exceeds 200 lines

### PHP (Laravel)
- [!] No `.php` file exceeds 300 lines — split controllers into multiple, extract services
- [!] No controller method or service method exceeds 30 lines
- [!] No method body has nesting deeper than 3 levels
- [!] No method takes more than 3 parameters — use a Request/DTO/Form Request
- [!] No Eloquent model file exceeds 300 lines — extract scopes / casts / observers
- [!] No `routes/web.php` / `routes/api.php` file exceeds 300 lines — split into route groups

### Python — Django
- [!] No `.py` file exceeds 300 lines — split views into class-based views or modules
- [!] No view function or method exceeds 30 lines
- [!] No function body has nesting deeper than 3 levels
- [!] No function/method takes more than 3 parameters — use a dataclass / kwargs dict
- [!] No `models.py` exceeds 300 lines — split models into modules
- [!] No `serializers.py` exceeds 300 lines — split per resource
- [!] No `urls.py` exceeds 300 lines — use `include()` to nest routers

### Python — FastAPI
- [!] No `.py` file exceeds 300 lines — split routers per resource
- [!] No path-operation function exceeds 30 lines — extract logic into a service
- [!] No function body has nesting deeper than 3 levels
- [!] No path-operation takes more than 3 non-`Depends` parameters — use a Pydantic schema
- [!] No Pydantic schema file exceeds 300 lines — split per resource

### React Native
- [!] No `.ts` / `.tsx` file exceeds 300 lines
- [!] No screen / component exceeds 200 lines — extract sub-components or move logic to hooks
- [!] No custom hook exceeds 30 lines
- [!] No JSX nesting deeper than 3 levels — extract sub-component
- [!] No component / hook takes more than 3 props/params — use a props object
- [!] No `StyleSheet.create()` block exceeds 200 lines — split per component group
- [!] No navigator file exceeds 300 lines — split per stack/tab

### All Stacks — Common
- [!] No function/method exceeds 30 lines (any language)
- [!] No file exceeds 300 lines (any language)
- [!] No function body has nesting deeper than 3 levels
- [!] No function takes more than 3 parameters
- [!] No constants file exceeds 300 lines — group by domain into separate files
- [!] No test file exceeds 300 lines — split per feature / per function under test
- [!] No god class with > 7 methods that mixes unrelated responsibilities
- [!] No hardcoded URL / host / port / absolute path / env-specific ID — read from env/config
- [!] No literal that duplicates an existing constant, config key, theme token or i18n key
- [!] No unnamed magic number / business string — named constant
