---
description: Type safety with backed enums, immutable value objects with custom casts, and the State Pattern for lifecycles
globs: app/Enums/**/*.php, app/Support/ValueObjects/**/*.php, app/Support/Casts/**/*.php, app/States/**/*.php, app/Models/**/*.php
alwaysApply: false
---

# Enums, Value Objects, and States

Strings are the most dangerous type in an application. Replace magic strings and loose primitives with types.

## Backed enums

- Any column or option with a fixed set of values is a backed enum in `app/Enums` — statuses, types, roles, currencies. No class-constant lists.
- Singular PascalCase name, PascalCase cases: `OrderStatus::Shipped`.
- Put display and simple behavior on the enum: `label()`, `color()`, `icon()`, `isFinal()`.
- Use `match` (exhaustive, no `default` arm where practical) so adding a case surfaces every place that must handle it. Never `switch` on strings.
- Cast enum columns in `casts()`, validate with `Rule::enum(OrderStatus::class)` (optionally `->only()`/`->except()`), and compare instances (`$order->status === OrderStatus::Paid`), never raw strings.
- Enums may implement interfaces (`HasLabel`) for shared UI contracts.
- Enums can carry simple transition rules (`canTransitionTo(self $next): bool`) — start here before reaching for state classes.

```php
enum OrderStatus: string
{
    case Pending = 'pending';
    case Paid = 'paid';
    case Shipped = 'shipped';
    case Cancelled = 'cancelled';

    public function label(): string
    {
        return match ($this) {
            self::Pending => 'Awaiting payment',
            self::Paid => 'Paid',
            self::Shipped => 'Shipped',
            self::Cancelled => 'Cancelled',
        };
    }

    public function canTransitionTo(self $next): bool
    {
        return in_array($next, match ($this) {
            self::Pending => [self::Paid, self::Cancelled],
            self::Paid => [self::Shipped, self::Cancelled],
            self::Shipped, self::Cancelled => [],
        }, true);
    }
}
```

## Value objects

- Model domain concepts with rules as immutable `final readonly` classes in `app/Support/ValueObjects`: `Money`, `Address`, `DateRange`, `EmailAddress`, `Percentage`.
- Validate invariants in the constructor (throw on negative money, mismatched currencies, end before start).
- Every operation returns a new instance (`$price->add($tax)`); no setters.
- Provide `equals()` and formatting methods (`format()`), not framework-coupled logic.
- Persist with a custom cast (`app/Support/Casts/MoneyCast.php` implementing `CastsAttributes`) or `Castable` on the value object, so the database stores primitives and the app works with objects.
- Store money as integer minor units (cents) or `decimal`; never `float`.

## The State Pattern

Use the simplest tool that fits:

| Need | Tool |
|---|---|
| Fixed set of values, no rules | Enum |
| Values with allowed transitions and simple behavior | Enum with `canTransitionTo()` and behavior methods |
| Transitions with side effects, enforced transitions, state-specific behavior that grows | State classes (`spatie/laravel-model-states`) |

When using `spatie/laravel-model-states`:

- Abstract base state per model (`app/States/Order/OrderState.php`) with `config()` declaring the default state and every allowed transition in one place.
- One small class per state; behavior methods default to `false` on the base and are overridden only where they apply (`canBeEdited()`, `canBeCancelled()`).
- Side effects (emails, timestamps, events) live in Transition classes (`app/States/Order/Transitions/CancelOrderTransition.php`), not controllers.
- Transition with `$order->status->transitionTo(Shipped::class)`; invalid transitions throw `CouldNotPerformTransition`.
- Query with `whereState('status', Shipped::class)`.
- Test valid transitions, invalid transitions (expect exception), side effects, and behavior methods (Pest datasets work well).
