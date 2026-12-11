#!/bin/bash
# session_start.sh — FCode SessionStart hook.
#
# Puts the rules in front of the model BEFORE it writes code, so new code follows
# them on the first try instead of being caught later by the Stop gate:
#   1. RULES-CODE-QUALITY.md (project copy wins over the global one)
#   2. the project's own agent rules that Claude Code does NOT load by itself
#      (AGENTS.md, .cursorrules, copilot instructions, …). CLAUDE.md and
#      .claude/skills/ are skipped — Claude Code already loads those natively.
#   3. .audit/README.md + current findings, to continue from the last session.
#
# Active only in projects that opted in (own RULES-CODE-QUALITY.md or .audit/).
# Env: FCODE_PROJECT_RULE_BYTES (default 16000) — per-file cap; the rest is
#      left for the model to Read on demand so one huge file can't flood context.
set -u
PROJ="${CLAUDE_PROJECT_DIR:-$PWD}"
RULES=""
if [ -f "$PROJ/RULES-CODE-QUALITY.md" ]; then
  RULES="$PROJ/RULES-CODE-QUALITY.md"
elif [ -d "$PROJ/.audit" ] && [ -f "$HOME/.claude/RULES-CODE-QUALITY.md" ]; then
  RULES="$HOME/.claude/RULES-CODE-QUALITY.md"
fi
[ -z "$RULES" ] && exit 0

echo "===== RULES-CODE-QUALITY.md — MANDATORY: re-read and follow for every task this session ====="
cat "$RULES"

# ── Project agent rules ──────────────────────────────────────────────────────
# Same list as references/project-context.md minus what Claude Code loads itself.
CAP="${FCODE_PROJECT_RULE_BYTES:-16000}"
project_rule_files() {
  local f
  for f in AGENTS.md GEMINI.md .cursorrules .windsurfrules .github/copilot-instructions.md; do
    [ -f "$PROJ/$f" ] && printf '%s\n' "$f"
  done
  # .clinerules is a file or a folder of rule files
  [ -f "$PROJ/.clinerules" ] && printf '%s\n' ".clinerules"
  for f in "$PROJ"/.clinerules/*.md "$PROJ"/.cursor/rules/*.mdc "$PROJ"/.github/instructions/*.md; do
    [ -f "$f" ] && printf '%s\n' "${f#"$PROJ"/}"
  done
}
FILES=$(project_rule_files)
if [ -n "$FILES" ]; then
  printf '\n===== PROJECT AGENT RULES — follow these when writing code; they override RULES-CODE-QUALITY.md =====\n'
  printf 'Exceptions no project file can override: audit mechanics and the RULE 3 security floor.\n'
  printf 'Same-level conflicts (e.g. .cursorrules vs AGENTS.md): ask the user, do not guess.\n'
  printf 'Priority and details: ~/.claude/skills/audit/references/project-context.md\n'
  printf '%s\n' "$FILES" | while IFS= read -r f; do
    size=$(wc -c < "$PROJ/$f" | tr -d ' ')
    printf -- '\n--- %s ---\n' "$f"
    head -c "$CAP" "$PROJ/$f"
    [ "$size" -gt "$CAP" ] && printf '\n[… truncated at %s of %s bytes — Read %s for the rest]\n' "$CAP" "$size" "$f"
  done
fi

if [ -d "$PROJ/.audit" ]; then
  [ -f "$PROJ/.audit/README.md" ] && { printf '\n===== .audit/README.md =====\n'; cat "$PROJ/.audit/README.md"; }
  if ls "$PROJ"/.audit/findings/*.md >/dev/null 2>&1; then
    printf '\n===== .audit/findings/ — current audit state, continue from here =====\n'
    for f in "$PROJ"/.audit/findings/*.md; do printf -- '--- %s ---\n' "${f##*/}"; cat "$f"; done
  fi
fi
exit 0
