---
name: audit-fix-all
description: Trigger ONLY on /audit-fix-all or "auto-fix all issues / AFK fix / fix everything". Unattended loop fixing every open `[!]` issue in priority order, max 100 iterations, ≤2 files / 50 lines per iter. Requires /audit all has populated findings first — do not trigger on empty .audit/findings/. For scanning use audit skill, for single fix use /audit fix.
compatibility: Requires python3 (≥3.6) and bundled render.py at $HOME/.claude/skills/audit/scripts/render.py
allowed-tools: Bash Read Write Edit
---

# Audit Fix All — autonomous loop

Auto-fix every `[!]` item across all 11 categories, in priority order, until none remain.

## Before running

0. **First-run bootstrap** — if `.audit/` doesn't exist yet, run:
   `python3 "$HOME/.claude/skills/audit/scripts/render.py" bootstrap`
   (Note: with empty findings, this skill has nothing to fix — run `/audit all` first.)
1. Read `RULES-CODE-QUALITY.md` (project root or `~/.claude/RULES-CODE-QUALITY.md`) — quality rules
1b. Load the project's own agent rules and skills per `~/.claude/skills/audit/references/project-context.md` — **project rules win**; every fix must follow them
2. Read all `~/.claude/skills/audit/references/<category>.md` (rule definitions) and `.audit/findings/<category>.md` (open issues from prior scans)
3. Read `.audit/*.json` — runtime state from prior `/audit all` run
4. **Run baseline** — run `.audit/verify-code` once before the first fix and write `.audit/verify-baseline.json` (see `fix-flow.md` → Before/after check). Failures already there are pre-existing, not caused by this run.

## Configuration

| Setting | Value |
|---|---|
| `MAX_ITERATIONS` | 100 |
| `MAX_LINES_PER_FIX` | 50 |
| `MAX_FILES_PER_FIX` | 2 |

If `MAX_ITERATIONS` is reached before completion → stop and report remaining issues.

## Priority order

Categories scanned in this fixed order, all 3 severities (🔴 → 🟡 → 🔵) within each:

```
Security → Logic → Performance → Error Handling → Testing
        → Staging → Monitoring → Duplicate → Dead Code → Consistency
        → Readability
```

Skip categories marked ⚫ N/A.

## Loop

### STEP 1 — Check completion

If every 🔴/🟡/🔵 across the 11 `.audit/findings/<category>.md` files is `[x]` or `[~]` and no `⚠️ [?]` remains, **first confirm the project's own checks actually pass** before declaring done:

```bash
[ -s .audit/verify-code ] && { bash .audit/verify-code; echo "verify-exit=$?"; }
```
If `verify-code` exits non-zero, compare its failures with `.audit/verify-baseline.json`. A failure **not** in the baseline means a fix broke something: do NOT declare complete — add it to `.audit/findings/testing.md` as `[!]` and keep looping. Failures that were already in the baseline are pre-existing: list them in the final report, but do not loop on them. Only when findings are all resolved AND `verify-code` has no failure beyond the baseline (or is absent):

```
✅ QUALITY_COMPLETE — all issues resolved
```

Then write `.audit/complete-summary.json`:

```json
{
  "date": "YYYY-MM-DD",
  "fixed": 16,
  "intentional": 8,
  "files_modified": 10,
  "lint_pass": true,
  "remaining_critical": 0,
  "remaining_high": 0,
  "remaining_medium": 0,
  "needs_decision": 5
}
```

Run `python3 .claude/skills/audit/scripts/render.py complete-summary` → paste `report.md`. Stop.

If blocked by unfixable items:

```
✖ BLOCKED — N items marked ⚠️ [?] need human decision
```

### STEP 2 — Pick next item

- Count total `[!]` items → `TOTAL`
- Track fixes done → `N`
- Output one plain-text line at top of response: `── Iteration N/TOTAL ──`
- Pick the highest-priority `[!]` per the priority order above

### STEP 3 — Verify before fixing

1. **Feature suggestion check** — would "fixing" this finding create a feature/file/class/SDK that doesn't currently exist in the project? (e.g. install Sentry, create `/health` endpoint, add `AppException` class, set up CI pipeline, write missing tests for uncovered code).
   - YES → this finding should never have been written; mark `[~]` with note `"feature suggestion — out of audit scope (see ~/.claude/skills/audit/SKILL.md → Bug rule)"` and go to STEP 1. Do NOT implement the feature.
   - NO → continue.
2. Bug or intentional?
   - Clearly intentional → mark `[~]` with note → go to STEP 1
   - Uncertain → mark `⚠️ [?]` and emit:

```
⚠️  NEEDS YOUR DECISION
  Item     : <category> — <description>
  Location : file:line
  Unsure   : <why>
  Action   : open .audit/findings/<category>.md and either:
             → Mark [~] if intentional (add a reason)
             → Mark [!] to confirm it's a bug (will fix next run)
```

Then skip to next item.

3. Snapshot — note for the affected file(s):
   - Imports in use, function signatures, API response format, async chains, existing error handling
4. **Reproduce** — show the bug before editing, per `fix-flow.md` → Before/after check (failing test if the project has a test suite, throwaway `.audit/repro/` otherwise, `na` with a reason for static findings).
   - Runtime bug (Security/Logic/Performance/Error Handling) that does **not** reproduce → mark `⚠️ [?]` with `"could not reproduce: <what was tried>"`, emit the decision block above, skip. Unattended runs never fix a bug they could not show.

### Fix rule — minimum viable change

- Fix **exactly one issue per iteration**
- Touch **only the file(s) directly involved** (max 2)
- Do NOT refactor, rename, or improve surrounding code
- Do NOT add validation, error handling, or features beyond the specific fix
- If you notice another problem → add it to the relevant `.audit/findings/<category>.md`, do NOT fix it now
- Max `MAX_LINES_PER_FIX` lines changed per file
- **No AI attribution** — never add `Co-Authored-By`, "Generated with …" or any Claude/AI-model credit to commits, PRs, comments or reports (RULES-CODE-QUALITY.md → NO AI ATTRIBUTION)
- **Migrations (unattended = stricter):** never run a migration or touch a database. If an item needs a migration file, create it only when the change is a plain additive one (new nullable column/table/index); anything else — rename, drop, type change, `NOT NULL`/`UNIQUE` on existing rows, backfill — is marked `⚠️ [?]` with the "Uncertain" emit below and skipped. See `references/migrations.md`. The migration file does not count toward the file/line cap.

### STEP 4 — Regression check

The `PostToolUse` hook runs a fast deterministic gate on every Write/Edit — it blocks on high-confidence mechanical violations (hardcoded secrets, debug/dump statements, weak md5/sha1). If it blocks → fix immediately, re-run.

Then the after-check (`fix-flow.md` → Before/after check, step 3):
- Re-run the repro → must PASS. Still failing → the fix is wrong; revise it, do not mark `[x]`.
- Re-run `verify-code` → no failure beyond `.audit/verify-baseline.json`. A new failure → fix it before moving on.

### STEP 5 — Quality gate

The full RULES-CODE-QUALITY.md + 5-angle (Dev/Security/Ops/Scale/Maintainer) review is enforced at end of turn by the `Stop` hook, which auto-runs `/audit-rescan` over the diff. If it surfaces a violation → fix immediately, re-run.

### STEP 6 — Update findings tracker (silently)

Mark item fixed in `.audit/findings/<category>.md` (per-project state):

```
- [x] `file:line` — description — FIXED YYYY-MM-DD
```

### STEP 7 — Checkpoint and loop

Write `.audit/gate.json` via Bash heredoc, render with `gate` command, paste `report.md`.

For the exact gate.json schema + render flow + gate semantics, see:

```
~/.claude/skills/audit/references/checkpoint.md
```

⛔ If any visible item is still `false` → complete it before looping.

Then loop to STEP 1.

## Display rule

After every render run:

1. `python3 .claude/skills/audit/scripts/render.py <cmd>`
2. `Read .audit/report.md`
3. Paste content into response wrapped in ``` code block ```

## Reference

For per-issue fix mechanics (snapshot, fix scope, fix-summary.json schema), see the bundled reference:

```
~/.claude/skills/audit/references/fix-flow.md
```
