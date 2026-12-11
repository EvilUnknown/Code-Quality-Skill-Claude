# Project context — load the project's own agent rules and skills

> Read by every audit flow (`/audit`, `/audit-rescan`, `/audit-fix-all`, `/audit-score`) right after `RULES-CODE-QUALITY.md`.

A project often already states its own conventions for AI agents. Load them together with this skill so findings and fixes follow the project, not only the global defaults.

## What to load (project root, if present)

| Source | Files |
|---|---|
| Claude Code | `CLAUDE.md`, `CLAUDE.local.md`, `.claude/CLAUDE.md`, nested `CLAUDE.md` in the directories of the files being scanned/fixed |
| Claude Code skills | `.claude/skills/*/SKILL.md` — read the frontmatter `description` of each; read the full skill (and the references it points to) only when it covers the stack, layer or files in scope |
| Claude Code agents / commands | `.claude/agents/*.md`, `.claude/commands/*.md` — only when they define coding conventions (review checklists, style, architecture) |
| Other agents | `AGENTS.md`, `GEMINI.md`, `.cursorrules`, `.cursor/rules/*.mdc`, `.windsurfrules`, `.clinerules`, `.github/copilot-instructions.md`, `.github/instructions/*.md` |
| Project-local rules | `RULES-CODE-QUALITY.md` in the project root (already overrides the global copy) |

Loading these is **reading context, not scanning**: the hidden-path skip rule (`.claude/`, `.cursor/`, …) still applies — never report issues *in* these files.

## Priority — the project wins

**Project rules > this skill's rules.** When a loaded project file and `RULES-CODE-QUALITY.md` / a category reference disagree, follow the project:

- The project allows something this skill forbids (e.g. functions up to 50 lines, a `utils/` folder instead of a service layer, inline UI text) → NOT a finding.
- The project requires something this skill does not (e.g. "all HTTP calls go through `apiClient`", "use `Result<T>` instead of throwing") → a violation in scanned code IS a finding.
- The project changes a limit or severity → use the project's value.
- Two project files disagree → the more specific one wins (nested `CLAUDE.md` > root `CLAUDE.md` > `AGENTS.md` / other agents' files).
- Where the project says nothing, this skill's rules apply unchanged.

## Findings from project rules

A violation of an explicit project rule in scanned code:

- **Category**: the matching audit category (security, logic, …); `consistency` when none fits.
- **Severity**: the project's own severity if it states one; otherwise 🟡 HIGH.
- **why**: cite the source — `per CLAUDE.md:42 — "<rule text>"`.

The Bug rule still holds: a project rule that targets something the code does not contain → drop it silently.
