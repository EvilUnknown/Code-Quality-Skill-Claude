# uninstall.sh — removal flow. Sourced by fcode-agent.sh; defines do_uninstall.
# Uses: SCRIPT_DIR, SOURCE_HOME, TARGET_HOME, DRY_RUN, HOOK_MARKER, VERSION,
#       manage_hooks(), and the ui.sh helpers.

do_uninstall() {
  local removed_n=0 skill out n

  step "skills" "$TARGET_HOME/skills/"
  for skill in audit audit-fix-all audit-rescan audit-score; do
    if [ -d "$TARGET_HOME/skills/$skill" ]; then
      if [ "$DRY_RUN" = "1" ]; then
        ok "[dry-run] would remove $skill"
      else
        rm -rf "$TARGET_HOME/skills/$skill"
        ok "removed $skill"
      fi
      removed_n=$((removed_n + 1))
    fi
  done
  [ "$removed_n" = "0" ] && hint "no audit skills installed"
  echo

  step "settings" "$TARGET_HOME/settings.json"
  if [ -f "$TARGET_HOME/settings.json" ]; then
    if [ "$DRY_RUN" = "1" ]; then
      n=$(python3 "$SCRIPT_DIR/scripts/merge_hooks.py" \
        "$SOURCE_HOME/settings.json" "$TARGET_HOME/settings.json" count "$HOOK_MARKER")
      ok "[dry-run] would remove $n FCode hook block(s)"
    else
      out=$(manage_hooks remove 2>&1)
      ok "$(echo "$out" | sed 's/^[[:space:]]*//')"
    fi
  else
    hint "no settings.json"
  fi
  echo

  rule
  if [ "$DRY_RUN" = "1" ]; then
    printf "  ${YELLOW}↻${NC} ${BOLD}dry-run complete${NC} · no changes made\n"
  else
    printf "  ${GREEN}✓${NC} ${BOLD}uninstall complete${NC} · v${VERSION}\n"
    printf "    ${DIM}~/.claude/RULES-CODE-QUALITY.md and any project's .audit/ left untouched${NC}\n"
  fi
  rule
  echo
  exit 0
}
