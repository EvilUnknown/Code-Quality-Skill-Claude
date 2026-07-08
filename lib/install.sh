# install.sh — install / refresh flow. Sourced by fcode-agent.sh; defines do_install.
# Uses: SOURCE_HOME, TARGET_HOME, DRY_RUN, FORCE, HOOK_MARKER, VERSION,
#       manage_hooks(), and the ui.sh / fs.sh helpers + counters.

do_install() {
  # ── Step 1: skills ────────────────────────────────────────────────
  step "skills" "$TARGET_HOME/skills/"
  copy_tree "$SOURCE_HOME/skills" "$TARGET_HOME/skills"
  [ "$DRY_RUN" = "0" ] && chmod +x "$TARGET_HOME/skills/audit/scripts/render.py" 2>/dev/null || true
  ok "audit · audit-fix-all · audit-rescan · audit-score"
  echo

  # ── Step 2: rules ─────────────────────────────────────────────────
  # RULES-CODE-QUALITY.md is the universal principles file — preserve user edits.
  # RULES-examples.md is bundled reference data — always update to latest.
  step "rules" "$TARGET_HOME/RULES-CODE-QUALITY.md"
  if [ -f "$TARGET_HOME/RULES-CODE-QUALITY.md" ]; then
    if diff -q "$SOURCE_HOME/RULES-CODE-QUALITY.md" "$TARGET_HOME/RULES-CODE-QUALITY.md" >/dev/null 2>&1; then
      UNCHANGED=$((UNCHANGED + 1))
      ok "matches bundled version (no change)"
    elif [ "$FORCE" = "1" ]; then
      if [ "$DRY_RUN" = "1" ]; then
        warn "[dry-run] [--force] would overwrite RULES-CODE-QUALITY.md"
      else
        cp "$SOURCE_HOME/RULES-CODE-QUALITY.md" "$TARGET_HOME/RULES-CODE-QUALITY.md"
        warn "[--force] overwrote RULES-CODE-QUALITY.md (your edits replaced)"
      fi
      UPDATED=$((UPDATED + 1))
    else
      UNCHANGED=$((UNCHANGED + 1))
      warn "existing RULES-CODE-QUALITY.md differs — preserved"
      hint "re-run with --force to overwrite with bundled version"
    fi
  else
    if [ "$DRY_RUN" = "1" ]; then
      ok "[dry-run] would create RULES-CODE-QUALITY.md"
    else
      mkdir -p "$TARGET_HOME"
      cp "$SOURCE_HOME/RULES-CODE-QUALITY.md" "$TARGET_HOME/RULES-CODE-QUALITY.md"
      ok "created RULES-CODE-QUALITY.md"
    fi
    CREATED=$((CREATED + 1))
  fi
  # RULES-examples.md is bundled reference data — overwrite each install (non-user-config)
  write_file "$TARGET_HOME/RULES-examples.md" "$SOURCE_HOME/RULES-examples.md"
  echo

  # ── Step 3: settings (hooks) ──────────────────────────────────────
  step "settings" "$TARGET_HOME/settings.json"
  if [ "$DRY_RUN" = "1" ]; then
    ok "[dry-run] would replace $HOOK_MARKER blocks"
  else
    mkdir -p "$TARGET_HOME"
    hook_out=$(manage_hooks install 2>&1)
    ok "$(echo "$hook_out" | sed 's/^[[:space:]]*//')"
  fi
  echo

  # Note: branding lives in ~/.claude/RULES-CODE-QUALITY.md or skill files —
  # this installer never touches the user's shell rc files.
  # Per-project .audit/ is bootstrapped automatically on first /audit call.

  # ── Summary ───────────────────────────────────────────────────────
  rule
  if [ "$DRY_RUN" = "1" ]; then
    printf "  ${YELLOW}↻${NC} ${BOLD}dry-run complete${NC}   · no changes written\n"
  else
    printf "  ${GREEN}✓${NC} ${BOLD}install complete${NC}  · v${VERSION}\n"
  fi
  printf "    ${DIM}%d created · %d updated · %d unchanged${NC}\n" \
    "$CREATED" "$UPDATED" "$UNCHANGED"
  rule
  echo

  # ── Next steps ────────────────────────────────────────────────────
  printf "  ${BOLD}Use it${NC}\n"
  printf "    ${MAGENTA}/audit${NC}            run from any project (bootstraps .audit/ on first call)\n"
  printf "    ${MAGENTA}/audit-score${NC}      overall quality score (0–10)\n"
  printf "    ${MAGENTA}/audit-fix-all${NC}    autonomous fix loop\n"
  printf "    ${MAGENTA}/audit-rescan${NC}     delta scan after edits\n"
  echo
  printf "  ${BOLD}Reference${NC}\n"
  printf "    ${DIM}skills:${NC}    %s\n" "$TARGET_HOME/skills/"
  printf "    ${DIM}rules:${NC}     %s\n" "$TARGET_HOME/RULES-CODE-QUALITY.md"
  printf "    ${DIM}settings:${NC}  %s\n" "$TARGET_HOME/settings.json"
  echo
  printf "  ${DIM}Hooks (RULES, quality gate) only fire in projects that have .audit/.${NC}\n"
  printf "  ${DIM}Manual bootstrap: cd <project> && python3 ~/.claude/skills/audit/scripts/render.py bootstrap${NC}\n"
  echo
}
