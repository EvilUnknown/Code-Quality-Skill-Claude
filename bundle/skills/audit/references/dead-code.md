# Dead Code Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/dead-code.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.

### Skip rules — auto-detected before scanning
Claude Code checks the codebase before auditing and skips irrelevant items:

| If project has NO... | Skip these checklist items |
|---------------------|---------------------------|
| Test files | All testing coverage and mock requirements |
| Staging / CI config | All staging environment checks |
| Monitoring SDK in deps | SDK-specific monitoring checks |
| React Native / mobile code | All mobile-specific checks |
| Frontend / UI code | Frontend, accessibility, component checks |
| Backend / API code | Backend, DB, auth endpoint checks |
| Database / ORM | All DB query and schema checks |
| File upload feature | File upload security checks |
| Queue / job system | Queue and worker checks |
| Multi-tenant architecture | Row-level security checks |

**Never add an issue for something that doesn't exist in this project.**
- Absent feature/file/class → drop the check silently (no finding, no `[!]`).
- Present feature/file/class with a bug → report it.
- The audit detects BUGS in existing code; it never proposes new features. See `SKILL.md` → "Bug rule — NEVER suggest new features".

Examples for this category (almost all checks here are about existing code — that's the right shape):
- ✅ Unused `import` / `use` statement EXISTS → report.
- ✅ `console.log` / `print` / `dd()` left in production code → report.
- ✅ Commented-out code block EXISTS → report.
- ✅ Defined controller/view/route NEVER referenced anywhere → report.
- ❌ Project has no `Logger` abstraction → do NOT report "should introduce Logger". (That's a feature, not dead code.)

---

## Checklist — Per Stack

### NestJS
- [!] No unused `import` statements in any `.ts` file
- [!] No unused `@Injectable()` services — not provided in any module
- [!] No unused module registered in `AppModule` or any feature module
- [!] No unused DTOs, entities, or enums
- [!] No `console.log()` or `console.error()` left in production code — use Logger
- [!] No commented-out code blocks
- [!] No unused `@Column()` fields on entities that no longer exist in DB schema
- [!] No unregistered controllers (defined but not in any module's `controllers: []`)
- [!] No unused interceptors, guards, or pipes registered globally but never triggered

### Next.js
- [!] No unused `import` statements
- [!] No unused React components — not rendered anywhere
- [!] No unused custom hooks — not called anywhere
- [!] No unused utility functions in `src/utils/`
- [!] No `console.log()` in production code paths (Server Components, API routes, client code)
- [!] No commented-out code blocks
- [!] No orphaned API routes — not called by any page, component, or external client
- [!] No env vars defined in `.env.example` that are never referenced anywhere in code (dead config)
- [!] No unused `next.config.js` rewrites/redirects
- [!] No pages/layouts that are unreachable from the navigation

### PHP (Laravel)
- [!] No unused `use` statements at top of any PHP file
- [!] No unused Service, Repository, or Helper class — not bound in `AppServiceProvider` or used anywhere
- [!] No `dd()`, `dump()`, `var_dump()`, `print_r()` anywhere in codebase
- [!] No commented-out code blocks
- [!] No routes registered in `web.php` or `api.php` with no active controller method
- [!] No controller methods that are not mapped to any route
- [!] No unused Eloquent relationships defined on models
- [!] No unused middleware registered in `Kernel.php`
- [!] No unused config keys in `config/` files
- [!] No unused packages in `composer.json` — run `composer unused`
- [!] No migration files that were created but never applied or are superseded

### Python — Django
- [!] No unused `import` statements
- [!] No unused view functions — not mapped in `urls.py`
- [!] No unused URL patterns in `urls.py` — not reachable from root
- [!] No unused model fields — not used in any serializer, view, or template
- [!] No `print()` statements in any production code
- [!] No commented-out code blocks
- [!] No unused signals — `@receiver` decorator on function never triggered
- [!] No unused Celery tasks — not called anywhere in the codebase
- [!] No unused apps in `INSTALLED_APPS` — not providing models or functionality
- [!] No unused packages in `requirements.txt`
- [!] No unused template files in `templates/` directory

### Python — FastAPI
- [!] No unused `import` statements
- [!] No unused router — not included in `app.include_router()`
- [!] No unused Pydantic schema — not referenced in any route or service
- [!] No `print()` statements in production code
- [!] No commented-out code blocks
- [!] No unused `Depends()` functions in `core/dependencies.py`
- [!] No unused SQLAlchemy models — not referenced anywhere
- [!] No unused background task functions
- [!] No unused packages in `requirements.txt`

### React Native
- [!] No unused `import` statements
- [!] No unused components — not rendered in any screen or navigator
- [!] No unused screens — not registered in any navigator
- [!] No `console.log()` / `console.warn()` / `console.error()` in production paths (should be behind `__DEV__`)
- [!] No commented-out code blocks
- [!] No unused hooks — not called anywhere
- [!] No unused Redux actions, reducers, or selectors
- [!] No unused styles in `StyleSheet.create()` objects
- [!] No unused assets (images, fonts, icons) imported but never used
- [!] No unused packages in `package.json` — run `npx depcheck`
- [!] No screens registered in navigator that are not linked from anywhere

### All Stacks — Common
- [!] No unused variables or function parameters
- [!] No unreachable code (after unconditional return/throw/raise)
- [!] No empty catch/except blocks without a justifying comment
- [!] No placeholder implementations (`throw new Error('not implemented')`, `pass`, `raise NotImplementedError`) in production paths
- [!] No TODO/FIXME/HACK comments without a tracked issue number
- [!] No feature flag that was permanently enabled — remove the flag and dead branch
- [!] No deprecated code still being called
