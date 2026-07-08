# 5-Angle Review

Apply to each file scanned in any category.

## Angles

| Angle | Question |
|---|---|
| 👨‍💻 Dev | Does the code handle all edge cases? |
| 🔐 Security | Can input be abused? |
| ⚙️ Ops | Would production deploy fail? |
| ⚡ Scale | Would 10× traffic cause slowness/crash? |
| 🧑‍🔧 Maintainer | Will someone understand this in 6 months? |

## Output per file

Write to `.audit/perspective.json` via Bash heredoc:

```json
{
  "file": "path/to/file.ext",
  "items": [
    {"angle": "Dev",        "status": "issue"},
    {"angle": "Security",   "status": "clean"},
    {"angle": "Ops",        "status": "clean"},
    {"angle": "Scale",      "status": "issue"},
    {"angle": "Maintainer", "status": "na"}
  ]
}
```

## Status values

- `clean` — no issues from this angle
- `issue` — problem found → also add a finding to `scan-issues.json` later
- `na` — angle does not apply to this file

Status MUST be one of these three. Empty is invalid.

## Render

```
python3 .claude/skills/audit/scripts/render.py perspective
```

Then read `.audit/report.md` and paste content into response code block.

## ⛔ Gate per file

Do NOT move to the next file until:

- [ ] Wrote `perspective.json` via Bash heredoc
- [ ] Ran `render.py perspective`
- [ ] Pasted `report.md` into response code block
- [ ] Did NOT modify the source file
