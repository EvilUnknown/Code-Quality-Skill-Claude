#!/bin/bash
# session_start.sh — FCode SessionStart hook.
#
# Puts the rules in front of the model BEFORE it writes code, so new code follows
# them on the first try instead of being caught later by the Stop gate.
#
# Claude Code keeps hook output in context only while it is under ~10 KB; above
# that the whole output is saved to a file and the model sees a 2 KB preview.
# RULES-CODE-QUALITY.md alone is ~40 KB, so it is NOT dumped here. The output
# stays under FCODE_SESSION_BYTES (default 9000) and carries:
#   1. a directive to Read RULES-CODE-QUALITY.md in full before writing code,
#      plus its "TOP 11 MOST COMMON MISTAKES" table as the always-on minimum
#   2. the project's own agent rules that Claude Code does NOT load by itself
#      (.cursorrules, copilot instructions, …). CLAUDE.md, AGENTS.md and
#      .claude/skills/ are skipped — Claude Code already loads those natively.
#   3. a summary of open audit findings, to continue from the last session.
#
# Active only in projects that opted in (own RULES-CODE-QUALITY.md or .audit/).
# Env: FCODE_SESSION_BYTES (default 9000) — hard cap on the whole output.
#      FCODE_PROJECT_RULE_BYTES (default 4000) — budget for project rule files;
#        a file that does not fit is named with a Read pointer instead.
set -u
PROJ="${CLAUDE_PROJECT_DIR:-$PWD}"
RULES=""
if [ -f "$PROJ/RULES-CODE-QUALITY.md" ]; then
  RULES="$PROJ/RULES-CODE-QUALITY.md"
elif [ -d "$PROJ/.audit" ] && [ -f "$HOME/.claude/RULES-CODE-QUALITY.md" ]; then
  RULES="$HOME/.claude/RULES-CODE-QUALITY.md"
fi
[ -z "$RULES" ] && exit 0

TOTAL_CAP="${FCODE_SESSION_BYTES:-9000}"
RULE_BUDGET="${FCODE_PROJECT_RULE_BYTES:-4000}"

project_rule_files() {
  local f
  for f in GEMINI.md .cursorrules .windsurfrules .github/copilot-instructions.md; do
    [ -f "$PROJ/$f" ] && printf '%s\n' "$f"
  done
  # .clinerules is a file or a folder of rule files
  [ -f "$PROJ/.clinerules" ] && printf '%s\n' ".clinerules"
  for f in "$PROJ"/.clinerules/*.md "$PROJ"/.cursor/rules/*.mdc "$PROJ"/.github/instructions/*.md; do
    [ -f "$f" ] && printf '%s\n' "${f#"$PROJ"/}"
  done
}

emit() {
  echo "===== RULES-CODE-QUALITY.md — MANDATORY for every task this session ====="
  echo "Full rules: $RULES"
  echo "Before writing or modifying any code this session (and again after /clear or compaction),"
  echo "Read that file in full with the Read tool — it is too large to inject here. Minimum that"
  echo "always applies:"
  echo
  # The section between its heading and the next "## " heading.
  awk '/^## .*TOP [0-9]+ MOST COMMON MISTAKES/{on=1; print; next} on && /^## /{exit} on && !/^---$/{print}' "$RULES"

  # ── Project agent rules ────────────────────────────────────────────────────
  local files f size left
  files=$(project_rule_files)
  if [ -n "$files" ]; then
    printf '\n===== PROJECT AGENT RULES — they override RULES-CODE-QUALITY.md =====\n'
    printf 'Except: audit mechanics and the RULE 3 security floor. Same-level conflicts → ask the user.\n'
    printf 'Details: ~/.claude/skills/audit/references/project-context.md\n'
    left=$RULE_BUDGET
    while IFS= read -r f; do
      size=$(wc -c < "$PROJ/$f" | tr -d ' ')
      if [ "$size" -le "$left" ]; then
        printf -- '\n--- %s ---\n' "$f"
        cat "$PROJ/$f"
        left=$(( left - size ))
      else
        printf -- '\n--- %s (%s bytes — too large to inject: Read it before writing code) ---\n' "$f" "$size"
      fi
    done <<< "$files"
  fi

  # ── Audit state summary ────────────────────────────────────────────────────
  if ls "$PROJ"/.audit/findings/*.md >/dev/null 2>&1; then
    printf '\n===== .audit/ state — details in .audit/findings/<category>.md =====\n'
    local open dec c ordered=()
    # Fix priority order (references/fix-flow.md), so the first items shown are
    # the ones /audit fix picks next.
    for c in security logic performance error-handling testing staging monitoring \
             duplicate dead-code consistency readability; do
      [ -f "$PROJ/.audit/findings/$c.md" ] && ordered+=("$PROJ/.audit/findings/$c.md")
    done
    [ "${#ordered[@]}" -gt 0 ] || return 0
    for f in "${ordered[@]}"; do
      open=$(grep -c '^- \[!\]' "$f")
      dec=$(grep -c '\[?\]' "$f")
      [ "$open" -gt 0 ] || [ "$dec" -gt 0 ] && printf '%-18s open [!] %-3s  needs decision [?] %s\n' "${f##*/}" "$open" "$dec"
    done
    if grep -qh '^- \[!\]' "${ordered[@]}"; then
      printf 'First open items:\n'
      grep -h '^- \[!\]' "${ordered[@]}" | head -n 5
    fi
    printf 'Never re-audit items marked [x] or [~].\n'
  fi
}

OUT=$(emit)
if [ "$(printf '%s' "$OUT" | wc -c | tr -d ' ')" -gt "$TOTAL_CAP" ]; then
  # Byte-safe cut on a line boundary, so a multi-byte char is never split.
  printf '%s' "$OUT" | head -c "$TOTAL_CAP" | sed '$d'
  printf '\n[… cut to stay under the hook size limit — Read the files named above]\n'
else
  printf '%s\n' "$OUT"
fi
exit 0
