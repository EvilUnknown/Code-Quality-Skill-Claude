# Migrations — schema, data, deploy-safety

> Reference for `/audit-rescan` (diff) and `/audit fix`. Load it ONLY when a trigger below matches the diff. It is **not** a category scan, is **not** used by `/audit all`, and writes no `findings/migrations.md`: findings go under `logic` (schema, data) or `staging` (deploy-safety). A pre-existing broken migration outside the diff is only reported by a category scan.

## Parity gate — read first

Migrations are a **parity** convention, not a feature to propose (Bug rule in `SKILL.md`).

| Project state | Verdict |
|---|---|
| Project already has a migration tool/dir (see table) and the diff changes schema without one | 🟡 HIGH finding — missing migration |
| Project has NO migration tool/dir at all | ✅ NOT a finding — introducing migrations is *extend* |
| A migration in the diff is itself broken (checks below) | ✅ finding — severity per the checks |

## Trigger — does the diff change schema, seed data or a data shape?

Match the changed files against the project's **own** stack. Only the rows whose tool the project already uses apply. A change counts only if it alters **fields / columns / types / nullability / defaults / constraints / indexes / relations / enum members** — editing a model's methods, accessors, validation messages or comments is NOT a trigger.

| Stack | Schema source (a field-level change here triggers) | Migration location (must change too) |
|---|---|---|
| Prisma | `schema.prisma` | `prisma/migrations/*/migration.sql` |
| Django | `models.py` — field definitions, `Meta` (`unique_together`, `indexes`, `constraints`) | `*/migrations/NNNN_*.py` |
| Alembic / SQLAlchemy | classes with `Column(...)` / `mapped_column(...)` / `__table_args__` | `alembic/versions/*.py` |
| Rails | `db/schema.rb`, `db/structure.sql` (columns are not declared in models) | `db/migrate/*.rb` |
| Laravel | none in models — a new `$fillable`/`$casts` entry only *hints* at a new column; the schema is the migration | `database/migrations/*.php` |
| TypeORM / Sequelize / Knex | `@Column` / `@Entity` / `define(...)` / schema builder calls | `migrations/*` |
| Drizzle | `schema.ts` | `drizzle/*.sql` |
| Flyway / Liquibase | — (the migration files are the source) | `db/migration/V*__*.sql`, changelog |
| Raw SQL | any `.sql` with `CREATE/ALTER/DROP` outside the migration dir | project's migration dir |
| Seed / reference data | `seeds/`, `seed.*`, role/permission/enum constants | seed script or data migration |

No match → skip this file entirely.

## Checks — only on what the diff adds or changes

**Output contract — follow exactly.** Use the severity written in the table for the check that matched; never re-grade it. Use **`category: "logic"`** for the schema and data checks and **`category: "staging"`** for the deploy-safety checks — no other category name (there is no `migrations` category; an invented one is dropped by the gate's reports). Put the check name in `description`. (MEDIUM does not block the Stop gate by default — it is saved to `escaped-issues.json` — but it is still a finding.)

### 1. Schema migration

| Check | Severity |
|---|---|
| Migration exists for every schema change in the diff (parity gate above) | 🟡 HIGH if missing |
| A migration already applied (present on the base branch / recorded as applied) is **edited** instead of a new one added | 🔴 CRITICAL |
| Model/ORM and migration disagree (column name, type, nullability, default) | 🟡 HIGH |
| **Reversibility:** a migration must have a way back — `down()` / reverse / `revert` — **or** state explicitly that it is irreversible (comment or a deliberate `raise`/`throw` in `down`). Missing, or an **empty** `down` with no such statement | 🔵 MEDIUM |
| New column used in `WHERE`/`JOIN`/`ORDER BY` has no index (cross-check the performance rule) | 🔵 MEDIUM |

### 2. Data migration — invisible to a schema diff

| Check | Severity |
|---|---|
| Code now writes or expects a new value/format/enum member but no backfill converts existing rows | 🟡 HIGH |
| New role / permission / config row referenced in code but not seeded | 🟡 HIGH |
| Backfill over a large table runs as one statement/transaction instead of batches | 🔵 MEDIUM |
| Backfill is not idempotent (re-run corrupts or duplicates) | 🔵 MEDIUM |

### 3. Deploy-safety — old and new code run side by side during a rollout

| Check | Severity |
|---|---|
| **Drop/rename** of a column or table that code in the repo still references | 🔴 CRITICAL |
| **Drop/rename** in the same release that stops using it (no expand → migrate → contract across releases) | 🟡 HIGH |
| **`NOT NULL` / `UNIQUE` / FK** added to a table that already has rows, with no prior cleanup or default | 🟡 HIGH |
| **Type narrowing** (`varchar(100)`→`50`, `bigint`→`int`) without a data check; widening (`int`→`bigint`) is fine | 🟡 HIGH |
| Long lock: `ALTER TABLE` / index build on a large table without the engine's online option (`CREATE INDEX CONCURRENTLY`, `ALGORITHM=INPLACE`, …) | 🔵 MEDIUM |

"Tested on staging first" (RULES-CODE-QUALITY) is **advisory**: it cannot be verified from a diff, so it is never a finding.

## What this skill never does (rescan, fix, fix-all)

- ⛔ Never **run** a migration (`migrate`, `db push`, `alembic upgrade`, `rake db:migrate`, `artisan migrate`, `prisma migrate deploy`) against any real database.
- ⛔ Never read `DATABASE_URL` / `.env` DB credentials or open a DB connection — the rescan runs headless with permissions skipped.
- Creating the migration **file** is allowed when the fix requires it; applying it is always the human's call.
- `/audit fix` (a human is present) may write any migration file the fix needs. `/audit-fix-all` (unattended) writes **only plain additive** ones — new nullable column, new table, new index — and marks everything else `⚠️ [?]`.

## Dynamic / data-driven schemas

If the schema lives in the database (EAV, CMS fields, per-tenant schemas, config tables), the diff alone cannot prove correctness. Review only what the code shows (queries, validators, tenant bootstrap) and, where the fix depends on live schema state, mark the item `[?]` (needs decision) instead of guessing.
