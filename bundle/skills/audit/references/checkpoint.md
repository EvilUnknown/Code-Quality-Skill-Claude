# Checkpoint gate — `audit-fix-all` STEP 7

After each fix iteration, verify all post-fix steps completed before looping.

## Write `.audit/gate.json` via Bash heredoc

```json
{"title":"CHECKPOINT — Iteration N/TOTAL","items":[
  {"label":"Bug reproduced before fix, or repro na with reason (STEP 3)","done":false},
  {"label":"Repro passes after fix; verify-code no new failure vs baseline (STEP 4)","done":false},
  {"label":"Per-edit gate (STEP 4 — PostToolUse grep) clean","done":false,"display":false},
  {"label":"End-of-turn gate (STEP 5 — Stop hook rescan) clean","done":false,"display":false},
  {"label":"RULES-CODE-QUALITY.md violations reported to user? (STEP 5)","done":false},
  {"label":"Update .audit/findings/<category>.md with [x] (STEP 6)","done":false,"display":false},
  {"label":"Wrote fix-summary.json (Bash heredoc)","done":false,"display":false},
  {"label":"Ran render.py fix-summary","done":false,"display":false},
  {"label":"Pasted fix-summary into code block","done":false,"display":false}
]}
```

## Field meanings

- `title` — human-readable header for the rendered gate table
- `items[].label` — what was supposed to happen at this step
- `items[].done` — flip to `true` when the step actually completed
- `items[].display` — set `false` for items that should not appear in the rendered table (e.g. silent steps); default `true` (visible)

⚠️ Flip `done` to `true` honestly — never mark a step done that wasn't actually executed.

## Render

```bash
python3 "$HOME/.claude/skills/audit/scripts/render.py" gate
```

Then read `.audit/report.md` and paste content into response wrapped in ``` code block ```.

## ⛔ Gate

Do NOT loop back to STEP 1 if any visible item is still `false`. Complete each pending item, re-render, then continue.
