---
name: audit-rescan
description: Trigger ONLY on /audit-rescan or "rescan recent changes / check if safe to ship / verify after edits". Scans ONLY git-diff files for NEW issues not in .audit/findings/. Verdict: SAFE TO CLOSE / NEEDS FIXES FIRST. For full sweep use /audit all, for overall score use /audit-score.
compatibility: Requires python3 (≥3.6), bundled render.py at $HOME/.claude/skills/audit/scripts/render.py, and git
allowed-tools: Bash Read Write Edit
---

# Audit Rescan — delta scan

Scan only files that changed recently and report **new** issues not already tracked.

## ⚡ Gate mode vs manual mode — read this first

`FCODE_RESCAN_RUNNING` set means `stop_gate.sh` spawned you headless. It reads **only
`.audit/scan-issues.json`** and throws your stdout away — no human ever sees it. The
main session is blocked waiting the whole time, so every avoidable turn is dead latency.

| Step | Manual run | Gate run (`FCODE_RESCAN_RUNNING` set) |
|---|---|---|
| `.audit/scan-issues.json` (all severities) | write | **write — this is the only output that matters** |
| `.audit/open-issues.json` | write | skip |
| `render.py perspective` / `render.py open-issues` | run | skip |
| Read + paste `.audit/report.md` | do | skip |
| Verdict line (`✅ SAFE TO CLOSE` …) | print | skip |
| `.audit/perspective.json` | write | skip — judge the 5 angles in your head, file any `issue` straight into `scan-issues.json` |
| Category references | read what applies | read what applies |

Everything else — the category sweep, blast-radius context, linters, the 5-Angle
judgement — runs **identically** in both modes. Gate mode drops reporting, never rigor.

## Before running

0. **First-run bootstrap** — if `.audit/` doesn't exist yet, run:
   `python3 "$HOME/.claude/skills/audit/scripts/render.py" bootstrap`
1. Read `RULES-CODE-QUALITY.md` (project root or `~/.claude/RULES-CODE-QUALITY.md`)
1b. Load the project's own agent rules and skills per `~/.claude/skills/audit/references/project-context.md` — **project rules win**; include nested `CLAUDE.md` in the changed files' directories
2. Read all `.audit/findings/<category>.md` (per-project state) to recognize already-tracked issues
3. Determine the changed files:
   - **Gate run** (`FCODE_RESCAN_RUNNING` is set) → read the authoritative list the Stop gate just wrote to `.audit/.changed-files`. Scan **exactly** that list — the gate may have capped a runaway diff (`FCODE_MAX_DIFF_FILES`, default 40) and parked the remainder in `.audit/.changed-files-deferred`; those are the *next* turns' work, not yours.
   - **Manual run** (flag unset) → compute it fresh and **ignore any stale `.audit/.changed-files`**: a git repo → `git status --porcelain` / `git diff --name-only HEAD`; a non-git project that has a shadow → `git --git-dir=.audit/.shadow --work-tree=. status --porcelain`.
   - If `.audit/.changed-files-deferred` is non-empty, the diff you were given is a **slice**, not the whole change. Never print `✅ SAFE TO CLOSE` off a slice — say how many files were deferred and that they scan on the following turns.

## Follow-up mode (gate run only) — re-check, don't re-sweep

If `.audit/.followup-files` exists, the gate already blocked this diff once and the main session has edited in response. Then:

1. **Re-check every issue** in `.audit/.prev-issues.json`: re-read the cited file/line. Still present → keep it in `scan-issues.json`. Fixed (or file deleted) → drop it.
2. **Run the full sweep** (categories, 5-Angle, blast radius, linters) **only on the files listed in `.followup-files`** — those are the lines the fix touched or introduced. An empty list means nothing changed: step 1 alone.
3. Files **not** listed were fully scanned on the previous pass and are unchanged: do not re-sweep them for new issues (a fresh LLM pass on unchanged code just surfaces different nits and prolongs the block loop). They are still in scope as 1-hop *related* files of a listed file.
4. `scan-issues.json` must hold **both** the still-open previous issues **and** any new ones.

No `.followup-files` → ignore this section; do the normal full scan of `.changed-files`.

## What to skip

- **Hidden files and folders** (any path component starting with a dot) — **EXCEPT `.env*` and `.github/`**, which stay auditable. So skip `.audit/`, `.claude/`, `.git/`, `.vscode/`, `.venv/`, `.idea/`, … but DO scan `.env*` (committed secrets) and `.github/` (CI security).
- Anything already listed in `.audit/findings/` as `[!]`, `[x]`, `[~]`, or `[?]`.

## ⛔ Bug rule — NEVER suggest new features

The rescan reports BUGS in code that EXISTS in the diff. It never proposes features the project lacks.

If a check targets a feature/file/class that the project simply does not contain, drop the check silently — do NOT add a finding, even if the rule reference lists it. See the `audit` skill's `SKILL.md` → "Bug rule — NEVER suggest new features" for the full table and examples (no Sentry → not a finding, no `/health` → not a finding, no `AppException` → not a finding, etc.).

Quick test before writing any finding:
**"Does the codebase already contain the thing this check targets?"** YES → check it. NO → drop it.

## Category checks — defer to `audit` references

For per-category check items, read the matching reference (these are the same checklists that `/audit <category>` uses, so a rescan flags the same kinds of issues just on the changed-file slice):

```
~/.claude/skills/audit/references/security.md
~/.claude/skills/audit/references/logic.md
~/.claude/skills/audit/references/performance.md
~/.claude/skills/audit/references/error-handling.md
~/.claude/skills/audit/references/duplicate.md
~/.claude/skills/audit/references/dead-code.md
~/.claude/skills/audit/references/consistency.md
~/.claude/skills/audit/references/testing.md
~/.claude/skills/audit/references/staging.md
~/.claude/skills/audit/references/monitoring.md
~/.claude/skills/audit/references/readability.md
```

Each reference has its own Skip rules table; apply them. Skip an entire category if its Skip condition is met (e.g. no test files → skip testing).

## Apply per-changed-file

For each changed file, sweep the relevant categories. Pay extra attention to:

- new API endpoints (security + consistency)
- new DB queries (performance + logic)
- new external calls (error-handling: timeout, retry, log)
- new imports without usage (dead code)
- new business logic without tests (testing)
- new env vars not in `.env.example` (staging/monitoring)
- new hardcoded values — secret (security), URL/host/port/path/env-specific ID, literal duplicating an existing constant, unnamed magic number (readability; severities fixed in `RULES-CODE-QUALITY.md` → RULE 6 → No hardcoded values)

## Related-file context — check the blast radius

Do not judge a changed file in isolation. For each changed file, pull in its **directly related files** so the AI review has real context:

- **Outgoing (what it uses):** the project modules the changed file imports — `import` / `require` / `use` / `include` / `from … import`. Resolve to project paths and read them.
- **Incoming (what uses it):** files that import or reference the changed file. Find them, e.g.:
  ```
  grep -rl "<module-name-or-basename>" <src-dir> --include='*.<ext>' 2>/dev/null
  ```

Read these related files **for context**, then report issues the change **introduces across the boundary**:

- Changed a function/method signature, return type, or thrown error → a caller in a related file now passes wrong args or mishandles the result.
- Renamed / removed an export that is still imported elsewhere.
- Changed a shared constant, DB column, enum, or API response shape a related file depends on.
- New assumption in the edited code (null, empty, unit, currency, ordering) that an existing caller violates.

⛔ **Scope guard — this is NOT a full audit of the related files:**
- Report ONLY issues **caused by, or directly exposed by, this diff**. A pre-existing issue in a related file that the change did not touch → leave it for `/audit <category>`, do NOT add it here.
- The **Bug rule** still applies: never propose features the code lacks.
- Cap the blast radius to **direct** (1-hop) importers/importees — do not walk the whole dependency graph.

## Companion-artifact parity — added / modified / deleted code

This is the flip side of the Bug rule: never demand something the project lacks, but DO require code touched in **this diff** to keep parity with conventions the project **already maintains**. Applies to the diff only.

**Tests — only if the project already has a test suite** (test files exist, or a test framework is in the dependency file):

| Change in the diff | Requirement | If missing |
|---|---|---|
| Code **added** (new function / class / endpoint / module) | a matching test exists (in this diff or already) | 🟡 finding (category `testing`) |
| Code **modified** so behaviour or signature changed | its test is added/updated in this diff | 🟡 finding — stale test for changed behaviour |
| Code **deleted** | its test is removed or updated | 🔵 finding — orphaned test referencing the deleted symbol |
| Code added, **project has NO test suite** | — | ✅ NOT a finding — writing the first tests is *extend*, not *fix* |

**Generalize the same shape to every convention the project already uses:**

- Project has a custom `AppException` / error class → new error paths must use it (not raw `throw` / `new Error`).
- Project has structured logging → new external calls / state changes must log the same way.
- Project validates input (DTO / schema) on endpoints → new endpoints must validate too.
- Project uses migrations for schema changes → a new schema change with no migration → finding. When the diff touches a schema source, seed data or a data shape, read `~/.claude/skills/audit/references/migrations.md` (trigger table, schema/data/deploy-safety checks, and the never-run-a-migration rule). Skip it when no trigger matches.
- Project keeps `.env.example` → a new env var must be added there.

**Rule of thumb:** if the project already does X for code like this, code touched in this diff must also do X. If the project does not do X **at all**, do not require it (that would be *extend*, forbidden by the Bug rule).

## Project linters on the diff — deterministic, folded into the verdict

If `.audit/lint-cmd` exists, run the project's linters **scoped to only the changed files** (from step 3), not the whole tree — fast and deterministic, so new code must pass the project's own analyzers before the turn can end.

For each tool listed in `.audit/lint-cmd`, run it against just the changed source files by appending their paths (most linters accept trailing file arguments):

- ESLint → `npx eslint <changed .js/.jsx/.ts/.tsx>`
- PHPStan → `vendor/bin/phpstan analyse --no-progress --error-format=raw <changed .php>`; Psalm → `vendor/bin/psalm --no-progress <changed .php>`
- ruff → `ruff check <changed .py>`; flake8 → `flake8 <changed .py>`
- RuboCop → `rubocop <changed .rb>`
- golangci-lint → `golangci-lint run` on the package dir(s) of the changed files

Fold **each** reported issue into `scan-issues.json` in the matching category (no-unused-vars → dead-code, type/arg errors → logic/error-handling, security cops → security, complexity → readability). Severity: tool **error → HIGH**, **warning → MEDIUM** — so errors count toward the block verdict (warnings only when `FCODE_BLOCK_MEDIUM=1`). Dedup against the LLM findings and `.audit/findings/`. Parity: only tools already in `lint-cmd`; none → skip. (The full whole-project lint runs under `/audit all`; here it is diff-scoped for speed.)

## 5-Angle review — apply to EACH changed file

In addition to the category sweep above, run the **5-Angle Review** on every changed source file (full spec: `~/.claude/skills/audit/references/perspective.md`). For each file, judge all five angles and mark each `clean` / `issue` / `na`:

| Angle | Question |
|---|---|
| 👨‍💻 Dev | Does the code handle all edge cases? |
| 🔐 Security | Can input be abused? |
| ⚙️ Ops | Would production deploy fail? |
| ⚡ Scale | Would 10× traffic cause slowness/crash? |
| 🧑‍🔧 Maintainer | Will someone understand this in 6 months? |

Rules:
- Any angle marked `issue` MUST also become a finding in `scan-issues.json` (with the right category + severity). The angle is the *lens*; the category is where the finding is tracked — so a `Scale` issue is filed under `performance`, an `Ops` issue under `staging`/`monitoring`, etc.
- The **Bug rule** still applies: an angle only fires on code that EXISTS in the diff — never to propose a missing feature.
- Scope to changed files only (same git-diff slice as the category sweep) — do NOT 5-angle the whole repo.

**Manual run only** — write `.audit/perspective.json` (schema in `perspective.md`) covering
only the changed files, then render and show it:

```
python3 "$HOME/.claude/skills/audit/scripts/render.py" perspective
```

Read `.audit/report.md` and paste into the response, then continue to Deterministic verify.

**Gate run** (`FCODE_RESCAN_RUNNING` set) — skip the file, the render, and the paste. Still
judge all five angles; any angle you mark `issue` goes straight into `scan-issues.json`.

## Deterministic verify — before the verdict (manual runs only)

A "SAFE TO CLOSE" verdict is dishonest if the project's own tests are red. So on a **manual** `/audit-rescan`, run the project's check first:

```bash
if [ -z "${FCODE_RESCAN_RUNNING:-}" ] && [ -s .audit/verify-code ]; then
  bash .audit/verify-code; echo "verify-exit=$?"
fi
```

- Skip it when `FCODE_RESCAN_RUNNING` is set — that means the `Stop` gate spawned this run and **already ran verify-code itself**; running it again just doubles the wait.
- If `verify-exit` is non-zero → the verdict below MUST be **❌ NEEDS FIXES FIRST**, and note "project verify-code failed" with the failing output. This catches transitive breakage the diff-scoped scan cannot.
- No `verify-code` file → nothing to run; proceed normally.

## Report

**Gate run** (`FCODE_RESCAN_RUNNING` set): do step 1 — **always**, also when nothing was found (then write `{"issues":[],"complete":true}`) — and **stop there** — no
`open-issues.json`, no render, no report, no verdict line. Write the file, end the turn.

If new issues found:

1. Write `.audit/scan-issues.json` (same format as `~/.claude/skills/audit/references/scan-flow.md`, plus a top-level `"complete": true` once the whole sweep is done).
   Use that schema's key names exactly — `severity`, `category`, `file`, `description`,
   `why`, `fix`. The gate prints `description` in its block message; invent a different
   key and the main session gets a finding with no explanation and cannot fix it.
2. Write `.audit/open-issues.json` (CRITICAL + HIGH only)
3. `python3 "$HOME/.claude/skills/audit/scripts/render.py" open-issues`
4. Read `.audit/report.md` and paste into response code block

Then output a verdict line:

```
🔴 N  🟡 N  🔵 N
✅ SAFE TO CLOSE   — or —   ❌ NEEDS FIXES FIRST — resolve 🔴 / 🟡 / 🔵 before closing (the Stop gate blocks on 🔴 / 🟡 — and 🔵 only with FCODE_BLOCK_MEDIUM=1)
```

If nothing found:

```
✅ No new issues found — SAFE TO CLOSE
```

## Display rule

After every render run:

1. `python3 "$HOME/.claude/skills/audit/scripts/render.py" <cmd>`
2. `Read .audit/report.md`
3. Paste content into response wrapped in ``` code block ```

## ⛔ How the Stop gate uses this scan — get `scan-issues.json` right

You do **not** write any signature or marker file. The `Stop` hook (`stop_gate.sh`) owns the gate:

1. It runs this skill headless (`claude -p "/audit-rescan"`, guarded by `FCODE_RESCAN_RUNNING=1` so it can't recurse).
2. It then reads **`.audit/scan-issues.json`** — the findings you produced in the **Report** step.
3. If **any** unresolved issue remains at **CRITICAL 🔴 / HIGH 🟡**, it **blocks the turn from ending** and tells the main session to fix them. **MEDIUM 🔵** does not block by default (set `FCODE_BLOCK_MEDIUM=1` to make it block); it is still reported and is saved to `.audit/escaped-issues.json` for `/audit fix`.

So the ONE thing that matters for the gate is that **`.audit/scan-issues.json` accurately reflects ALL current findings** (every severity, not just the top two):

- Found issues → write them all to `.audit/scan-issues.json` with correct `severity` (as the Report step specifies). Still write `open-issues.json` too (CRITICAL+HIGH) for the human report.
- Clean diff → still **write the file**: `{"issues":[],"complete":true}`. The hook pre-clears it with `"complete":false`, and an empty verdict that was never stamped `"complete":true` is treated as **not verified** (the gate retries, then blocks) — so "I found nothing" must be an explicit write, not an untouched file.
- Whenever you write the file, set `"complete": true` as the last step, with or without issues: `{"issues":[…],"complete":true}`.

Do NOT write any `.rescan-*` marker yourself — the hook manages `.rescan-sig`, `.rescan-blocked`, `.rescan-blockcount`, and `.rescan-samediff`. Your job ends at an accurate `scan-issues.json` + `open-issues.json` + `report.md`.
