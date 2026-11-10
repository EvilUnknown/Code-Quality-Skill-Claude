# Migrations — schema, data, deploy-safety

> Reference for `/audit-rescan` (diff) and `/audit fix`. Load it ONLY when a trigger below matches the diff — it is not a category scan and writes no `findings/migrations.md`; findings go under `logic` (or `staging` for deploy-safety).

## Parity gate — read first

Migrations are a **parity** convention, not a feature to propose (Bug rule in `SKILL.md`).

| Project state | Verdict |
|---|---|
| Project already has a migration tool/dir (see table) and the diff changes schema without one | 🟡 HIGH finding — missing migration |
| Project has NO migration tool/dir at all | ✅ NOT a finding — introducing migrations is *extend* |
| A migration in the diff is itself broken (checks below) | ✅ finding — existing artifact is wrong |

## Trigger — does the diff touch schema, seed data or a data shape?

Match the changed files against the project's **own** stack. Only the rows whose tool the project already uses apply.

| Stack | Schema source (changed → trigger) | Migration location (must change too) |
|---|---|---|
| Prisma | `schema.prisma` | `prisma/migrations/*/migration.sql` |
| Django | `models.py` | `*/migrations/NNNN_*.py` |
| Alembic / SQLAlchemy | model classes | `alembic/versions/*.py` |
| Rails | `app/models` (columns), `db/schema.rb` | `db/migrate/*.rb` |
| Laravel | `app/Models`, `$fillable`/casts on new columns | `database/migrations/*.php` |
| TypeORM / Sequelize / Knex | entity / model files | `migrations/*` |
| Drizzle | `schema.ts` | `drizzle/*.sql` |
| Flyway / Liquibase | — | `db/migration/V*__*.sql`, changelog |
| Raw SQL | any `.sql` with `CREATE/ALTER/DROP` | project's migration dir |
| Seed / reference data | `seeds/`, `seed.*`, role/permission/enum constants | seed script or data migration |

No match → skip this file entirely.

## Checks — only on what the diff adds or changes

### 1. Schema migration
- Migration exists for every schema change in the diff (parity gate above).
- Has a way back: `down()` / reverse / documented irreversible. An **empty** `down` is a finding.
- A migration already applied (present in the base branch / has a `.applied` record) is **edited** instead of a new one added → 🔴 immutable-history violation.
- Model/ORM and migration agree (column name, type, nullability, default).
- New column used in `WHERE`/`JOIN`/`ORDER BY` has an index (existing performance rule, cross-check).

### 2. Data migration — invisible to a schema diff
- Code now writes or expects a new value/format/enum member but no backfill converts existing rows.
- New role / permission / config row referenced in code but not seeded.
- Backfill over a large table runs as one statement/transaction instead of batches.
- Backfill is not idempotent (re-run corrupts or duplicates).

### 3. Deploy-safety — old and new code run side by side during a rollout
- **Rename/drop** column or table in the same release that stops using it → must be expand → migrate → contract across releases.
- **`NOT NULL` / `UNIQUE` / FK** added to a table that already has rows without a prior cleanup/default → can fail or lock.
- **Type change / narrowing** (`int`→`bigint` is safe-ish, `varchar(100)`→`50` truncates) without a plan.
- Long lock: `ALTER TABLE` on a large table without the engine's online/concurrent option (`CREATE INDEX CONCURRENTLY`, `ALGORITHM=INPLACE`, …).

## What this skill never does (rescan, fix, fix-all)

- ⛔ Never **run** a migration (`migrate`, `db push`, `alembic upgrade`, `rake db:migrate`, `artisan migrate`, `prisma migrate deploy`) against any real database.
- ⛔ Never read `DATABASE_URL` / `.env` DB credentials or open a DB connection — the rescan runs headless with permissions skipped.
- Creating the migration **file** is allowed when the fix requires it; applying it is always the human's call.

## Dynamic / data-driven schemas

If the schema lives in the database (EAV, CMS fields, per-tenant schemas, config tables), the diff alone cannot prove correctness. Review only what the code shows (queries, validators, tenant bootstrap) and, where the fix depends on live schema state, mark the item `[?]` (needs decision) instead of guessing.
