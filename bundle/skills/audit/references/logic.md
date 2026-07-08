# Logic Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/logic.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.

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
- ❌ No DB transaction wrapper anywhere in the project → do NOT report "should add transaction wrapper" if there are no multi-table writes either.
- ✅ Multi-table write EXISTS but is not wrapped in a transaction → report.
- ✅ Code uses `parseFloat(price)` for money EXISTS → report (use integers/Decimal).
- ✅ `findOne()` result is dereferenced without null check EXISTS → report.

---

## Checklist — Per Stack

### NestJS
- [!] No `entity.relation` accessed without checking if relation is loaded (TypeORM lazy relations)
- [!] `findOne()` result checked for `null` before use — not assumed to exist
- [!] No `parseFloat()` or JS float arithmetic for monetary values — use integers (cents)
- [!] `Promise.all()` used for independent async operations — not sequential `await` chains
- [!] `@Transaction()` or `dataSource.transaction()` wrapping multi-entity writes
- [!] No missing `await` on service calls inside controller methods
- [!] `parseInt()` / `Number()` results validated — not assumed to be a valid number
- [!] DTO class-transformer `@Type(() => Number)` applied where needed — not relying on implicit coercion

### Next.js
- [!] Server Actions / API routes handle `null` from DB queries before returning data
- [!] `params` and `searchParams` validated before use in dynamic routes
- [!] No float arithmetic for cart totals, prices, or discounts — use integers (cents)
- [!] `useEffect` dependencies array complete — no stale closure bugs
- [!] No direct state mutation — always use setter functions
- [!] `Suspense` boundaries in place to handle async Server Component loading
- [!] `notFound()` / `redirect()` called appropriately for missing resources
- [!] Form validation runs on server side in addition to client side

### PHP (Laravel)
- [!] `->first()` result checked for `null` before accessing properties — use `->firstOrFail()` or null check
- [!] No float arithmetic for monetary values — use `bcmul()`, `bcadd()`, `bcsub()` or integer cents
- [!] `DB::transaction()` wrapping all multi-table write operations
- [!] `optional()` helper or null-safe operator `?->` used for nullable relations
- [!] `$request->validated()` used — not `$request->all()` or `$request->input()` directly in service
- [!] Eloquent `with()` for relations — not accessing relation properties that trigger lazy load inside loops
- [!] Carbon date operations account for timezone — `->setTimezone()` in presentation layer only
- [!] Queue jobs handle `ModelNotFoundException` — model may be deleted by the time job runs

### Python — Django
- [!] `.first()` / `.get()` results checked for `None` before attribute access
- [!] `get_object_or_404()` used in views — not bare `.get()` that raises `DoesNotExist`
- [!] No float for monetary values — use `Decimal` from Python's `decimal` module
- [!] `select_for_update()` used where race conditions on DB records are possible
- [!] `@transaction.atomic` on all views/services that write to multiple tables
- [!] `F()` expressions used for DB-side arithmetic — not read-modify-write in Python
- [!] Celery tasks handle `DoesNotExist` — object may be deleted before task runs
- [!] `datetime.utcnow()` or `timezone.now()` used — not `datetime.now()` (local time)

### Python — FastAPI
- [!] `db.query().first()` result checked for `None` before use
- [!] No float for monetary values — use `Decimal`
- [!] SQLAlchemy operations that must be atomic wrapped in explicit transaction
- [!] Pydantic validators enforce numeric ranges, string lengths, enum membership
- [!] `asyncio.gather()` for independent async DB/API calls — not sequential `await`
- [!] Background tasks handle exceptions — `BackgroundTasks` failures don't crash the request
- [!] `datetime` fields stored as `timezone.utc` — not naive datetimes

### React Native
- [!] `state?.items` or `state.items ?? []` before calling `.map()` / `.reduce()` / `.filter()`
- [!] `AsyncStorage.getItem()` result checked for `null` before `JSON.parse()`
- [!] No float arithmetic for prices — use integers (cents) and format only at display time
- [!] `useEffect` cleanup function returned — prevents memory leaks on screen unmount
- [!] Navigation `params` validated before use — user may have navigated with stale/missing params
- [!] Offline state handled — API calls wrapped with network check or graceful fallback UI
- [!] `FlatList` `keyExtractor` returns unique, stable keys — not array index
- [!] Redux/Zustand state never mutated directly — always via actions/setters

### Flutter / Dart — only if there are widgets (`.dart` with `build(` / `State<`)
> Report ONLY against existing widget code; parity/Bug rule still applies.
- [!] 🔴 `BuildContext` used AFTER an `await` (async gap) without a `if (!mounted) return;` guard — the widget may be gone → crash / wrong context (`Navigator.of(context)`, `ScaffoldMessenger.of(context)`, `Theme.of(context)` after await).
- [!] 🔴 `setState()` called after `dispose()` or on an unmounted `State` — throws in debug, no-op leak in release.
- [!] 🟡 `Future`/`Stream` in a widget not cancelled/ignored on dispose — result lands on a dead widget.
- [!] 🟡 Nullable value from `?[]` / `firstWhere` / JSON map used without null / `orElse` handling.
- [!] 🟡 Money as `double` — use `int` (cents) or `Decimal`; format only at display.
- [!] 🔵 `late` field read before assignment path is guaranteed — `LateInitializationError`.

### All Stacks — Common
- [!] No unchecked null/None/undefined dereference before use
- [!] Every `if/else if/switch/match` has a `default`/`else`/`_` branch
- [!] No float/double for monetary calculations — integers (cents) or Decimal
- [!] All dates stored in UTC — timezone conversion in presentation layer only
- [!] Multi-table writes wrapped in a database transaction
- [!] Empty array/list handled before `.reduce()` / aggregate operations
- [!] Loops have guaranteed exit conditions
- [!] All async operations awaited and have error handling
- [!] No mixed return types from the same function
- [!] Input sanitized before use in file paths, shell commands, or template rendering
