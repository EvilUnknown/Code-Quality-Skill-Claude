# Duplicate Code Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/duplicate.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.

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

Examples for this category:
- ❌ Project has no Service / Repository / Resource layer at all → do NOT report "should introduce service/repository pattern".
- ❌ Project has no `ERROR_CODES` constants file → do NOT report "should create error codes file".
- ❌ Project has no central `apiClient.ts` → do NOT report "should create apiClient".
- ✅ Same business rule implemented in 2+ places EXISTS → report.
- ✅ Same magic string / endpoint URL repeated in 3+ files EXISTS → report.
- ✅ Same Tailwind class string repeated 5+ times EXISTS → report.

---

## Checklist — Per Stack

### NestJS
- [!] No business logic in controllers — controllers only call service methods
- [!] No `TypeORM` repository calls outside of repository classes — never in service or controller directly
- [!] No `fetch`/`axios`/`HttpService` calls outside of dedicated service classes
- [!] No duplicate `@UseGuards()` setup — extract to shared guard applied at module level
- [!] No duplicate DTO structure — extend or compose base DTOs
- [!] No duplicate Swagger decorator blocks — use `@ApiOkResponse()` from shared decorators
- [!] No duplicate error code strings — all from `ERROR_CODES` constants file
- [!] No duplicate config access — all via `ConfigService`, not scattered `process.env`

### Next.js
- [!] No `fetch()` calls inline in page components — all in `src/services/` layer
- [!] No duplicate data fetching logic between Server Components and Client Components
- [!] No duplicate form validation — reuse Zod schemas between server action and client
- [!] No duplicate layout/wrapper structure across pages — use shared Layout component
- [!] No duplicate `useEffect` + `fetch` pattern — extract to custom hook in `src/hooks/`
- [!] No duplicate Tailwind class strings — extract to shared component or `cn()` utility
- [!] No duplicate `getServerSession()` call pattern — wrap in a shared `requireAuth()` helper
- [!] No type definitions duplicated between API route and consuming component

### PHP (Laravel)
- [!] No DB queries in controllers — all queries in Repository or Eloquent scopes
- [!] No business logic in controllers — only in Service classes
- [!] No duplicate Eloquent `with()` chains across controllers — use Eloquent scopes
- [!] No duplicate validation rules across Form Requests — extend a base Form Request
- [!] No duplicate API Resource transformers — reuse or extend base Resource classes
- [!] No `Http::get()` / `Guzzle` calls outside of dedicated Service or client classes
- [!] No duplicate middleware logic — extract to named middleware
- [!] No magic numbers in multiple files — use `config/` files or `Constants` classes

### Python — Django
- [!] No DB queries in views — all in service layer or manager methods
- [!] No business logic in serializers — only in service layer
- [!] No duplicate `Q()` query objects — extract to manager methods or querysets
- [!] No `requests.get()` calls outside of dedicated service modules
- [!] No duplicate serializer field definitions — extend `BaseSerializer`
- [!] No duplicate URL pattern logic — use `DefaultRouter` or shared URL includes
- [!] No duplicate permission check logic — extract to custom `Permission` classes
- [!] No constants scattered in views/models — centralize in `core/constants.py`

### Python — FastAPI
- [!] No DB queries in router functions — all in repository layer
- [!] No business logic in router functions — only in service layer
- [!] No `httpx`/`requests` calls outside dedicated service modules
- [!] No duplicate Pydantic schema fields — compose using inheritance or `BaseModel`
- [!] No duplicate `Depends()` patterns — extract to `core/dependencies.py`
- [!] No duplicate response model definitions — reuse or extend base schemas
- [!] No magic strings repeated across routers — centralize in `core/constants.py`

### React Native
- [!] No inline `fetch()`/`axios()` calls in screen components — all in `src/services/`
- [!] No duplicate UI component logic across screens — extract to `src/components/`
- [!] No duplicate styles defined in multiple files — use shared theme/stylesheet
- [!] No duplicate navigation logic — extract to navigation helpers
- [!] No duplicate `AsyncStorage` / `Keychain` access patterns — extract to storage service
- [!] No duplicate Redux/Zustand selector logic — reuse selectors
- [!] No duplicate form validation logic across screens — shared validation utils

### All Stacks — Common
- [!] No business rule implemented in 2+ places
- [!] No validation logic written separately for the same field in multiple files
- [!] No magic number used in more than one place — named constant
- [!] No magic string (endpoint URL, error code, config key) repeated — centralized constant
- [!] No external API call outside the designated service layer
- [!] No identical error formatting logic duplicated — shared formatter
