---
description: Form Requests for validation and request authorization, and Data Transfer Objects for typed data crossing layers
globs: app/Http/Requests/**/*.php, app/DataTransferObjects/**/*.php, app/Data/**/*.php, app/Rules/**/*.php
alwaysApply: false
---

# Form Requests, Validation, and DTOs

## Form Requests

- One Form Request per controller method that validates: `StoreOrderRequest`, `UpdateOrderRequest`. Keep tiny, obvious validation inline only if the team agreed on that rule.
- Rules use array syntax: `['required', 'string', 'max:255']`, never `'required|string|max:255'`.
- Use `Rule::enum(OrderStatus::class)`, `Rule::in()`, `Rule::unique()->ignore($model)`, `Rule::exists()` instead of hand-maintained lists.
- `authorize()`: simple checks only; for model authorization delegate to the Policy (`return $this->user()->can('update', $this->route('order'));`) or return `true` and authorize in the controller. Omit `authorize()` entirely when there is nothing to check.
- `prepareForValidation()` to normalize input (slugs, trimming, defaults).
- `passedValidation()` to post-process validated data (e.g. parse a comma string into an array).
- `after()` for cross-field or database-backed checks (stock availability) — return invokable rules/closures.
- Conditional rules: `required_if`, `exclude_if`, `Rule::requiredIf()`, `Rule::when()`, `sometimes`.
- `messages()` / `attributes()` for user-facing wording.
- Share rules between Store and Update with `Has*Rules` traits in `app/Http/Requests/Concerns`, not with `if ($this->isMethod('PUT'))` conditionals.
- Reusable custom rules are invokable `ValidationRule` classes in `app/Rules/`.
- Always read input via `$request->validated()` / `$request->safe()`, never `$request->all()` for writes.
- Bridge to the domain with a `toDto()` method that returns a typed DTO:

```php
public function toDto(): PlaceOrderData
{
    return new PlaceOrderData(
        userId: $this->user()->id,
        shippingAddressId: (int) $this->validated('shipping_address_id'),
        items: collect($this->validated('items'))->map(fn (array $item): OrderItemData => OrderItemData::fromArray($item)),
    );
}
```

- Test validation through HTTP feature tests with Pest datasets (one labeled dataset entry per rule).

## DTOs

- A DTO carries typed data across a boundary (HTTP → Action, service → service, job/event payloads). Do not create DTOs for everything — only where data crosses layers.
- Plain DTOs are `readonly` classes with promoted, typed constructor properties. Use named arguments when constructing.
- Name them `{UseCase}Data` (`PlaceOrderData`), one per use case — not one per model.
- Type everything: nullable with `?`, enums as enums, collections as `Collection` with a `@param Collection<int, OrderItemData>` docblock.
- Nest DTOs for nested data; do not flatten.
- Named static constructors for each source: `fromRequest()`, `fromModel()`, `fromArray()`, `fromStripe()`.
- `new` is correct for DTOs; they are data, not services.
- Use `spatie/laravel-data` when you need transformation, serialization, TypeScript generation, or nested casting. Even then, keep validation in Form Requests rather than data-object attributes unless the project already does otherwise.
- DTOs contain no business logic and no database queries. To "change" a value, return a new instance from a `with*()` method on the DTO (PHP 8.5: `return clone($this, ['couponCode' => $code]);`).

```php
namespace App\DataTransferObjects;

final readonly class PlaceOrderData
{
    /** @param Collection<int, OrderItemData> $items */
    public function __construct(
        public int $userId,
        public int $shippingAddressId,
        public Collection $items,
        public ?string $couponCode = null,
    ) {}
}
```
