---
name: audit
description: Trigger ONLY on /audit (with any sub-arg: security, logic, performance, error-handling, testing, staging, monitoring, duplicate, dead-code, consistency, readability, all, fix, status, help) or "audit/scan/review the codebase". Dispatcher for category scans — REPORT-ONLY (never modifies source). For overall SCORE use audit-score, for AUTONOMOUS fix use audit-fix-all, for diff-only scan use audit-rescan.
compatibility: Requires python3 (≥3.6) and bundled render.py at $HOME/.claude/skills/audit/scripts/render.py
allowed-tools: Bash Read Write Edit
---

# Audit — code quality scan

This skill scans a project for code quality issues and writes findings to `.audit/`.
Fixing happens in a separate skill (`audit-fix-all`) or via `/audit fix`.

## Before running anything

0. **First-run bootstrap** — if the project root has no `.audit/` yet, create it:
   ```
   python3 "$HOME/.claude/skills/audit/scripts/render.py" bootstrap
   ```
   This is idempotent — safe to call even when `.audit/` already exists.
1. Read `RULES-CODE-QUALITY.md` (project root) — the project's quality rules
1b. Load the project's own agent rules and skills (`CLAUDE.md`, `AGENTS.md`, `.claude/skills/`, `.cursorrules`, …) per `references/project-context.md` — **project rules win** over this skill's
2. Read all existing JSON state files in `.audit/` — continue from prior sessions
3. NEVER scan files inside `.audit/` or `.claude/` — these are tooling, not source

## Quick reference

1. Find issues → write JSON state to `.audit/<name>.json` via Bash heredoc
2. Render with `python3 .claude/skills/audit/scripts/render.py <cmd>`
3. Read `.audit/report.md` and paste content into response inside ``` code block ```
4. During scans: REPORT ONLY — never modify source code

## ⚠️ Audit rule — REPORT ONLY

When running any scan command (`security`, `logic`, `all`, `rescan`, `status` ...):

- Find issues → report → STOP
- Do NOT fix, refactor, or rename anything
- The only files writeable: per-project `.audit/` (JSON state, `report.md`, `findings/<category>.md`). The global `~/.claude/skills/audit/references/<category>.md` are READ-ONLY rule library

Fixing happens only when the user explicitly runs `/audit fix` or `/audit-fix-all`.

## ⛔ Bug rule — NEVER suggest new features

The audit reports BUGS in code that EXISTS. It never proposes features the project lacks.

A check fires only when there is real code/config/file to point at. If the project simply doesn't have the feature, drop the check silently — do NOT add a finding, do NOT mark it `[!]`, do NOT recommend installing or building it.

| ❌ Do NOT report (feature absent) | ✅ DO report (bug in existing code) |
|---|---|
| No Sentry → suggest installing Sentry | Sentry IS configured but PII is not filtered |
| No `/health` endpoint → suggest creating one | `/health` EXISTS but doesn't check DB connection |
| No tests → suggest writing tests | Test file EXISTS but uses `.only` / `.skip` |
| No CI pipeline → suggest adding one | CI EXISTS but skips test stage on `main` |
| No `AppException` class → suggest adding one | `AppException` EXISTS yet raw `throw new Error()` is mixed in |
| No backups configured → suggest setting up backups | Backup script EXISTS but restore was never tested |
| No APM tool → suggest installing one | APM EXISTS but slow queries above 1s aren't traced |
| No status page → suggest creating one | Status page URL is hardcoded in 5 different files |
| No rate limiter → suggest adding one | Rate limiter EXISTS but auth endpoints aren't covered |
| No structured logger → suggest installing one | Logger EXISTS but `console.log` is mixed in |

Quick test before writing any finding:
**"Does the codebase already contain the thing this check targets?"**
- YES → check it; report bugs found in it.
- NO → drop the check silently. The check simply does not apply.

Reasons:
- The audit is a bug detector, not a roadmap generator.
- Adding a feature is a product/engineering decision the user owns — not something `/audit` should pre-decide.
- Feature-presence findings inflate the report and make real bugs hard to spot.

Where absence still matters (e.g. ops maturity), the `audit-score` skill reflects it in the score weighting — that is the correct surface, not `.audit/findings/`.

## JSON output rule

When writing any state file under `.audit/` (`.json` or `.md`):

- Use **Bash heredoc**, not the Write/Edit tool (UI shows `{…}` instead of full diff)
- In JSON string values, escape: `\"` for `"`, `\\` for `\`, `'` for `'`
- If you hit `JSONDecodeError` → check those characters first

## Display rule

After every render run:

1. `python3 .claude/skills/audit/scripts/render.py <cmd>`
2. `Read .audit/report.md`
3. Paste content into response wrapped in ``` code block ```

⛔ MUST wrap in code block — do not paste raw.

## Dispatch by `$ARGUMENTS`

| Argument | Action |
|---|---|
| empty / `help` | Output the help screen from `references/help.md` |
| `status` | Follow `references/status-flow.md` |
| `all` | Follow `references/all-flow.md` |
| `fix` | Follow `references/fix-flow.md` |
| `rescan` | Defer to the `audit-rescan` skill (separate) |
| any of `security`, `logic`, `duplicate`, `dead-code`, `consistency`, `testing`, `staging`, `monitoring`, `performance`, `error-handling`, `readability` | Follow `references/scan-flow.md`, then read `references/<argument>.md` for category-specific checks |

For every category scan, also apply the 5-Angle review per file — see `references/perspective.md`.

## File map

```
.claude/skills/audit/
├── SKILL.md                    ← you are here
├── scripts/
│   └── render.py               ← shared by all 4 audit skills
└── references/
    ├── help.md
    ├── scan-flow.md            ← shared procedure for any category
    ├── all-flow.md             ← /audit all
    ├── fix-flow.md             ← /audit fix
    ├── status-flow.md          ← /audit status
    ├── perspective.md          ← 5-Angle review
    ├── checkpoint.md           ← /audit-fix-all iteration gate (gate.json schema + flow)
    ├── migrations.md           ← schema/data/deploy-safety checks, loaded only when a diff touches schema
    └── <category>.md           ← 11 category-specific rule files
```

State (runtime) lives in `.audit/`:
- JSON files: `status.json`, `scan-issues.json`, `open-issues.json`, `needs-decision.json`, `all-summary.json`, `fix-summary.json`, `score.json`, `score-history.json`, `complete-summary.json`, `gate.json`, `perspective.json`, `tmp.json`
- Rendered report: `report.md`
- Score history (markdown): `audit-score-history.md`
