---
description: Lean Eloquent models — attributes, casts, relationships, accessors, scopes, events, mass assignment, and model ordering
globs: app/Models/**/*.php, database/factories/**/*.php
alwaysApply: false
---

# Eloquent Models

A model focuses on three things: data definition, relationships, and data access. Everything else — emails, PDFs, API calls, business workflows, presentation formatting — lives elsewhere.

## Model checklist

1. Configure with model attributes where Laravel 13 offers them (`#[Fillable]`/`#[Guarded]`, `#[Hidden]`, `#[Table]`, `#[UseEloquentBuilder]`, `#[CollectedBy]`, `#[UsePolicy]`, `#[ObservedBy]`, `#[UseFactory]`) instead of protected properties, when the project is on Laravel 13. Match the existing style in older projects.
2. Use the `casts()` method, not the `$casts` property. Cast every column more specific than a string/int: enums, `datetime`/`immutable_datetime`, `boolean`, `decimal:2`, `array`/`AsCollection`/`AsArrayObject`, `encrypted`, `hashed`, custom value-object casts.
3. Type every relationship return value (`BelongsTo`, `HasMany`, `BelongsToMany`, `MorphTo`, ...) and add generics docblocks when the project uses Larastan at a high level (`@return HasMany<OrderItem, $this>`).
4. Relationship methods are pure definitions — no runtime conditionals. Domain-specific constrained relationships are fine (`paidInvoices(): HasMany` → `$this->hasMany(Invoice::class)->whereNotNull('paid_at')`).
5. Use the nullsafe operator or `->withDefault()` for optional `BelongsTo` relationships.
6. Accessors (`Attribute::make(get: ...)`) only for values derived from the model's own attributes (`fullName`, `isPaid`). No queries, no business rules, no external calls in accessors.
7. When you need to filter, sort, or index a derived value, use a database generated column (`->virtualAs()` / `->storedAs()`) instead of an accessor.
8. Scopes use the `#[Scope]` attribute on a `protected` method, apply one constraint each, and are named as adjectives (`paid()`, `active()`, `forUser($user)`). No `scopeX()` methods in new code.
9. When a model has more than four or five scopes, move them to a custom query builder.
10. Model events (`booted()` closures) only for data integrity: generating UUIDs/slugs/defaults, maintaining denormalized columns. Observers (`#[ObservedBy]`) only for side effects you want to turn off in tests. Neither contains business logic; complex flows dispatch explicit domain events from Actions.
11. Pick one mass-assignment strategy per project — `#[Fillable([...])]` or `#[Guarded(['id'])]` — and keep it. Validation in Form Requests is the real defense; never pass `$request->all()` to `create()`/`update()`.
12. No validation, no presentation helpers (`statusBadgeColor()`), no `toArray()` overrides for APIs (use API Resources).
13. Extract cohesive groups of methods into Concerns (`app/Models/Concerns/HasSubscription.php`).
14. Use `Model::shouldBeStrict(! app()->isProduction())` (lazy loading, silently discarded attributes, missing attributes) in `AppServiceProvider::boot()`.

## Ordering convention inside a model

1. Class attributes (`#[Fillable]`, `#[UseEloquentBuilder]`, ...)
2. Traits (`use HasFactory, SoftDeletes;`)
3. Constants
4. Properties (only those without an attribute equivalent)
5. `casts()`
6. Relationships
7. Accessors / mutators
8. Scopes
9. Model events (`booted()`)
10. Other methods (small domain predicates like `isPaid()`, `canBeCancelled()`)

```php
#[Fillable(['user_id', 'status', 'total', 'placed_at'])]
#[UseEloquentBuilder(OrderBuilder::class)]
#[CollectedBy(OrderCollection::class)]
class Order extends Model
{
    use HasFactory, SoftDeletes;

    protected function casts(): array
    {
        return [
            'status' => OrderStatus::class,
            'total' => MoneyCast::class,
            'placed_at' => 'immutable_datetime',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function items(): HasMany
    {
        return $this->hasMany(OrderItem::class);
    }

    protected function isPaid(): Attribute
    {
        return Attribute::make(get: fn (): bool => $this->status === OrderStatus::Paid);
    }
}
```

## What does NOT belong in a model

Sending mail or notifications, HTTP calls, PDF/file generation, multi-model workflows, permission logic (use Policies), validation (Form Requests), formatting for display (View Models, API Resources, enum `label()`), and heavy query logic (custom query builders).

## Factories and model tests

- Every model has a factory with expressive states (`Order::factory()->paid()->for($user)->has(OrderItem::factory()->count(3), 'items')`).
- Test relationships, casts, accessors, and scopes at the data layer; use `make()` when the database is not needed.
