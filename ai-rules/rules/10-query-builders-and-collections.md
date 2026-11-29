---
description: Custom Eloquent query builders and custom collections, and where to filter data
globs: app/Builders/**/*.php, app/Collections/**/*.php, app/Models/**/*.php
alwaysApply: false
---

# Custom Query Builders and Collections

## Query builders

- Extract scopes into a custom builder (`app/Builders/OrderBuilder.php extends Builder`) once a model has more than four or five scopes. Two or three scopes stay on the model.
- Bind with `#[UseEloquentBuilder(OrderBuilder::class)]` on the model (override `newEloquentBuilder()` only on projects older than Laravel 12).
- Builder methods are real, typed methods: return `static`/`self` for chaining and add `@extends Builder<Order>` generics for static analysis.
- Name methods after domain concepts (`pending()`, `highValue()`, `placedBetween($from, $to)`), not SQL (`whereStatusIs()`).
- Compose convenience methods from existing ones (`needsAttention()` → `$this->pending()->olderThan(days: 2)`); avoid one method per column.
- Share patterns between builders with traits in `app/Builders/Concerns` (`HasActiveScope`, `Searchable`).
- Test builders against a real database and assert on the returned records, not on SQL strings.

```php
/** @extends Builder<Order> */
final class OrderBuilder extends Builder
{
    public function pending(): self
    {
        return $this->where('status', OrderStatus::Pending);
    }

    public function highValue(int $threshold = 100_000): self
    {
        return $this->where('total', '>=', $threshold);
    }
}
```

## Custom collections

- Create one when domain operations on sets of models are reused or complex (`totalRevenue()`, `groupByStatus()`, `averageOrderValue()`). The base `Collection` is enough for simple `sum`/`filter`/`map`.
- Bind with `#[CollectedBy(OrderCollection::class)]`; place in `app/Collections`; add `@extends Collection<int, Order>`.
- On paginators, call `$paginator->getCollection()` to reach custom methods.
- Test collection methods without the database using `Order::factory()->make()`.

## Where to filter

- Filter, sort, count, and aggregate in the database (builder) — never `->get()` then `->filter()` on large sets.
- Use collection methods only for in-memory work on data you already loaded.
- Do not duplicate the same rule in both the builder and the collection; if you must, name them identically and test both.
