# Performance Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/performance.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.

### Skip rules — auto-detected before scanning
| If project has NO... | Skip these checklist items |
|---------------------|---------------------------|
| Database / ORM | All DB query and N+1 checks |
| List endpoints | Pagination checks |
| Frontend / UI | Re-render, virtualization, image checks |
| React Native | FlatList, bridge call checks |
| Background jobs | Queue and worker checks |
| Caching layer | Cache invalidation checks |

**Never add an issue for something that doesn't exist in this project.**
- Absent feature/file/class → drop the check silently (no finding, no `[!]`).
- Present feature/file/class with a bug → report it.
- The audit detects BUGS in existing code; it never proposes new features. See `SKILL.md` → "Bug rule — NEVER suggest new features".

Examples for this category:
- ❌ No caching layer (Redis/Memcached) in deps → do NOT report "should add caching".
- ❌ No APM tool installed → do NOT report "should install APM / New Relic / Datadog".
- ❌ No CDN configured → do NOT report "should add CDN".
- ✅ Eloquent / SQLAlchemy query EXISTS with N+1 (relations accessed in loop without eager load) → report.
- ✅ List endpoint EXISTS without pagination → report.
- ✅ `next/image` is used in some files but raw `<img>` mixed in others → report (inconsistent existing usage).

---

## Checklist — Performance

### Database Queries
- [!] No N+1 queries — use eager loading, JOIN, or batch fetch
- [!] All list queries have pagination — no unbounded `findAll()` / `all()` / `SELECT *`
- [!] Default page size enforced (e.g. 20), max page size enforced (e.g. 100)
- [!] No query inside a loop — batch instead
- [!] Indexes exist on all columns used in WHERE / JOIN / ORDER BY
- [!] `EXPLAIN` / `EXPLAIN ANALYZE` run on all slow queries (> 100ms)
- [!] No `SELECT *` on large tables — only fetch needed columns
- [!] Read-heavy operations use read replica if available
- [!] Connection pool size tuned — not default

### Async & Parallelism
- [!] Independent async operations run in parallel (`Promise.all`, `asyncio.gather`, etc.)
- [!] Long-running operations (email, report, export) moved to background queue — not blocking HTTP
- [!] No synchronous file I/O in request handler — use async equivalent
- [!] No `sleep()` / blocking wait in request path

### Caching
- [!] Expensive computations cached with appropriate TTL
- [!] Frequently-read, rarely-changed data cached (config, lookup tables)
- [!] Cache invalidation implemented when underlying data changes
- [!] No cache stampede risk on high-traffic keys (use lock or probabilistic refresh)

### Memory
- [!] No memory leaks — event listeners cleaned up on unmount/destroy
- [!] Large datasets processed in chunks/streams — not loaded entirely into memory
- [!] No unbounded in-memory arrays that grow with user data
- [!] Subscriptions / timers / intervals cleaned up properly

### Frontend (Next.js)
- [!] No unnecessary re-renders — `useMemo`, `useCallback`, `React.memo` where appropriate
- [!] Heavy components lazy-loaded (`next/dynamic`, `React.lazy`)
- [!] Images use `next/image` — automatic optimization and lazy loading
- [!] Long lists virtualized (`react-window` or equivalent)
- [!] No blocking scripts in `<head>` — use `defer` or `async`
- [!] Core Web Vitals: LCP < 2.5s, CLS < 0.1, INP < 200ms target (INP replaced FID in Mar 2024)

### React Native
- [!] `FlatList` / `SectionList` used for all lists — not `ScrollView + map`
- [!] `initialNumToRender` and `maxToRenderPerBatch` configured on FlatList
- [!] Heavy images optimized and cached (`react-native-fast-image`)
- [!] No unnecessary bridge calls in render path
- [!] JS bundle size minimized — no unused large dependencies

### Per Stack

**NestJS**
- [!] `@nestjs/throttler` configured — rate limiting prevents abuse
- [!] DTOs use `@Transform` + `@Type` correctly — no unnecessary object creation
- [!] Interceptors for response transformation don't block — async only

**Laravel**
- [!] `Eager loading` via `with()` on all Eloquent queries with relations
- [!] `chunk()` used for processing large datasets — not `all()`
- [!] `Cache::remember()` used for expensive queries
- [!] Queue workers handle slow jobs — not synchronous in controller

**Django**
- [!] `select_related()` / `prefetch_related()` on all querysets with relations
- [!] `only()` / `defer()` used on large model queries
- [!] `iterator()` for large queryset processing
- [!] Celery tasks for slow operations

**FastAPI**
- [!] `asyncio.gather()` for parallel DB/API calls
- [!] Background tasks (`BackgroundTasks`) for non-critical async work
- [!] Response streaming for large payloads

**Flutter / Dart** — only if there are widgets (`.dart` with `build(` / `StatefulWidget`)
> Report ONLY against existing widget code; do NOT demand these of a non-Flutter project.
- [!] 🔴 Controller / subscription created but NOT disposed in `dispose()` (`AnimationController`, `TextEditingController`, `ScrollController`, `StreamSubscription`, `FocusNode`) — memory leak.
- [!] 🔴 Long/unbounded list built as `ListView(children: [...])` / `Column` of mapped items instead of `ListView.builder` / `SliverList` — builds every item up front.
- [!] 🟡 Expensive work inside `build()` (network, DB, JSON decode, heavy compute) — `build()` runs every frame; move to `initState`/a future/state.
- [!] 🟡 Widgets that could be `const` are not (`const` constructors skip rebuilds) — especially in list items and leaves.
- [!] 🟡 `setState()` rebuilding a large subtree when only a small leaf changes — split the widget or use a targeted rebuild.
- [!] 🟡 Images loaded at full resolution without `cacheWidth`/`cacheHeight` or `ResizeImage` for thumbnails.
- [!] 🔵 `Opacity` / `ClipRRect` / `saveLayer` used in hot paths where a cheaper option exists.
