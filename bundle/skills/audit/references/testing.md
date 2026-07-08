# Testing Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/testing.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.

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
- ❌ Project has zero test files → entire category skipped (per Skip rules above). Do NOT report "should write tests".
- ❌ Coverage is below 80% on file X → do NOT generate a finding "write more tests for file X". Coverage targets are aspirational, not bugs.
- ❌ A service method has no unit test → do NOT report "missing test for `MyService.foo()`". Missing-test ≠ buggy code.
- ✅ Existing test file uses `.only` / `.skip` left behind → report.
- ✅ Existing test calls a real DB / real API instead of a mock → report.
- ✅ Existing test depends on order of other tests (shared state in `beforeEach`) → report.
- ✅ Existing test has hardcoded data that breaks when constants change → report.

> **Diff / rescan is different — test parity.** The ❌ "missing test" examples above are about **pre-existing** code in a full audit. In a `/audit-rescan` over a diff, if the project **already has a test suite**, then code the diff **adds** must ship a test, code it **modifies** must update its test, and code it **deletes** must remove the orphaned test — those ARE findings. Only when the project has **no** test suite does "added code without a test" pass. Same shape for other conventions the project already keeps (`AppException`, structured logging, validation, migrations, `.env.example`). See `audit-rescan/SKILL.md` → "Companion-artifact parity".

---

## Checklist — Per Stack

### NestJS (Jest)
- [!] Every Service method has unit tests covering: success, validation error, not found, conflict
- [!] Every Controller has integration tests via `@nestjs/testing` + supertest
- [!] All external dependencies mocked: TypeORM repositories, HTTP calls, email, queues
- [!] Tests use `describe('ClassName.methodName')` + `it('should [scenario]')` naming
- [!] `beforeEach` resets all mocks — no shared state between tests
- ℹ️ Coverage ~80% is an aspirational target, NOT a finding (see skip rule above) — on all service files (`jest --coverage`)
- [!] No `.skip` or `.only` left in any test file
- [!] E2E tests cover full auth flow: register → login → protected route → logout

### Next.js
- [!] Every API route has tests: success (200/201), validation error (422), auth error (401/403), not found (404)
- [!] Server Actions tested with valid and invalid inputs
- [!] React components tested with React Testing Library — behavior not implementation
- [!] Custom hooks tested in isolation with `renderHook`
- [!] All `fetch` calls mocked — no real API calls in tests
- [!] `next/navigation` mocked where used (`useRouter`, `useParams`, `redirect`)
- ℹ️ Coverage ~80% is an aspirational target, NOT a finding (see skip rule above) — on API routes and business logic utilities
- [!] No `.skip` or `.only` left in any test file

### PHP (Laravel)
- [!] Every Service method has Feature or Unit test
- [!] Every API endpoint tested with `$this->postJson()` / `$this->getJson()` covering success + errors
- [!] Database tests use `RefreshDatabase` or `DatabaseTransactions` trait — no data leaks between tests
- [!] External services mocked with `Http::fake()` or `Mail::fake()` or `Queue::fake()`
- [!] Tests use `it('does X when Y')` naming (Pest) or `test_does_x_when_y()` (PHPUnit)
- [!] Factories exist for all models used in tests
- ℹ️ Coverage ~80% is an aspirational target, NOT a finding (see skip rule above) — on Services and Controllers (`php artisan test --coverage`)
- [!] No `->skip()` left in any test file

### Python — Django
- [!] Every view/viewset has tests using `APIClient` covering success + all error cases
- [!] Every service function has unit tests
- [!] All external calls mocked with `unittest.mock.patch`
- [!] Tests use `pytest-django` with `@pytest.mark.django_db` only where needed
- [!] `setUp` / `tearDown` resets state — no test order dependency
- [!] Factories use `factory_boy` for model creation
- ℹ️ Coverage ~80% is an aspirational target, NOT a finding (see skip rule above) — (`pytest --cov`)
- [!] No `pytest.mark.skip` left in any test file

### Python — FastAPI
- [!] Every router endpoint tested with `TestClient` covering success + all error cases
- [!] Every service function has unit tests
- [!] DB dependency overridden with `app.dependency_overrides` in tests — no real DB calls
- [!] External HTTP calls mocked with `respx` or `unittest.mock`
- [!] Tests use `test_[endpoint]_returns_[status]_when_[condition]` naming
- ℹ️ Coverage ~80% is an aspirational target, NOT a finding (see skip rule above) — (`pytest --cov`)
- [!] No `pytest.mark.skip` left in any test file

### React Native
- [!] Every screen has at minimum: render test, user interaction test, error state test
- [!] Navigation tested with `@react-navigation/native` mock
- [!] All API service calls mocked — no real network requests in tests
- [!] `AsyncStorage`, `Keychain`, and other native modules mocked
- [!] Redux/Zustand store tested in isolation
- [!] Offline behavior tested — app handles no-network state gracefully
- [!] No `.skip` or `.only` left in any test file

### All Stacks — Common
- [!] Tests are independent — no test relies on another test's output or order
- [!] No real API, DB, email, or storage calls in any unit/integration test
- [!] Edge cases tested: null/None input, empty array, zero, negative, boundary values
- [!] Error scenarios tested — not just happy paths
- [!] All tests pass with `npm test` / `pytest` / `php artisan test` / `yarn test`
- [!] Test files live next to source files or in a parallel `tests/` structure — not scattered
- [!] No hardcoded test data that could break when constants change — use factories/fixtures
- [!] CI pipeline runs tests on every push/PR — broken tests block merge
