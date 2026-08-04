#!/usr/bin/env python3
"""Merge / remove / count FCode hook blocks in a Claude Code settings.json.

Usage:
    merge_hooks.py <src_settings> <dst_settings> <action> <marker>

Actions:
    install  Remove FCode-marked blocks from dst, append fresh blocks from src,
             merge permissions.allow (union, purging LEGACY_ALLOW), then write dst.
    remove   Remove FCode-marked blocks from dst, then write dst.
    count    Print how many FCode-marked blocks currently exist in dst; no write.

A hook block is "ours" iff any of its inner hooks' command/prompt contains <marker>.
This is the JSON surgery the installer (fcode-agent.sh) delegates to.
"""
import json
import re
import sys
import pathlib

HOOK_KEYS = ("SessionStart", "PreToolUse", "PostToolUse", "Stop")

# Path-scoped grants FCode used to install (≤ v3.0.0). Claude Code matches file
# permissions on Edit(path) only — Write(path)/MultiEdit(path) rules match nothing
# and are reported as invalid at startup. Edit(path) already covers every
# file-editing tool, so these are purged on install and on uninstall.
LEGACY_ALLOW = (
    "Write(.claude/**)",
    "MultiEdit(.claude/**)",
    "Write(.audit/**)",
    "MultiEdit(.audit/**)",
)


def loads_lenient(text):
    """Parse JSONC: strip // line comments, /* block */ comments, trailing commas."""
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.DOTALL)
    text = re.sub(r'(?m)(^|\s)//[^\n]*', r'\1', text)
    text = re.sub(r",\s*([}\]])", r"\1", text)
    return json.loads(text)


def load_dst(dst_path):
    """Load the destination settings.json leniently; never crash the install."""
    if not dst_path.exists():
        return {}
    raw = dst_path.read_text()
    try:
        parsed = json.loads(raw)
    except json.JSONDecodeError:
        try:
            parsed = loads_lenient(raw)
            print("  note: settings.json was JSONC — re-writing as strict JSON", file=sys.stderr)
        except json.JSONDecodeError as ex:
            # Truly broken — back up and start fresh so install doesn't crash.
            backup = dst_path.with_suffix(dst_path.suffix + ".broken-bak")
            backup.write_text(raw)
            print(f"  ⚠ existing settings.json is broken JSON ({ex})", file=sys.stderr)
            print(f"    backed up to {backup} — writing a fresh file with FCode hooks only", file=sys.stderr)
            parsed = {}
    return parsed if isinstance(parsed, dict) else {}


def is_fcode_block(block, marker):
    """A block is ours iff any of its inner hooks carries the marker."""
    for h in block.get("hooks", []):
        text = (h.get("command") or "") + (h.get("prompt") or "")
        if marker in text:
            return True
    return False


def count_marked(dst, marker):
    hooks = dst.get("hooks", {})
    if not isinstance(hooks, dict):
        return 0
    return sum(1 for k in HOOK_KEYS for b in (hooks.get(k) or [])
               if is_fcode_block(b, marker))


def main():
    if len(sys.argv) != 5:
        print(__doc__, file=sys.stderr)
        return 2
    src_path = pathlib.Path(sys.argv[1])
    dst_path = pathlib.Path(sys.argv[2])
    action = sys.argv[3]
    marker = sys.argv[4]

    dst = load_dst(dst_path)

    if action == "count":
        print(count_marked(dst, marker))
        return 0

    src = json.loads(src_path.read_text()) if src_path.exists() else {}
    src_hooks = src.get("hooks", {}) or {}
    dst.setdefault("hooks", {})
    dst_hooks = dst["hooks"]

    removed = 0
    added = 0
    perms_migrated = 0

    # 1. Remove all FCode-installed blocks (atomic replace pattern).
    for key in HOOK_KEYS:
        if key in dst_hooks and isinstance(dst_hooks[key], list):
            before = len(dst_hooks[key])
            dst_hooks[key] = [b for b in dst_hooks[key] if not is_fcode_block(b, marker)]
            removed += before - len(dst_hooks[key])
            if not dst_hooks[key]:
                del dst_hooks[key]

    # 2. If installing, add fresh blocks from src + merge permissions.
    if action == "install":
        for key in HOOK_KEYS:
            if key in src_hooks:
                dst_hooks.setdefault(key, []).extend(src_hooks[key])
                added += len(src_hooks[key])
        if not dst_hooks:
            dst.pop("hooks", None)

        # Merge permissions.allow (union), dropping grants older versions installed.
        if "permissions" in src:
            src_allow = src["permissions"].get("allow", [])
            dst_perms = dst.setdefault("permissions", {})
            dst_allow = dst_perms.setdefault("allow", [])
            kept = [e for e in dst_allow if e not in LEGACY_ALLOW]
            perms_migrated = len(dst_allow) - len(kept)
            dst_allow[:] = kept
            for entry in src_allow:
                if entry not in dst_allow:
                    dst_allow.append(entry)

    # 3. On uninstall, also drop the permissions install added, so removal is
    #    symmetric with install (these .claude/**, .audit/** grants are FCode's).
    perms_removed = 0
    if action != "install" and "permissions" in src and "permissions" in dst:
        src_allow = src["permissions"].get("allow", [])
        dst_allow = dst["permissions"].get("allow", [])
        kept = [e for e in dst_allow if e not in src_allow and e not in LEGACY_ALLOW]
        perms_removed = len(dst_allow) - len(kept)
        # Only touch 'allow' — never drop the whole permissions object, which would
        # take the user's own sibling keys (deny / ask / additionalDirectories) with it.
        if kept:
            dst["permissions"]["allow"] = kept
        else:
            dst["permissions"].pop("allow", None)
            if not dst["permissions"]:
                dst.pop("permissions", None)

    # Drop a now-empty hooks object regardless of whether permissions were touched
    # (else uninstall can leave a stray '"hooks": {}' behind).
    if action != "install" and not dst_hooks:
        dst.pop("hooks", None)

    dst_path.parent.mkdir(parents=True, exist_ok=True)
    dst_path.write_text(json.dumps(dst, indent=2) + "\n")
    perms_note = f" · removed {perms_removed} permission grant(s)" if perms_removed else ""
    if perms_migrated:
        perms_note += f" · dropped {perms_migrated} invalid legacy grant(s)"
    print(f"  hooks: removed {removed} old · added {added} new{perms_note}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
