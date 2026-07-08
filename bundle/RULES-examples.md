# RULES-examples.md — stack-specific code samples

Code examples for the rules in [`RULES-CODE-QUALITY.md`](RULES-CODE-QUALITY.md).
Covers: **PHP (Laravel/Symfony) · Python (Django/FastAPI/Flask) · Next.js · NestJS · React Native**.

Read this file only when you need a concrete code reference. The universal principles live in `RULES-CODE-QUALITY.md`.

---

## RULE 1 — No Duplicate Code (DRY)

**Principle**: Every piece of logic is defined in exactly one place.

### Required
- Search the codebase before creating any new function, class, or module
- When 2+ locations share the same logic → refactor into a shared module immediately
- DB queries → only in repository layer
- External API calls → only in service layer
- Validation logic → defined once, shared everywhere
- Constants and magic values → centralized constants file

### ✅ CORRECT

**NestJS**
```typescript
// src/pricing/pricing.service.ts — single source of truth
@Injectable()
export class PricingService {
  calculateDiscount(price: number, rate: number): number {
    return Math.round(price * (1 - rate));
  }
}
// Injected and reused everywhere — never re-implemented inline
```

**Next.js**
```typescript
// src/services/userService.ts
export const fetchUserById = (id: string) =>
  apiClient.get<User>(`/users/${id}`);

// Used in any page/component — never re-fetched inline
import { fetchUserById } from '@/services/userService';
```

**PHP (Laravel)**
```php
// app/Services/PricingService.php
class PricingService {
    public function calculateDiscount(int $price, float $rate): int {
        return (int) round($price * (1 - $rate));
    }
}
// Injected via DI container — never re-implemented in a controller
```

**Python (Django/FastAPI)**
```python
# services/pricing.py
from decimal import Decimal

def calculate_discount(price: Decimal, rate: float) -> Decimal:
    # subtract in Decimal — computing (1 - rate) in float first would bake in the
    # very imprecision RULE 2 forbids before Decimal() ever sees it.
    return price * (Decimal(1) - Decimal(str(rate)))

# Imported and reused everywhere
from services.pricing import calculate_discount
```

### ❌ WRONG
```typescript
// orders.service.ts
const discounted = price * 0.9;  // duplicate

// cart.service.ts
const discounted = price * 0.9;  // same logic again — forbidden
```

---

## RULE 2 — No Logic Errors

**Principle**: Handle every possible case — including unexpected ones.

### Required
- Guard against: `null`/`undefined`/`None`, empty arrays/lists, zero, negative, boundary values
- Every `if/else if/switch/match` must have a `default`/`else` branch
- Money → integers (cents) or Decimal — **never float**
- Dates → store UTC, convert to local only in the presentation layer
- Multiple DB writes → always wrap in a transaction
- Async → always awaited, always in correct order

### ✅ CORRECT — null/None guard

**NestJS / Next.js (TypeScript)**
```typescript
const name = user?.profile?.name ?? 'Anonymous';
const total = items?.reduce((sum, i) => sum + i.price, 0) ?? 0;
```

**PHP (Laravel)**
```php
$name = $user?->profile?->name ?? 'Anonymous';
$total = collect($items)->sum('price') ?? 0;
```

**Python (Django/FastAPI)**
```python
name = getattr(getattr(user, 'profile', None), 'name', None) or 'Anonymous'
total = sum(item.price for item in items) if items else 0
```

**React Native**
```typescript
const displayName = user?.displayName ?? 'Guest';
const cartTotal = cart?.items?.reduce((s, i) => s + i.price, 0) ?? 0;
```

### ✅ CORRECT — money (never float)

**NestJS / Next.js**
```typescript
// Store as cents (integer)
const priceInCents = 1999; // $19.99
const total = priceInCents * quantity; // safe integer math
```

**PHP**
```php
// Use integers (cents) or BCMath
$total = bcmul($price, $quantity, 2); // BCMath for precision
```

**Python**
```python
from decimal import Decimal
price = Decimal('19.99')
total = price * 3  # Exact: 59.97
```

### ❌ WRONG
```python
price = 19.99
total = price * 3  # → 59.97000000000001 ❌
```

### ✅ CORRECT — DB transaction

**NestJS (TypeORM)**
```typescript
await this.dataSource.transaction(async (manager) => {
  await manager.save(Order, order);
  await manager.save(Payment, payment);
  await manager.save(Inventory, updatedStock);
});
```

**Laravel**
```php
DB::transaction(function () use ($order, $payment) {
    $order->save();
    $payment->save();
    Inventory::decrement('stock', $order->quantity);
});
```

**Django**
```python
from django.db import transaction

with transaction.atomic():
    order.save()
    payment.save()
    Inventory.objects.filter(id=product_id).update(stock=F('stock') - quantity)
```

### ✅ CORRECT — Flutter: guard BuildContext across an async gap, dispose controllers

```dart
Future<void> _save() async {
  final ok = await api.save(_data);
  if (!mounted) return;                       // widget may be gone after the await
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(ok ? 'Saved' : 'Failed')));
}

@override
void dispose() {
  _controller.dispose();                      // release controllers/subscriptions
  _sub.cancel();
  super.dispose();
}
```

### ❌ WRONG
```dart
Future<void> _save() async {
  await api.save(_data);
  Navigator.of(context).pop();                // ❌ no `mounted` check → crash if disposed
}
// _controller / _sub never disposed → memory leak
double total = price * 1.1;                   // ❌ double for money — use int cents / Decimal
```

---

## RULE 3 — No Security Vulnerabilities

**Principle**: Never trust data from external sources.

### Required — none may be skipped
- **Secrets**: never hardcode — use `.env` and environment variables
- **SQL**: always use ORM or parameterized queries — never string concat
- **Input**: validate server-side on every endpoint — client-side is UX only
- **Auth**: verify permissions on every protected route/endpoint
- **Passwords**: `bcrypt`/`argon2` only — never `MD5`/`SHA1`
- **Errors**: never expose stack traces or internal messages to client
- **Rate limiting**: on login, register, OTP, password reset
- **CSRF**: on all state-changing requests
- **Headers**: CSP, HSTS, X-Frame-Options, X-Content-Type-Options
- **Mobile**: tokens in Keychain/Keystore — never AsyncStorage

### ✅ CORRECT — secrets

**All stacks**
```bash
# .env (never commit)
DATABASE_URL=postgres://...
JWT_SECRET=random-256-bit-string
STRIPE_SECRET_KEY=sk_live_...
```

```typescript
// NestJS — via ConfigService
const secret = this.configService.get<string>('JWT_SECRET');
```
```php
// Laravel
$secret = config('services.stripe.secret'); // reads from .env via config file
```
```python
# Django / FastAPI
import os
SECRET_KEY = os.environ['JWT_SECRET']
```

### ❌ WRONG
```typescript
const jwtSecret = 'my-super-secret'; // ❌ hardcoded
```
```php
$apiKey = "sk_live_abc123"; // ❌ hardcoded
```

### ✅ CORRECT — parameterized query / ORM

**NestJS (TypeORM)**
```typescript
// ✅ ORM — safe
const user = await this.userRepository.findOne({ where: { email } });

// ✅ Raw query — parameterized
const user = await this.dataSource.query(
  'SELECT * FROM users WHERE email = $1', [email]
);
```

**Laravel (Eloquent / Query Builder)**
```php
// ✅ Eloquent — safe
$user = User::where('email', $email)->first();

// ✅ Query Builder — parameterized
$user = DB::table('users')->where('email', $email)->first();
```

**Django ORM**
```python
# ✅ ORM — safe
user = User.objects.get(email=email)

# ✅ Raw query — parameterized
User.objects.raw('SELECT * FROM users WHERE email = %s', [email])
```

**FastAPI (SQLAlchemy)**
```python
# ✅ Parameterized
result = db.execute(text("SELECT * FROM users WHERE email = :email"), {"email": email})
```

### ❌ WRONG — SQL injection
```php
$user = DB::select("SELECT * FROM users WHERE email = '$email'"); // ❌
```
```python
cursor.execute(f"SELECT * FROM users WHERE email = '{email}'")    # ❌
```

### ✅ CORRECT — auth guard per stack

**NestJS**
```typescript
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('admin')
@Get('admin/users')
findAll() { ... }
```

**Laravel**
```php
Route::middleware(['auth:sanctum', 'role:admin'])->group(function () {
    Route::get('/admin/users', [UserController::class, 'index']);
});
```

**Next.js (App Router) — NextAuth v5 / Auth.js**
```typescript
// app/api/admin/users/route.ts
import { auth } from '@/auth';

export const GET = auth(async (req) => {
  if (!req.auth || req.auth.user.role !== 'admin') {
    return NextResponse.json({ error: 'Forbidden' }, { status: 403 });
  }
  // ...
});

// Or in a Server Component
const session = await auth();
if (!session) redirect('/login');
```

(NextAuth v4 used `getServerSession(authOptions)` — still works but new code should use the v5 `auth()` helper.)

**Django**
```python
@login_required
@permission_required('app.view_user', raise_exception=True)
def admin_users(request): ...
```

**FastAPI**
```python
@router.get("/admin/users")
async def get_users(current_user: User = Depends(require_admin)):
    ...
```

### ✅ CORRECT — error response (never leak internals)
```typescript
// NestJS — global exception filter
@Catch()
export class GlobalExceptionFilter implements ExceptionFilter {
  catch(exception: unknown, host: ArgumentsHost) {
    logger.error('Unhandled exception', { exception, requestId });
    response.status(500).json({
      success: false,
      error: { code: 'SERVER_ERROR', message: 'Something went wrong' },
    });
  }
}
```
```php
// Laravel — Handler.php
public function render($request, Throwable $e) {
    Log::error($e->getMessage(), ['trace' => $e->getTraceAsString()]);
    return response()->json([
        'success' => false,
        'error' => ['code' => 'SERVER_ERROR', 'message' => 'Something went wrong'],
    ], 500);
}
```

### ✅ CORRECT — React Native token storage
```typescript
// ✅ CORRECT — Keychain (react-native-keychain)
import * as Keychain from 'react-native-keychain';
await Keychain.setGenericPassword('token', accessToken);
const creds = await Keychain.getGenericPassword();

// Modern alternative — MMKV with encryption (faster than Keychain for non-secret data, encrypted)
import { MMKV } from 'react-native-mmkv';
const storage = new MMKV({ id: 'app-storage', encryptionKey: process.env.MMKV_KEY });
storage.set('user_pref', JSON.stringify(prefs));

// ❌ WRONG — AsyncStorage is NOT secure for tokens
await AsyncStorage.setItem('token', accessToken);
// ❌ WRONG — MMKV without encryptionKey is unencrypted
new MMKV().set('token', accessToken);
```

### ✅ CORRECT — Electron: locked-down BrowserWindow + validated IPC

```typescript
// main.ts
const win = new BrowserWindow({
  webPreferences: {
    nodeIntegration: false,        // renderer cannot touch Node
    contextIsolation: true,        // preload/page contexts separated
    sandbox: true,
    preload: path.join(__dirname, 'preload.js'),
  },
});
win.loadFile('index.html');                        // local content only
win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));

// preload.js — expose a MINIMAL, explicit API, never the raw ipcRenderer
contextBridge.exposeInMainWorld('api', {
  saveNote: (text: string) => ipcRenderer.invoke('note:save', text),
});

// main — validate every IPC payload before use
ipcMain.handle('note:save', (_e, text) => {
  if (typeof text !== 'string' || text.length > 10_000) throw new Error('bad input');
  return db.saveNote(text);
});
```

### ❌ WRONG
```typescript
const win = new BrowserWindow({
  webPreferences: {
    nodeIntegration: true,         // ❌ any XSS in the page becomes full RCE
    contextIsolation: false,       // ❌ no isolation
    webSecurity: false,            // ❌ same-origin policy disabled
  },
});
win.loadURL('https://example.com');              // ❌ remote content with Node access

ipcMain.handle('open', (_e, url) => shell.openExternal(url)); // ❌ unvalidated → file:/custom-protocol exec
```

---

## RULE 4 — Code Consistency

**Principle**: The entire codebase looks like it was written by one person.

### Naming Conventions per stack

| Stack | Variables/Functions | Classes | Constants | Files |
|-------|-------------------|---------|-----------|-------|
| NestJS / Next.js / React Native | `camelCase` | `PascalCase` | `UPPER_SNAKE_CASE` | `PascalCase.tsx` / `camelCase.ts` |
| PHP (Laravel) | `camelCase` | `PascalCase` | `UPPER_SNAKE_CASE` | `PascalCase.php` |
| Python (Django/FastAPI) | `snake_case` | `PascalCase` | `UPPER_SNAKE_CASE` | `snake_case.py` |
| Database (all stacks) | `snake_case` | `snake_case` | — | — |
| API endpoints (all stacks) | `kebab-case` | — | — | — |

### API Response Format — one format everywhere
```json
{
  "success": true,
  "data": {},
  "error": null,
  "request_id": "req_abc123",
  "meta": { "page": 1, "limit": 20, "total": 100 }
}
```
```json
{
  "success": false,
  "data": null,
  "error": {
    "code": "VALIDATION_001",
    "message": "Validation failed",
    "fields": [{ "field": "email", "message": "Email is required" }]
  },
  "request_id": "req_abc123"
}
```

### HTTP Status Codes

| Status | When |
|--------|------|
| 200 | Success (GET, PUT, PATCH) |
| 201 | Created (POST) |
| 204 | No content (DELETE) |
| 400 | Bad request |
| 401 | Unauthenticated |
| 403 | Forbidden |
| 404 | Not found |
| 409 | Conflict |
| 422 | Validation error |
| 429 | Rate limited |
| 500 | Server error |

### Folder Structure per stack

**NestJS**
```
src/
  modules/
    user/
      user.controller.ts     ← HTTP layer only
      user.service.ts        ← Business logic
      user.repository.ts     ← DB queries only
      user.entity.ts         ← TypeORM entity
      dto/                   ← Request/Response DTOs
      user.module.ts
  common/
    filters/                 ← Exception filters
    guards/                  ← Auth, roles guards
    interceptors/            ← Logging, transform
    decorators/              ← Custom decorators
    constants/               ← Error codes, enums
```

**Next.js (App Router)**
```
src/
  app/
    api/                     ← API routes (server)
    (routes)/                ← Page routes
  components/                ← Reusable UI components
  services/                  ← All API calls (client)
  hooks/                     ← Custom React hooks
  utils/                     ← Pure helpers
  constants/                 ← Config, enums
  types/                     ← TypeScript types
  lib/                       ← Server utilities (auth, db)
```

**React Native**
```
src/
  screens/                   ← Screen components
  components/                ← Reusable components
  navigation/                ← Stack/Tab navigators
  services/                  ← API calls
  hooks/                     ← Custom hooks
  utils/                     ← Helpers
  constants/                 ← Config, enums, theme
  store/                     ← State management (Redux/Zustand)
  types/                     ← TypeScript types
```

**PHP (Laravel)**
```
app/
  Http/
    Controllers/             ← HTTP layer only
    Requests/                ← Form Request validation
    Resources/               ← API response transformers
    Middleware/              ← Auth, rate limit
  Services/                  ← Business logic
  Repositories/              ← DB queries only
  Models/                    ← Eloquent models
  Exceptions/                ← Custom exception classes
  Constants/                 ← Error codes, enums
```

**Python (Django)**
```
apps/
  users/
    views.py                 ← HTTP layer only
    services.py              ← Business logic
    repositories.py          ← DB queries only
    models.py                ← Django models
    serializers.py           ← DRF serializers
    urls.py                  ← URL routing
core/
  exceptions.py              ← Custom exceptions
  constants.py               ← Error codes, enums
```

**Python (FastAPI)**
```
app/
  routers/                   ← Route definitions
  services/                  ← Business logic
  repositories/              ← DB queries
  models/                    ← SQLAlchemy models
  schemas/                   ← Pydantic schemas
  core/
    exceptions.py            ← Custom exceptions
    constants.py             ← Error codes, enums
    dependencies.py          ← FastAPI Depends
```

### Logging Format — always structured

**NestJS**
```typescript
this.logger.log({
  message: 'User login success',
  userId: user.id,
  requestId: req.id,
  timestamp: new Date().toISOString(),
});
```

**Laravel**
```php
Log::info('User login success', [
    'user_id' => $user->id,
    'request_id' => request()->header('X-Request-ID'),
    'timestamp' => now()->toISOString(),
]);
```

**Python**
```python
logger.info("User login success", extra={
    "user_id": user.id,
    "request_id": request_id,
    "timestamp": datetime.now(timezone.utc).isoformat(),
})
```

---

## RULE 5 — No Performance Issues

**Principle**: No fundamental bottlenecks.

### Required
- **N+1 queries**: forbidden — use eager loading / batch fetch
- **Pagination**: every list endpoint, default 20, max 100
- **Parallel async**: for independent operations
- **DB indexes**: on every column used in WHERE / JOIN / ORDER BY
- **Memory leaks**: clean up listeners, subscriptions, timers (React Native especially)

### ✅ CORRECT — eager loading / batch (no N+1)

**NestJS (TypeORM)**
```typescript
// ✅ Eager load relations
const orders = await this.orderRepository.find({
  relations: ['user', 'items', 'items.product'],
});

// ❌ N+1
const orders = await this.orderRepository.find();
for (const order of orders) {
  order.user = await this.userRepository.findOneBy({ id: order.userId }); // N queries!
}
```

**Laravel**
```php
// ✅ Eager load
$orders = Order::with(['user', 'items.product'])->paginate(20);

// ❌ N+1
$orders = Order::all();
foreach ($orders as $order) {
    $order->user; // N queries!
}
```

**Django**
```python
# ✅ select_related / prefetch_related
orders = Order.objects.select_related('user').prefetch_related('items__product').all()

# ❌ N+1
orders = Order.objects.all()
for order in orders:
    print(order.user.name)  # N queries!
```

**FastAPI**
```python
# ✅ joinedload
orders = db.query(Order).options(
    joinedload(Order.user),
    joinedload(Order.items).joinedload(OrderItem.product)
).all()
```

### ✅ CORRECT — React Native FlatList (virtualized)
```typescript
// ✅ Virtualized — only renders visible items
<FlatList
  data={products}
  keyExtractor={(item) => item.id}
  renderItem={({ item }) => <ProductCard product={item} />}
  initialNumToRender={10}
  maxToRenderPerBatch={10}
/>

// ❌ ScrollView with .map — renders ALL items at once
<ScrollView>
  {products.map(p => <ProductCard key={p.id} product={p} />)}
</ScrollView>
```

### ✅ CORRECT — Flutter: build only what's visible

```dart
// Lazy list — builds items on demand, not all at once
ListView.builder(
  itemCount: items.length,
  itemBuilder: (_, i) => const _Row(),          // const → skips needless rebuilds
);
```

### ❌ WRONG
```dart
ListView(
  children: items.map((i) => Row(children: [...])).toList(), // ❌ builds every item up front
);

@override
Widget build(BuildContext context) {
  final data = jsonDecode(hugeString);          // ❌ heavy work in build() — runs every frame
  return Text(data['name']);
}
```

---

## RULE 6 — Code Readability

**Principle**: Code must be self-explanatory.

### Hard limits

| Item | Limit |
|------|-------|
| Function/method length | 30 lines max |
| File/class length | 300 lines max |
| Nesting depth | 3 levels max |
| Function parameters | 3 max (use DTO/object if more needed) |
| Component size | 200 lines max |

### ✅ CORRECT — early return (all stacks)

**NestJS**
```typescript
async processOrder(orderId: string): Promise<Order> {
  const order = await this.orderRepository.findOneBy({ id: orderId });
  if (!order) throw new NotFoundException('Order not found');
  if (!order.isActive) throw new BadRequestException('Order is inactive');
  if (order.total <= 0) throw new UnprocessableEntityException('Invalid amount');
  return this.paymentService.charge(order);
}
```

**Laravel**
```php
public function processOrder(string $orderId): Order {
    $order = Order::findOrFail($orderId);
    throw_unless($order->is_active, new AppException('ORDER_INACTIVE', 400, 'Order is inactive'));
    throw_if($order->total <= 0, new AppException('INVALID_AMOUNT', 422, 'Invalid amount'));
    return $this->paymentService->charge($order);
}
```

**Django/FastAPI**
```python
def process_order(order_id: int) -> Order:
    order = get_object_or_404(Order, id=order_id)
    if not order.is_active:
        raise AppError("ORDER_INACTIVE", 400, "Order is inactive")
    if order.total <= 0:
        raise AppError("INVALID_AMOUNT", 422, "Invalid amount")
    return charge_payment(order)
```

### Comments — WHY not WHAT
```typescript
// Delay 500ms — CSS close animation runs before cleanup
setTimeout(() => cleanup(), 500);

// BCMath used instead of float to avoid precision errors in currency
$total = bcadd($price, $tax, 2);
```

---

## RULE 7 — No Dead Code

**Principle**: If code is not used, it does not exist in the codebase.

### Delete immediately (per stack)

**NestJS / Next.js / React Native (TypeScript)**
```typescript
import { something } from './utils'; // ❌ never used — delete
// const oldHelper = () => { ... }   // ❌ commented out — delete
console.log('debug', data);          // ❌ debug log — delete
```

**PHP (Laravel)**
```php
use App\Services\OldService; // ❌ never used — delete
// $result = $this->oldMethod(); // ❌ commented out — delete
dd($variable);               // ❌ debug dump — delete
var_dump($data);             // ❌ debug — delete
```

**Python (Django/FastAPI)**
```python
from services.old import OldService  # ❌ never used — delete
# result = old_function()            # ❌ commented out — delete
print(f"debug: {data}")              # ❌ debug print — delete
```

**React Native**
```typescript
import { OldComponent } from './components'; // ❌ never rendered — delete
// Old screen removed from navigation but file still exists — delete
```

### TODOs require a tracked issue
```typescript
// ❌ WRONG
// TODO: fix this later

// ✅ CORRECT
// TODO(GH-123): Add retry after caching layer is implemented
```

---

## RULE 8 — Robust Error Handling

**Principle**: Every failure point is handled — no silent crashes, no swallowed errors.

### ✅ CORRECT — custom error class per stack

**NestJS**
```typescript
// src/common/exceptions/app.exception.ts
export class AppException extends HttpException {
  constructor(
    public readonly code: string,
    status: number,
    message: string,
    public readonly fields?: ValidationField[],
  ) {
    super({ success: false, error: { code, message, fields: fields ?? [] } }, status);
  }
}

// Usage
throw new AppException('NOT_FOUND_001', 404, 'User not found');
throw new AppException('VALIDATION_001', 422, 'Validation failed', [
  { field: 'email', message: 'Email is required' },
]);
```

**Laravel**
```php
// app/Exceptions/AppException.php
class AppException extends Exception {
    public function __construct(
        public string $code,
        int $httpStatus,
        string $message,
        public array $fields = []
    ) {
        parent::__construct($message, $httpStatus);
    }

    public function render(): JsonResponse {
        return response()->json([
            'success' => false,
            'error' => [
                'code' => $this->code,
                'message' => $this->getMessage(),
                'fields' => $this->fields,
            ],
        ], $this->getCode());
    }
}

// Usage
throw new AppException('NOT_FOUND_001', 404, 'User not found');
```

**Django**
```python
# core/exceptions.py
class AppError(Exception):
    def __init__(self, code: str, http_status: int, message: str, fields=None):
        self.code = code
        self.http_status = http_status
        self.message = message
        self.fields = fields or []
        super().__init__(message)
```

**FastAPI** (Python 3.10+ type-hint syntax)
```python
# core/exceptions.py
from dataclasses import dataclass, field

@dataclass
class AppError(Exception):
    code: str
    status: int
    message: str
    fields: list[dict] = field(default_factory=list)

    def __post_init__(self):
        super().__init__(self.message)

# Register global handler in main.py (use lifespan for setup; @app.on_event is deprecated)
@app.exception_handler(AppError)
async def app_error_handler(request: Request, exc: AppError) -> JSONResponse:
    return JSONResponse(status_code=exc.status, content={
        "success": False,
        "error": {"code": exc.code, "message": exc.message, "fields": exc.fields},
    })
```

**React Native — global error boundary**
```typescript
// App.tsx
<ErrorBoundary fallback={<ErrorScreen />}>
  <NavigationContainer>
    <AppNavigator />
  </NavigationContainer>
</ErrorBoundary>
```

### ❌ WRONG — swallowed error
```typescript
try { await processPayment(order); } catch (e) { } // ❌ silent
```
```php
try { $this->process($order); } catch (\Exception $e) { } // ❌ silent
```
```python
try:
    process_order(order)
except Exception:
    pass  # ❌ silent
```

---

## RULE 9 — Testing Requirements

**Principle**: Code without tests is not finished.

### Required
- Unit tests: all business logic, services, utilities
- Integration/E2E tests: all API endpoints (success + error cases)
- Coverage: 80% minimum for critical modules
- Mock all external dependencies: DB, APIs, email, queues, storage
- Tests fully independent — no shared state

### Test naming per stack

**NestJS (Jest)**
```typescript
describe('UserService.createUser', () => {
  it('should create user successfully with valid data', async () => { ... });
  it('should throw CONFLICT_001 when email already exists', async () => { ... });
  it('should hash password before saving', async () => { ... });
});
```

**Laravel (PHPUnit / Pest)**
```php
it('creates user successfully with valid data', function () { ... });
it('throws conflict exception when email already exists', function () { ... });
it('hashes password before saving to database', function () { ... });
```

**Django (pytest-django)**
```python
def test_create_user_success_with_valid_data(): ...
def test_create_user_raises_conflict_when_email_exists(): ...
def test_create_user_hashes_password_before_saving(): ...
```

**FastAPI (pytest)**
```python
def test_post_users_returns_201_with_valid_payload(): ...
def test_post_users_returns_409_when_email_exists(): ...
```

**React Native (Jest + Testing Library)**
```typescript
it('renders login screen correctly', () => { ... });
it('shows error message when login fails', async () => { ... });
it('navigates to home on successful login', async () => { ... });
```

---

## RULE 10 — Accessibility (a11y)

**Principle**: UI usable by everyone — applies to Next.js and React Native.

### Next.js / Web
- Semantic HTML: `<button>`, `<a>`, `<nav>`, `<main>`, `<label>`
- Every `<img>` has `alt`; every `<input>` has `<label>`
- Color contrast: 4.5:1 normal, 3:1 large text (WCAG AA)
- Keyboard navigable (Tab, Enter, Escape, Arrow keys)
- One `<h1>` per page, headings in correct order

### React Native
```typescript
// ✅ CORRECT — accessibility props
<TouchableOpacity
  accessible={true}
  accessibilityLabel="Close dialog"
  accessibilityRole="button"
  onPress={handleClose}
>
  <Text>✕</Text>
</TouchableOpacity>

// ✅ Image with description
<Image source={logo} accessibilityLabel="Company logo" />

// Touch target minimum 44×44px
<TouchableOpacity style={{ minWidth: 44, minHeight: 44 }} />
```

---

## RULE 11 — Environment & Deployment Safety

**Principle**: Never test on production. Never ship without a staging gate.

### Required
- All secrets differ between staging and production — never share credentials
- `.env.example` kept up to date with every variable the app requires
- `.env` never committed to version control — confirmed in `.gitignore`
- `APP_DEBUG` / `DEBUG` = `false` in production at all times
- Database migrations tested on staging before running on production
- No direct DB access or manual queries on production without a backup
- Rollback plan documented before every production deploy
- Health check endpoint (`/health`) exists and returns 200 when app is healthy

### ✅ CORRECT
```bash
# .gitignore — must include
.env
.env.local
.env.production

# .env.example — always up to date, no real values
DATABASE_URL=
JWT_SECRET=
STRIPE_SECRET_KEY=
REDIS_URL=
```

### ❌ WRONG
```bash
APP_DEBUG=true   # ❌ in production — exposes stack traces
```
```typescript
const db = new DB('postgres://admin:password@prod-server/db'); // ❌ hardcoded prod credentials
```

---


## RULE 12 — Observability

### ✅ CORRECT — structured logging with context

**NestJS**
```typescript
// src/common/logger/logger.service.ts
import { Logger } from '@nestjs/common';

this.logger.log({
  message: 'order.placed',
  level: 'info',
  request_id: req.id,
  user_id: req.user?.id,
  trace_id: req.headers['x-trace-id'],
  order_id: order.id,
  amount_cents: order.totalCents,
});
```

**Next.js (server)**
```typescript
// lib/logger.ts — pino with context
import pino from 'pino';
export const logger = pino({ level: process.env.LOG_LEVEL ?? 'info' });

// Usage in route handler
logger.info({
  event: 'user.login',
  user_id: session.user.id,
  request_id: requestId,
  trace_id: traceparent,
}, 'login success');
```

**PHP (Laravel)**
```php
Log::info('order.placed', [
    'request_id' => request()->header('X-Request-ID'),
    'user_id' => auth()->id(),
    'trace_id' => request()->header('Traceparent'),
    'order_id' => $order->id,
    'amount_cents' => $order->total_cents,
]);
```

**Python (Django/FastAPI)**
```python
import logging, json
logger = logging.getLogger(__name__)

logger.info(json.dumps({
    "event": "order.placed",
    "request_id": request_id,
    "user_id": user.id,
    "trace_id": trace_id,
    "order_id": order.id,
    "amount_cents": order.amount_cents,
}))
```

### ❌ WRONG — unstructured + no context
```typescript
console.log('Order placed: ' + orderId);  // ❌ no JSON, no context, will not parse in log aggregator
```
```python
print(f"order placed for {order.id}")  # ❌ print statement, no log level, no context
```

### ✅ CORRECT — error tracking SDK init

**NestJS**
```typescript
// main.ts
import * as Sentry from '@sentry/node';
Sentry.init({
  dsn: process.env.SENTRY_DSN,
  environment: process.env.NODE_ENV,
  tracesSampleRate: 0.1,
});
app.use(Sentry.Handlers.errorHandler());
```

**Laravel**
```php
// config/sentry.php — bootstrapped via composer require sentry/sentry-laravel
return [
    'dsn' => env('SENTRY_LARAVEL_DSN'),
    'environment' => env('APP_ENV'),
    'traces_sample_rate' => 0.1,
];
```

**FastAPI**
```python
import sentry_sdk
sentry_sdk.init(
    dsn=os.environ["SENTRY_DSN"],
    environment=os.environ.get("ENV", "development"),
    traces_sample_rate=0.1,
)
```

### ✅ CORRECT — health & readiness endpoints

**NestJS**
```typescript
// /health returns 200 if app started; /ready returns 200 only if DB+cache reachable
@Get('/health')
health() { return { ok: true }; }

@Get('/ready')
async ready() {
  await this.db.query('SELECT 1');
  await this.cache.ping();
  return { ok: true };
}
```

**Django**
```python
# urls.py
urlpatterns = [
    path('health', lambda r: HttpResponse('ok')),
    path('ready', readiness_check),  # checks DB + cache
]
```

### ✅ CORRECT — outbound call observability
```typescript
const start = Date.now();
try {
  const res = await httpClient.post(url, body, { timeout: 5000 });
  logger.info({ event: 'http.outbound', url, status: res.status, ms: Date.now() - start });
  return res;
} catch (err) {
  logger.error({ event: 'http.outbound.failed', url, ms: Date.now() - start, err: err.message });
  throw err;
}
```

### ❌ WRONG — fire and forget, no timing, no error log
```typescript
await fetch(url);  // ❌ no timeout, no log on success/failure, no duration
```

---

## Notes on stack versions assumed

- **Laravel 11** — Sanctum is default, `bootstrap/app.php` replaces `app/Http/Kernel.php`, attribute-based routing optional
- **Next.js 15 / NextAuth v5 (Auth.js)** — `auth()` helper replaces `getServerSession(authOptions)`; Server Actions for mutations preferred over API routes for simple CRUD
- **NestJS 10+** — `app.use(helmet())` is fine; for Fastify adapter use `@fastify/helmet`
- **FastAPI 0.110+** — `lifespan` context manager replaces deprecated `@app.on_event`; Pydantic v2 (`BaseModel.model_validate(...)`) replaces v1 (`parse_obj`)
- **Django 5+** — async views first-class; `with connection.cursor() as c: c.execute(...)` (or `Model.objects.raw()`) for ad-hoc raw queries
- **React Native 0.74+** — New Architecture (Fabric + TurboModules) opt-in; `react-native-keychain` 9+ for hardware-backed; MMKV with `encryptionKey` for non-token data
- **Python 3.10+** — use union `int | str` instead of `Union[int, str]`, list `list[int]` instead of `List[int]`

If your project uses older versions, the examples still compile but newer idioms are preferred for new code.
