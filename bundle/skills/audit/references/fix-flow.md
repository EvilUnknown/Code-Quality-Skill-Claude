# `/audit fix` — fix one issue

Find the highest-priority `[!]` item across all `.audit/findings/<category>.md` files (per-project state) and fix exactly that one.

## First: reclaim escaped findings

If `.audit/escaped-issues.json` exists, the Stop gate released a turn with those findings unresolved (its escape hatch fired so the session would not be trapped). They are real and unfixed, and nothing else will fold them in. Append each to the matching `findings/<category>.md` as `[!]` — deduping against what is already tracked — then **delete `escaped-issues.json`**. Only after that, pick the highest-priority item below.

## Priority order

```
1–3:   🔴/🟡/🔵 Security
4–6:   🔴/🟡/🔵 Logic
7–9:   🔴/🟡/🔵 Performance
10–12: 🔴/🟡/🔵 Error Handling
13–15: 🔴/🟡/🔵 Testing
16–18: 🔴/🟡/🔵 Staging
19–21: 🔴/🟡/🔵 Monitoring
22–24: 🔴/🟡/🔵 Duplicate
25–27: 🔴/🟡/🔵 Dead Code
28–30: 🔴/🟡/🔵 Consistency
31–33: 🔴/🟡/🔵 Readability
```

## Pre-fix snapshot

Before touching code, note for the affected file(s):

- Imports in use
- Function signatures (must not change)
- API response format (must not change)
- Async chains and `await` positions
- Existing error handling

## Fix rule — minimum viable change

- Fix ONLY the reported issue
- Do NOT refactor, rename, or improve surrounding code
- If you spot another problem → add to the relevant `.audit/findings/<category>.md` and address in the next run
- Max 50 lines changed across max 2 files
- **No AI attribution** in anything you write for the fix — no `Co-Authored-By`, "Generated with …", or model/AI name in commits, PRs, comments or reports (see RULES-CODE-QUALITY.md → NO AI ATTRIBUTION)
- **Migration exception** — when the fix changes schema or data shape, the new migration/seed *file* does not count toward the 2-file / 50-line cap (it must ship with the code change). Read `references/migrations.md` first. Create the file only; **never run it** against a real DB. Here (a human is present) any migration the fix needs may be written; unattended `/audit-fix-all` is limited to plain additive ones. If the fix cannot be done safely without live schema state, mark it `[?]` and stop.

## Hooks (automatic)

- **Per-edit gate** — the `PostToolUse` hook greps each Write/Edit for high-confidence mechanical violations (hardcoded secrets, debug/dump statements, weak md5/sha1) and blocks on a hit.
- **End-of-turn gate** — the `Stop` hook runs `.audit/verify-code` (if declared) + `/audit-rescan` over the diff and blocks the turn while any CRITICAL/HIGH finding is unresolved (MEDIUM too with `FCODE_BLOCK_MEDIUM=1`).

If a hook blocks → fix immediately, then continue.

## Update findings tracker (silently)

Mark item fixed in `.audit/findings/<category>.md` (per-project state, NOT the global rule reference):

```
- [x] `file:line` — description — FIXED YYYY-MM-DD
```

## Report

Write `.audit/fix-summary.json`:

```json
{
  "what": "🟡 Logic — missing is_array() before $team[group]",
  "location": "national-standings-tables.php:59",
  "how": "Added is_array() guard before foreach loop",
  "regression": "pass|fail|na",
  "quality": "pass|fail|na",
  "remaining": "🔴 0   🟡 4   🔵 8   ⚠️ 2",
  "next": "🟡 Performance — count_chunks() glob per chunk"
}
```

⚠️ `what`, `location`, `how` are 3 separate fields — do NOT merge.

For an item marked `[~]` intentional (not actually fixed), still write all 7 fields with `regression: "na"`, `quality: "na"`, and `how` explaining why it's intentional.

Render: `python3 .claude/skills/audit/scripts/render.py fix-summary` → paste `report.md`.

⛔ Do NOT end the command until `report.md` is displayed.
