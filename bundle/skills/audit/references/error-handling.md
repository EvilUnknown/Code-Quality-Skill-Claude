# Error Handling Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/error-handling.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.

### Skip rules — auto-detected before scanning
| If project has NO... | Skip these checklist items |
|---------------------|---------------------------|
| Async operations | Async error handling checks |
| Queue / background jobs | Worker error and retry checks |
| External API calls | External service error checks |
| Frontend / UI | Error boundary, user-facing error checks |
| React Native | Mobile-specific error handling |
| File upload | Upload error handling checks |

**Never add an issue for something that doesn't exist in this project.**
- Absent feature/file/class → drop the check silently (no finding, no `[!]`).
- Present feature/file/class with a bug → report it.
- The audit detects BUGS in existing code; it never proposes new features. See `SKILL.md` → "Bug rule — NEVER suggest new features".

Examples for this category:
- ❌ Project has no `AppException` / `AppError` custom error class → do NOT report "should create custom error class".
- ❌ Project has no global exception filter / global handler → do NOT report "should add global handler".
- ❌ Project has no error tracker (Sentry/Bugsnag) → do NOT report "should install Sentry".
- ❌ Project has no React `ErrorBoundary` → do NOT report "should add ErrorBoundary".
- ✅ Empty `catch (e) {}` block EXISTS → report.
- ✅ `throw "string"` (raw string thrown) EXISTS → report.
- ✅ Custom `AppException` class EXISTS but raw `throw new Error()` is mixed in → report (inconsistent use of an EXISTING pattern).
- ✅ `async` function call WITHOUT try/catch and outside a global handler EXISTS → report.

---

## Checklist — Error Handling

### Global Error Handler
- [!] Global error handler implemented on backend — catches all unhandled exceptions
- [!] Global error handler returns standard error response format — never raw exception
- [!] Global error handler logs full context: requestId, userId, stack trace
- [!] Frontend error boundary implemented — catches React render errors
- [!] React Native: `ErrorBoundary` wraps root navigator — no silent crash

### Custom Error Classes
- [!] Custom error class (`AppError` / `AppException`) defined with: code, httpStatus, message
- [!] All thrown errors use custom class — no raw `throw new Error("string")`
- [!] No raw strings thrown anywhere: `throw "something went wrong"` — forbidden
- [!] Custom errors imported and used consistently across all modules

### Async Error Handling
- [!] Every `async/await` call has `try-catch` or is inside a function with global handler
- [!] No unhandled `Promise` — every `.then()` has `.catch()` or uses `await` with try-catch
- [!] No fire-and-forget async without error handling
- [!] `Promise.all` failures handled — one rejection doesn't silently lose all results (use `Promise.allSettled` if partial failure is acceptable)

### Silent Error Swallowing
- [!] No empty `catch` blocks — every catch either handles, logs, or re-throws
- [!] No `catch (e) {}` with nothing inside
- [!] No `catch (e) { return null; }` without logging
- [!] No `catch (e) { console.log(e); }` in production — use structured logger

### Error Responses to Client
- [!] All error responses use standard envelope: `{ success: false, error: { code, message, fields } }`
- [!] Stack traces never sent to client — generic message only
- [!] DB error messages never sent to client
- [!] Internal file paths never sent to client
- [!] Validation errors include field-level details: `{ field, code, message }` per field
- [!] All validation errors returned at once — not one at a time

### External Service Errors
- [!] All external HTTP/API calls wrapped in try-catch
- [!] Timeout configured on all external calls — no indefinite hang
- [!] Retry logic implemented for transient failures (network errors, 5xx)
- [!] Circuit breaker pattern for unreliable external services
- [!] External service failure does not crash the entire application — graceful degradation

### Background Jobs / Queues
- [!] Queue job failures logged with full context
- [!] Failed jobs retried with exponential backoff
- [!] Dead letter queue or failure handler configured for jobs that exhaust retries
- [!] Job failure does not crash the worker process

### Logging
- [!] Every error logged with: requestId, userId, input data, stack trace
- [!] Log level used correctly: `ERROR` for failures, not `INFO` or `WARN`
- [!] Sensitive data never logged: passwords, tokens, card numbers, PII
- [!] Logs are structured JSON — not plain string concatenation

### Graceful Degradation
- [!] Non-critical feature failure does not crash the main app flow
- [!] Optional services (recommendations, analytics) fail silently without breaking core
- [!] Partial failures return partial results with error indication — not a hard crash
- [!] User shown friendly fallback UI when non-critical section fails

### Per Stack

**NestJS**
- [!] `@Catch()` global exception filter registered in `main.ts`
- [!] `HttpException` subclasses used for known HTTP errors
- [!] `AppException` extends `HttpException` — consistent error shape
- [!] `@UseFilters()` on controllers that need special error handling

**Laravel**
- [!] `Handler.php` `render()` returns standard JSON error response
- [!] `AppException` extends `Exception` with `render()` method
- [!] `report()` method logs to structured logger — not just `Log::error($e)`
- [!] Queue job `failed()` method implemented on all Job classes

**Django**
- [!] Custom exception handler registered in `REST_FRAMEWORK` settings
- [!] `AppError` base exception class with `http_status` and `code`
- [!] Django signals or middleware for unhandled exception logging
- [!] Celery task `on_failure` handler implemented

**FastAPI**
- [!] `@app.exception_handler(AppError)` registered in `main.py`
- [!] `@app.exception_handler(Exception)` catches unexpected errors
- [!] HTTPException used for known HTTP errors — custom AppError for business errors
- [!] Background task failures logged via `on_error` callback

**React Native**
- [!] `ErrorBoundary` component wraps entire app in `App.tsx`
- [!] Network errors handled gracefully — offline state shown to user
- [!] Failed API calls show retry option — not silent blank screen
- [!] Crash reports sent to Sentry / error tracker with device context
