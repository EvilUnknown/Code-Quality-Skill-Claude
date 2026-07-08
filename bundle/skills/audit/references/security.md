# Security Audit

> Reference: rule definitions and per-stack checklist for this category.
> When a project finds issues, the agent writes them to `<project>/.audit/findings/security.md` (per-project state) using `[!]/[x]/[~]/[?]` markers — see `~/.claude/skills/audit/references/scan-flow.md` for that flow.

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
- Absent feature/middleware/package → drop the check silently (no finding, no `[!]`).
- Present feature/middleware/package with a bug → report it.
- The audit detects BUGS in existing code; it never proposes new features. See `SKILL.md` → "Bug rule — NEVER suggest new features".

Examples for this category:
- ❌ Project has no `helmet()` / `ThrottlerGuard` / rate limiter installed → do NOT report "missing helmet" / "missing rate limiter".
- ❌ Project has no `.env.example` → do NOT report "should add `.env.example`".
- ✅ `helmet()` IS installed but `contentSecurityPolicy: false` → report.
- ✅ `.env` IS committed to git (in repo) → report.
- ✅ Rate limiter IS configured but auth endpoints aren't covered → report.

---

## Checklist — Per Stack

### Secrets & Config (ALL stacks)
- [!] No hardcoded passwords, API keys, JWT secrets, or tokens in source code
- [!] All secrets loaded from `.env` via environment variables or secret manager
- [!] `.env` is in `.gitignore` — not committed to version control
- [!] `.env.example` exists with all required variable names (no real values)

### NestJS
- [!] JWT secret loaded via `ConfigService` — not `process.env` scattered in code
- [!] `@UseGuards(JwtAuthGuard)` applied to every protected controller/route
- [!] `@Roles()` + `RolesGuard` applied to admin-only endpoints
- [!] `ThrottlerGuard` applied globally or on auth endpoints
- [!] Passwords hashed with `bcrypt` (or `bcryptjs`) — not MD5/SHA
- [!] `class-validator` + `ValidationPipe` on all DTOs — `whitelist: true, forbidNonWhitelisted: true`
- [!] `helmet()` middleware applied in `main.ts`
- [!] CORS configured with explicit origins — not `origin: '*'` for credentialed requests
- [!] Exception filters never expose stack trace to client

### Next.js
- [!] `getServerSession()` / `auth()` checked on every protected API route
- [!] No sensitive data returned from Server Components without auth check
- [!] Environment variables: secrets use `SERVER_ONLY` variables (no `NEXT_PUBLIC_` prefix for secrets)
- [!] API routes validate and sanitize all `request.json()` / `request.formData()` input
- [!] `next.config.js` has security headers configured (CSP, X-Frame-Options, HSTS)
- [!] No sensitive data in client-side state or localStorage
- [!] CSRF protection for state-changing API routes

### PHP (Laravel)
- [!] All DB queries use Eloquent ORM or `DB::table()->where()` — no raw string concat
- [!] `$request->validate()` or Form Request used on every endpoint that receives input
- [!] `sanctum` / `passport` middleware on all protected routes
- [!] `Gate::authorize()` or Policy used for object-level authorization
- [!] Passwords hashed with `Hash::make()` (bcrypt) — not `md5()`/`sha1()`
- [!] `dd()` / `var_dump()` / `dump()` not present in any production code path
- [!] `APP_DEBUG=false` enforced in production `.env`
- [!] File uploads: `$request->file()->validate(['mimes:...', 'max:...'])` and stored outside `public/`
- [!] CSRF middleware (`VerifyCsrfToken`) active for web routes
- [!] `config/cors.php` has explicit `allowed_origins` — not `['*']`

### Python — Django
- [!] No raw SQL with f-strings or `%` formatting — use ORM or `cursor.execute(sql, [params])`
- [!] `@login_required` / `@permission_required` on every protected view
- [!] `request.user.has_perm()` checked for object-level authorization
- [!] Passwords hashed with `make_password()` (Django's PBKDF2/Argon2) — not `hashlib.md5`
- [!] `django-ratelimit` or similar applied to auth views
- [!] `DEBUG = False` in production settings
- [!] `ALLOWED_HOSTS` explicitly set — not `['*']`
- [!] `SECURE_SSL_REDIRECT`, `SESSION_COOKIE_SECURE`, `CSRF_COOKIE_SECURE` = `True` in production
- [!] `django-csp` or `SecurityMiddleware` headers configured
- [!] File uploads: `FileExtensionValidator` + size limit + stored outside MEDIA_ROOT accessible path

### Python — FastAPI
- [!] `Depends(get_current_user)` on every protected route
- [!] `Depends(require_role('admin'))` on admin-only routes
- [!] Pydantic schemas validate all request bodies — no raw `dict` access
- [!] Parameterized queries only — no f-string SQL
- [!] `slowapi` or similar rate limiting on auth endpoints
- [!] Passwords hashed with `passlib` (bcrypt/argon2) — not `hashlib`
- [!] `CORSMiddleware` with explicit `allow_origins` list
- [!] Global exception handler registered — never returns raw Python exception to client
- [!] `python-dotenv` or similar — secrets from env vars, not hardcoded

### React Native
- [!] Auth tokens stored in `react-native-keychain` (Keychain/Keystore) — NOT `AsyncStorage`
- [!] No sensitive data stored in `MMKV`, `SQLite`, or `AsyncStorage` unencrypted
- [!] Certificate pinning implemented for production API calls (`react-native-ssl-pinning` or OkHttp)
- [!] `__DEV__` guard on any debug-only code — never runs in release build
- [!] Release build has code obfuscation / ProGuard (Android) / bitcode (iOS) enabled
- [!] Deep link URLs validated before processing
- [!] No sensitive data in navigation params or Redux DevTools in production

### Electron (desktop) — only if a `BrowserWindow` / `ipcMain` / `webPreferences` exists
> Report ONLY against existing Electron config (there is a `BrowserWindow`/`webPreferences`/`ipcMain` to point at). Do NOT flag a non-Electron project for "missing" these.
- [!] 🔴 `nodeIntegration: true` in a renderer `webPreferences` → any XSS becomes full Node/RCE. Must be `false`.
- [!] 🔴 Renderer loads REMOTE content (`loadURL('http(s)://…')` to a non-local origin) while node integration / no sandbox — remote code gets Node access.
- [!] 🟡 `contextIsolation: false` (or missing on Electron <12) — preload and page share a context; must be `true`.
- [!] 🟡 `sandbox: false` set explicitly without a documented reason.
- [!] 🟡 `webSecurity: false` — disables same-origin policy.
- [!] 🟡 `allowRunningInsecureContent: true` — mixed content over HTTPS.
- [!] 🟡 `@electron/remote` / the legacy `remote` module enabled — grants renderer main-process power.
- [!] 🟡 `ipcMain.handle` / `ipcMain.on` handler that uses the payload without validating it (path, URL, SQL, shell) — untrusted renderer → main privilege escalation.
- [!] 🟡 `shell.openExternal(x)` / `shell.openPath(x)` with `x` that is user- or web-controlled and not scheme-validated (`file:`/`smb:`/custom protocols → command execution).
- [!] 🔵 `webviewTag: true` enabled but unused, or `<webview>` without `nodeintegration` disabled.
- [!] 🔵 No `setWindowOpenHandler` / `will-navigate` restriction — window can navigate/open arbitrary URLs.
- [!] 🔵 Missing a `Content-Security-Policy` for loaded local content.

### All Stacks — Common
- [!] Rate limiting on: login, register, password reset, OTP verification, email verification
- [!] Rate limit returns `429` with `Retry-After` header
- [!] All passwords hashed — never stored in plaintext or reversible encryption
- [!] Sessions/tokens expire — refresh token rotation implemented
- [!] Error responses to client: generic message only — no stack trace, DB errors, or file paths
- [!] All file uploads: type validated by content (magic bytes), size limited, random filename, stored outside webroot
- [!] Dependencies audited: `npm audit` / `pip audit` / `composer audit` — no known critical CVEs
