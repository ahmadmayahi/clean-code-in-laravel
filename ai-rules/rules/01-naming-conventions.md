---
description: Laravel naming conventions for models, controllers, methods, variables, database, routes, views, events, jobs, enums, traits, scopes, and components
globs: app/**/*.php, routes/**/*.php, database/**/*.php, resources/views/**/*.blade.php, config/**/*.php, lang/**/*
alwaysApply: false
---

# Naming Conventions

When in doubt, check how Laravel names the same thing in its own source code — then do that.

## Reference table

| What | Convention | Example |
|---|---|---|
| Model | Singular, PascalCase | `OrderItem` |
| Controller | Singular + `Controller` | `OrderItemController` |
| Invokable controller | Named after the action | `CancelOrderController` |
| Migration | snake_case, descriptive | `create_order_items_table`, `add_shipped_at_to_orders_table` |
| Seeder / Factory | Singular + suffix | `OrderItemSeeder`, `OrderItemFactory` |
| Table | Plural, snake_case | `order_items` |
| Pivot table | Singular model names, alphabetical | `item_order` |
| Column | snake_case | `total_amount` |
| Foreign key | Singular model + `_id` | `order_id` |
| Timestamp column | `{verb}_at` | `shipped_at`, `paid_at` |
| Boolean column | `is_` / `has_` prefix | `is_gift`, `has_discount` |
| URL | Plural, kebab-case | `/order-items` |
| Named route | Dot notation, kebab-case segments | `order-items.index`, `users.orders.show` |
| View | kebab-case directory and file | `order-items/index.blade.php` |
| Config key | snake_case | `config('payment.stripe_key')` |
| Method | camelCase, verb first | `calculateTotal()` |
| Boolean method | `is` / `has` / `can` / `should` | `isPaid()`, `canBeCancelled()` |
| Variable / property | camelCase | `$orderItem`, `$this->shippingAddress` |
| Constant | SCREAMING_SNAKE_CASE, typed | `public const int MAX_LINE_ITEMS = 50;` |
| Form Request | Verb + Resource + `Request` | `StoreOrderItemRequest`, `UpdateOrderItemRequest` |
| Action | Verb + Noun + `Action` | `PlaceOrderAction`, `CancelOrderAction` |
| DTO | Noun + `Data` | `PlaceOrderData` |
| Event | Past tense | `OrderPlaced`, `PaymentFailed` |
| Listener | Action phrase | `SendOrderConfirmation` |
| Job | Action phrase (pick one rule for a `Job` suffix and keep it) | `ProcessOrderPayment` / `ProcessOrderPaymentJob` |
| Notification | Descriptive + `Notification` | `OrderShippedNotification` |
| Mailable | Descriptive + `Mail` | `OrderConfirmationMail` |
| Enum | Singular PascalCase; cases PascalCase | `OrderStatus::Shipped` |
| Middleware | Describes what it enforces, no suffix | `EnsureEmailIsVerified` |
| Policy | Model + `Policy` | `OrderItemPolicy` |
| Trait | Capability, no `Trait` suffix | `HasSubscription`, `Searchable`, `TracksActivity` |
| Scope | `#[Scope]`, adjective or past participle | `paid()`, `active()`, `forUser()` |
| Blade component | kebab-case tag, PascalCase class | `<x-user-card>` / `UserCard` |
| Custom builder / collection | Model + suffix | `OrderBuilder`, `OrderCollection` |
| View Model | Page + `ViewModel` | `OrderEditViewModel` |

## Variables

- Say what it holds: `$activeUsers`, not `$data`, `$result`, `$temp`, `$arr`, `$obj`.
- No abbreviations: `$subscription`, not `$sub`; `$request`, not `$req`. Loop variables in short closures may be short only when the type is obvious.
- Plural for collections (`$orders`), singular for one item (`$order`).
- Booleans read like questions: `$isActive`, `$hasDiscount`, `$canRefund`.
- Use the domain language the business uses (`$invoice`, not `$bill`, if the business says invoice).

## Methods

- Start with a verb: `send`, `calculate`, `generate`, `sync`. Avoid `handleStuff()`, `process()`, `doIt()`.
- Scopes and builder methods do not start with `get` or `find`; they filter, they do not fetch.
- Do not repeat the class name: `$order->ship()`, not `$order->shipOrder()`.

## Generic names to avoid

`Helper`, `Manager`, `Util`, `Handler`, `Processor`, `Data` (as a class name on its own), `Common`, `Misc`, `Base` (unless abstract). Name the specific thing: `TaxCalculator`, `ShippingClient`.

## Routes

- Use resource routes and named routes everywhere. Reference routes by name: `route('orders.show', $order)` / `to_route(...)`, never hard-coded URLs.
- Kebab-case URLs, never underscores or camelCase.

## Language files

- Use translation keys grouped by feature (`__('orders.cancelled')`) for multi-language apps; keep keys snake_case.
