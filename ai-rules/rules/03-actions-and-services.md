---
description: Actions for business operations, Services for reusable capabilities, Concerns, Support, and application structure
globs: app/Actions/**/*.php, app/Services/**/*.php, app/Support/**/*.php, app/Models/Concerns/**/*.php, app/helpers.php
alwaysApply: false
---

# Actions, Services, and Application Structure

## Actions — what the application *does*

- One class, one business operation, one public method: `execute()`.
- Name: verb + noun + `Action` — `PlaceOrderAction`, `PublishPostAction`, `CheckoutCartAction`.
- Location: `app/Actions/{Domain}/` (`app/Actions/Order/CancelOrderAction.php`).
- Input: a DTO or typed parameters. Never accept `Request`/`FormRequest`.
- Output: a domain object (model, DTO, value object) or `void`. Never return an HTTP response, redirect, view, or flash message.
- Wrap multi-record writes in `DB::transaction()`. Keep external API calls and job dispatches out of the transaction, or dispatch with `->afterCommit()`.
- Side effects (emails, notifications, syncs) go through events/listeners or queued jobs, not inline.
- Compose: inject smaller Actions and Services into larger Actions via the constructor.
- Actions are context-agnostic: callable from controllers, commands, jobs, listeners, and tests.
- Do not create an Action that only wraps a single Eloquent call.

```php
namespace App\Actions\Order;

final class PlaceOrderAction
{
    public function __construct(
        private readonly TaxCalculator $taxCalculator,
    ) {}

    public function execute(PlaceOrderData $data): Order
    {
        $order = DB::transaction(function () use ($data): Order {
            $order = Order::create([
                'user_id' => $data->userId,
                'shipping_address_id' => $data->shippingAddressId,
                'tax' => $this->taxCalculator->forItems($data->items),
            ]);

            $order->items()->createMany($data->items->map->toArray());

            return $order;
        });

        OrderPlaced::dispatch($order);

        return $order;
    }
}
```

## Services — what the application *uses*

- Stateless classes providing a reusable capability: calculations, formatters, third-party API wrappers. They may have several methods.
- Name the capability specifically: `TaxCalculator`, `StripeGateway`, `ShippingClient`. Whether to add a `Service` suffix is a team decision — be consistent.
- Anti-patterns: a God `UserService`/`OrderService` that does everything; a controller that only forwards to a bloated service; a catch-all `HelperService`.
- Wrap third-party APIs behind a Service that returns your own DTOs/value objects, not raw response arrays. Use Laravel's `Http` client (with `Http::fake()` in tests) unless an official SDK is clearly better.
- Read credentials from `config()`, never `env()`.
- Add an interface only when there are multiple implementations (e.g. payment gateways) or a real need to swap; bind it in a service provider.
- Services never call Actions.
- An `app/Services` folder is optional; group by capability (`app/Services/Payment/StripeGateway.php`).

## Concerns and Support

- Model-specific traits live in `app/Models/Concerns/` and describe a capability (`HasSubscription`, `Searchable`). One responsibility per trait — if you need "and" to describe it, split it.
- Cross-cutting generic traits (`HasUuid`, `Sluggable`) live in `app/Support/Traits/`.
- `app/Support/` holds infrastructure: casts (`Support/Casts`), value objects (`Support/ValueObjects`), generic traits. No business logic. Validation rules go in `app/Rules/`.
- Global helpers go in a small `app/helpers.php` autoloaded via `composer.json` `autoload.files`; guard with `if (! function_exists(...))`. Promote a helper to a class when it grows.

## Structure

```
app/
├── Actions/{Domain}/        business operations
├── Builders/                custom Eloquent builders
├── Collections/             custom Eloquent collections
├── DataTransferObjects/     DTOs
├── Enums/
├── Http/Controllers|Requests|Resources|Middleware
├── Jobs/{Domain}/
├── Models/ (+ Concerns/)
├── Policies/
├── Services/{Capability}/
├── States/{Model}/ (+ Transitions/)
├── Support/Casts|Traits|ValueObjects
└── ViewModels/
```

- Do not create this whole structure up front. Introduce each folder when the first real class needs it.
- Very large, multi-team applications may switch to domain-first folders (`app/Domain/Billing/{Actions,Models,Services}`). Follow whatever the project already uses.

## Pipelines (multi-step Actions)

- Use `Illuminate\Support\Facades\Pipeline` when an operation has many ordered, independent steps (checkout, onboarding, dynamic query filters). For two or three steps, sequential method calls are simpler.
- One step, one responsibility; each step is a class with `handle($passable, Closure $next)` and constructor-injected dependencies.
- Carry state in a dedicated passable object, not loose arrays.
- Wrap database-modifying pipelines in `DB::transaction()`; keep external API calls outside it.
- Filter pipes must allowlist user input before passing it to `orderBy()`/`where()`.
- Test each step in isolation with a prepared passable and a no-op `$next`.
- PHP 8.5's pipe operator (`|>`) is for simple value transformations with single-argument callables, not a replacement for Laravel pipelines.
