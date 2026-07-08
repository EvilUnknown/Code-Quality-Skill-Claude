# fs.sh — file-copy helpers + outcome counters. Sourced by fcode-agent.sh (not executed).
# Reads DRY_RUN (set by the entry script) at call time.

CREATED=0
UPDATED=0
UNCHANGED=0

# write_file <dest> <src> — copy file, count outcome, translate paths.
# Path translation: any "python[3] .claude/skills/audit/scripts/render.py"
# (with optional whitespace) becomes "python[3] $HOME/.claude/skills/audit/scripts/render.py".
write_file() {
  local dest="$1"
  local src="$2"
  local content
  if [[ "$src" == *.md || "$src" == *.json ]]; then
    content=$(sed -E 's|(python[3]?[[:space:]]+)\.claude/skills/audit/scripts/render\.py|\1"$HOME/.claude/skills/audit/scripts/render.py"|g' "$src")
  else
    content=$(cat "$src")
  fi

  if [ -f "$dest" ]; then
    if printf '%s\n' "$content" | diff -q - "$dest" >/dev/null 2>&1; then
      UNCHANGED=$((UNCHANGED + 1))
      return
    fi
    if [ "$DRY_RUN" = "1" ]; then
      echo -e "  ${DIM}[dry-run] would update${NC} $dest"
    else
      printf '%s\n' "$content" > "$dest"
    fi
    UPDATED=$((UPDATED + 1))
  else
    if [ "$DRY_RUN" = "1" ]; then
      echo -e "  ${DIM}[dry-run] would create${NC} $dest"
    else
      mkdir -p "$(dirname "$dest")"
      printf '%s\n' "$content" > "$dest"
    fi
    CREATED=$((CREATED + 1))
  fi
}

# copy_tree <src_root> <dest_root> — copy a file tree, skipping junk files.
copy_tree() {
  local src_root="$1"
  local dest_root="$2"
  local src rel
  while IFS= read -r src; do
    rel="${src#$src_root/}"
    write_file "$dest_root/$rel" "$src"
  done < <(find "$src_root" -type f -not -name '.DS_Store' -not -path '*/__pycache__/*' -not -name '*.pyc')
}
