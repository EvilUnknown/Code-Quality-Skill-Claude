---
name: audit-score
description: Trigger ONLY on /audit-score or "quality score / project rating / code grade / health number". Produces single score 0-10 across 12 weighted categories with grade S/A/B/C/D/F + append-only history. N/A categories auto-skipped, weights redistributed. For per-category scans use audit skill, for fixing use audit-fix-all.
compatibility: Requires python3 (≥3.6) and bundled render.py at $HOME/.claude/skills/audit/scripts/render.py
allowed-tools: Bash Read Write Edit
---

# Audit Score — project quality rating

Read the entire codebase and produce an overall score out of 10 across 12 weighted categories.

## Before running

0. **First-run bootstrap** — if `.audit/` doesn't exist yet, run:
   `python3 "$HOME/.claude/skills/audit/scripts/render.py" bootstrap`
1. Read `RULES-CODE-QUALITY.md` (project root or `~/.claude/RULES-CODE-QUALITY.md`)
1b. Load the project's own agent rules and skills per `~/.claude/skills/audit/references/project-context.md` — **project rules win**; do not dock points for what the project explicitly allows
2. Read all `.audit/findings/<category>.md` (per-project state) — open issues per category
3. Read `.audit/*.json` — runtime state from prior scans
4. Read category weights from `references/weights.md`
5. Read all JSON state schemas from `references/schemas.md` before writing any state file
6. **Deterministic verify** — if `.audit/verify-code` exists, run it once:
   `[ -s .audit/verify-code ] && { bash .audit/verify-code; echo "verify-exit=$?"; }`
   A **non-zero exit means the project's own build/tests are RED** — the strongest possible quality signal. Cap the category that **matches what verify-code runs**, not always `testing`: a test runner failing (pytest / phpunit / npm test / rspec) → cap **testing**; a type-check / compile failing (tsc / go build / mypy / cargo) → cap **logic** (and **error-handling** if the errors point there) — a red build is not a test problem. List it under CRITICAL & HIGH as "project verify-code fails: `<first error line>`". This is a bug in an EXISTING artifact (a red build/suite), so the Bug rule is satisfied — do NOT phrase it as "add/write tests". Exit 0 or no `verify-code` → no adjustment.

## ⛔ Bug rule — NEVER suggest new features

Same rule as the `audit` skill (see `~/.claude/skills/audit/SKILL.md` → "Bug rule — NEVER suggest new features"). Score reflects existing quality; it never tells the user to install/build something the project lacks.

A category may legitimately score LOW because a feature is absent (e.g. no monitoring SDK → Monitoring score is low or N/A). That is **descriptive** and is correct. What is NOT allowed:
- Translating that low score into an actionable suggestion to add the feature.
- Listing "install Sentry" / "create `/health`" / "set up CI" / "write missing tests" as a TOP ACTION.
- Framing absence as a fixable issue in the open-issues section.

If a category has no existing code to point at:
- In SCORE TABLE → mark `"status": "na"` per `weights.md` auto-detect rules. Do not score it.
- In CRITICAL & HIGH → list nothing for it.
- In TOP ACTIONS → propose nothing for it.
- In WORKING WELL → say nothing about it.

The score skill is a **report card** on what exists, not a **wish list** of what could exist.

## Output sections (in order)

### 1. SCORE TABLE
Write `.audit/score.json` (schema → `references/schemas.md`) → render `score` → paste. All 12 weighted categories (the 11 audit categories + `architecture`) must have an entry — a skipped one as `{"name": "<cat>", "status": "na"}`.

⛔ **Coverage guard**: if the rendered score prints `⛔ INCOMPLETE SCORE — … categories missing`, the grade was computed on an incomplete set. Go score the listed categories (or mark them `"na"`), re-render, and only then present the score. Never present a score that still shows INCOMPLETE.

### 2. 🚨 CRITICAL & HIGH
Write `.audit/open-issues.json` if any 🔴/🟡 → render `open-issues` → paste. Skip section if none.

### 3. 💪 WORKING WELL
3–5 bullet points: `✅ <strength>`. (No JSON, no render — direct text in response.)

### 4. 🎯 TOP ACTIONS
Numbered list: `🔺 <action> — <category> — +N pts estimated`. (Direct text.)

**Hard constraint** — every action MUST be a fix to existing code. Forbidden phrasings:

| ❌ Forbidden (proposes a new feature) | ✅ Allowed (fixes existing code) |
|---|---|
| `🔺 Install Sentry — monitoring — +1.5 pts` | `🔺 Filter PII in existing Sentry beforeSend — monitoring — +0.5 pts` |
| `🔺 Add /health endpoint — monitoring — +0.8 pts` | `🔺 Make existing /health check DB connection — monitoring — +0.4 pts` |
| `🔺 Set up CI/CD pipeline — staging — +1.2 pts` | `🔺 Re-enable test stage in existing CI on main — staging — +0.6 pts` |
| `🔺 Write tests for getUser() — testing — +0.3 pts` | `🔺 Remove .only in existing user.test.ts — testing — +0.2 pts` |
| `🔺 Create AppException class — error-handling — +0.5 pts` | `🔺 Replace 12 raw throw new Error() with existing AppException — error-handling — +0.7 pts` |
| `🔺 Add rate limiting — security — +0.5 pts` | `🔺 Apply existing ThrottlerGuard to /auth/login — security — +0.4 pts` |
| `🔺 Add backups — monitoring — +0.4 pts` | `🔺 Test restore on existing backup script — monitoring — +0.2 pts` |

Acceptance rule for each action: it must reference a concrete EXISTING file/class/config that needs to be CHANGED. If the action would require creating a new file/class/SDK that does not exist yet, drop it entirely — do NOT include it as a TOP ACTION.

If after applying this rule there is nothing to list (all categories either clean or N/A), output one line: `✅ No top actions — fix queue empty`.

Same rule applies to **WORKING WELL**: phrase strengths as observed properties of existing code (e.g. `✅ All API routes use the existing standard envelope`), not as "we have feature X" boilerplate.

### 5. ⚠️ NEEDS YOUR DECISION
Write `.audit/needs-decision.json` if any `[?]` → render `needs-decision` → paste. Skip if none.

### 6. 📈 SCORE HISTORY
Read existing `.audit/score-history.json`, append new entry, rewrite full file (schema → `references/schemas.md`) → render `score-history` → paste.

⚠️ Do NOT overwrite entirely — read then append.

## Display rule

After every render run:

1. `python3 "$HOME/.claude/skills/audit/scripts/render.py" <cmd>`
2. `Read .audit/report.md`
3. Paste content into response wrapped in ``` code block ```

## References

- `references/weights.md` — category weights, N/A handling, grade thresholds
- `references/schemas.md` — JSON schemas for every state file this skill writes
