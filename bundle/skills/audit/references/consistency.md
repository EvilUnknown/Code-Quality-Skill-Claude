# Consistency Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/consistency.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.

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

Examples for this category (consistency = "the project has a pattern, but uses it inconsistently"):
- ❌ No `TransformInterceptor` exists anywhere → do NOT report "should add TransformInterceptor".
- ❌ No `{success, data, error, request_id}` envelope exists anywhere → do NOT report "should adopt response envelope".
- ❌ No API versioning prefix (`/api/v1/`) used anywhere → do NOT report "should add versioning prefix".
- ❌ No central logger / `apiClient` exists → do NOT report "should centralize logger / apiClient".
- ✅ `TransformInterceptor` EXISTS but only some controllers use it → report (inconsistent application of an EXISTING pattern).
- ✅ Response envelope used in MOST routes but a few return raw data → report.
- ✅ `next/image` used in some files but raw `<img>` mixed in others → report.
- ✅ `Logger` used in most modules but `console.log` left in 2 files → report.

The trigger is "two patterns are mixed for the same job in the SAME codebase", not "this project doesn't follow my preferred pattern".

---

## Checklist — Per Stack

### NestJS
- [!] All controllers return responses through a `TransformInterceptor` or consistent response shape
- [!] All exceptions thrown are `AppException` or built-in NestJS `HttpException` subclasses — no raw `throw new Error()`
- [!] All DTOs use `class-validator` decorators consistently — not a mix of manual and decorator validation
- [!] `Logger` (NestJS built-in) used everywhere — no mix of `console.log` and `Logger`
- [!] All modules follow same structure: `module.ts`, `controller.ts`, `service.ts`, `repository.ts`, `dto/`
- [!] All entities stored in `*.entity.ts` files — not mixed with service or controller files
- [!] `ConfigService` used for all config access — not `process.env` directly in business logic
- [!] Swagger decorators (`@ApiTags`, `@ApiOperation`, `@ApiResponse`) on all controllers and methods
- [!] Naming: `camelCase` for variables/methods, `PascalCase` for classes, `UPPER_SNAKE_CASE` for constants

### Next.js
- [!] All API routes return the standard `{ success, data, error, request_id }` envelope
- [!] `NextResponse.json()` used consistently — not `Response.json()` mixed in
- [!] All server-side data fetching uses the same pattern (React Cache, `fetch` with revalidation, or Server Actions)
- [!] Error handling consistent — all API routes use a shared `withErrorHandler()` wrapper or try-catch with standard response
- [!] `next/image` used for all images — not raw `<img>` tags
- [!] `next/link` used for all internal navigation — not `<a href>` for client-side routes
- [!] Environment variable access centralized in `src/lib/config.ts` — not `process.env.X` scattered everywhere
- [!] All pages use the same metadata pattern (`generateMetadata()` or static `metadata` export)
- [!] Naming: `PascalCase` for components/pages, `camelCase` for hooks/utils, `UPPER_SNAKE_CASE` for constants

### PHP (Laravel)
- [!] All API controllers return responses via `response()->json()` with the standard envelope
- [!] All exceptions thrown are `AppException` — no raw `throw new \Exception()`
- [!] All validation done in Form Request classes — not `$request->validate()` inline in controller
- [!] All DB queries go through Repository classes — not `Model::where()` in controllers
- [!] `Log::info/error/warning` used — not `error_log()` or `var_dump()`
- [!] All API routes prefixed with `/api/v1/` — not mixed versioning
- [!] All responses use API Resource classes — not `$model->toArray()` or raw arrays
- [!] Naming: `camelCase` for methods/variables, `PascalCase` for classes, `snake_case` for DB, `UPPER_SNAKE_CASE` for constants
- [!] All route names follow `resource.action` convention (e.g., `users.index`, `orders.store`)

### Python — Django
- [!] All views return responses via DRF `Response()` with the standard envelope structure
- [!] All exceptions raised are `AppError` — no raw `raise Exception()`
- [!] All validation done in Serializer classes — not inline `if request.data.get(...)` in views
- [!] All DB queries in service layer or manager methods — not raw ORM in views
- [!] `logger.info/error/warning` used — not `print()` for logging
- [!] All API endpoints under `/api/v1/` prefix — consistent versioning
- [!] `DjangoJSONRenderer` or custom renderer used for consistent output format
- [!] Naming: `snake_case` for variables/functions, `PascalCase` for classes, `UPPER_SNAKE_CASE` for constants, `snake_case` for DB

### Python — FastAPI
- [!] All router functions return Pydantic response models — not raw `dict`
- [!] All exceptions raised are `AppError` — no raw `raise Exception()`
- [!] All request bodies validated via Pydantic schemas — no raw `dict` access
- [!] All DB access in repository layer — not in router functions
- [!] `logging` module used — not `print()` for any output
- [!] All routers prefixed consistently under `/api/v1/`
- [!] Response schemas consistent — `BaseResponse[T]` generic or equivalent wrapper
- [!] Naming: `snake_case` for functions/variables, `PascalCase` for classes/schemas, `UPPER_SNAKE_CASE` for constants

### React Native
- [!] All API calls go through `src/services/apiClient.ts` — not direct `axios`/`fetch` in screens
- [!] All screens use the same navigation pattern — not a mix of `navigation.navigate()` and `router.push()`
- [!] State management consistent — not a mix of Redux, Zustand, and Context for the same concern
- [!] All styles defined via `StyleSheet.create()` — not inline style objects mixed with stylesheet styles
- [!] Error handling consistent — all screens use the same error display pattern
- [!] Loading states handled consistently — same `ActivityIndicator` or skeleton pattern across screens
- [!] `accessibilityLabel` and `accessibilityRole` applied consistently across all interactive elements
- [!] Naming: `PascalCase` for components/screens, `camelCase` for hooks/utils/services, `UPPER_SNAKE_CASE` for constants

### All Stacks — Common
- [!] All API responses use the same `{ success, data, error, request_id, meta }` envelope
- [!] All error codes from the centralized error code enum/constants — no ad-hoc strings
- [!] HTTP status codes used correctly and consistently across all endpoints
- [!] All dates stored in UTC, ISO 8601 format in API responses
- [!] Logs structured with: timestamp, level, service, requestId, message, context
- [!] No raw `console.log` / `print` / `dd` / `var_dump` in production code
- [!] No sensitive data (password, token, card number) in any log
- [!] All list endpoints paginated with consistent `{ page, limit, total }` or cursor-based structure
- [!] All API endpoints versioned consistently (`/api/v1/`)
- [!] `.env.example` up to date with all required variable names
