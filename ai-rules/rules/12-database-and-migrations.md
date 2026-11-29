---
description: Database best practices — N+1 prevention, eager loading, indexing, migrations, query optimization, large datasets, and schema design
globs: database/migrations/**/*.php, database/seeders/**/*.php, app/Models/**/*.php, app/Builders/**/*.php, app/Actions/**/*.php
alwaysApply: false
---

# Database Best Practices

## N+1 queries

- Enable `Model::preventLazyLoading(! app()->isProduction())` (or `Model::shouldBeStrict(...)`) in `AppServiceProvider::boot()`.
- Eager load every relationship you access: `with(['items.product', 'user'])`, `load()` / `loadMissing()` after the fact.
- Use `withCount()`, `withSum()`, `withExists()` instead of loading relations to count them.
- Constrain and limit eager loads: `with(['posts' => fn ($query) => $query->latest()->limit(5)])`.
- API Resources use `whenLoaded()` / `whenCounted()`.

## Indexing

- Index columns used in `WHERE`, `JOIN`, `ORDER BY`, and `GROUP BY`. Foreign keys created with `foreignId()->constrained()` are indexed.
- Composite index column order follows the leftmost-prefix rule: equality columns first, then range/sort columns.
- Enforce uniqueness with unique indexes, not just validation — race conditions bypass validation.
- Do not over-index; every index slows writes. Index what you query.

## Migrations

- Descriptive names: `add_shipped_at_to_orders_table`, never `update_orders`.
- Never edit a migration that has run in a shared environment; write a new one.
- Decide a team policy for `down()`: implement it for local iteration, or go forward-only in production and fix forward.
- When modifying a column with `->change()`, restate every attribute you want to keep (nullable, default, comment, unsigned) — omitted attributes are dropped.
- Use foreign key constraints with explicit behavior: `->constrained()->cascadeOnDelete()` / `->nullOnDelete()` / `->restrictOnDelete()`.
- Keep data backfills for large tables out of schema migrations (queued job or command) to avoid long locks.

## Queries

- Select only needed columns: `select(['id', 'email'])`, `pluck()`, `value()`.
- Large datasets: `chunkById()` (safe while updating), `lazyById()`, `cursor()` for one-at-a-time streaming; never `all()`/`get()` on unbounded tables.
- Use database-level operations: `update()`, `delete()`, `increment()`, `upsert()` without loading models — remembering they bypass model events.
- Use subqueries (`addSelect([... => Model::select()->whereColumn()->latest()->limit(1)])`) and `exists()` instead of loading data to check it.
- Wrap related writes in `DB::transaction()`; use `lockForUpdate()` for read-modify-write races.
- Never interpolate user input into raw SQL; use bindings (`whereRaw('price > ?', [$price])`).

## Schema design

- Use precise column types: `decimal(10, 2)` or integer cents for money (never `float`), `boolean`, `date` vs `dateTime`, `uuid`/`ulid` when needed, string lengths that match the domain.
- Use enums in PHP, not database `ENUM` columns (store as `string`).
- JSON columns only for genuinely schema-less data; structured, queried data gets its own columns or table.
- Use generated columns (`->storedAs()`) for derived values you need to query or index.
- Timestamps named `{verb}_at`, booleans `is_*`/`has_*`, foreign keys `{model}_id`.
