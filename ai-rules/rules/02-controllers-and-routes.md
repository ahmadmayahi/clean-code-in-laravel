---
description: Thin, Cruddy-by-Design controllers, route model binding, resource and invokable controllers, and route definitions
globs: app/Http/Controllers/**/*.php, routes/**/*.php
alwaysApply: false
---

# Controllers and Routes

A controller connects an HTTP request to a response: receive, delegate, return. Nothing more.

## Thin controller checklist

1. No business logic — calculations, conditionals, and orchestration go in Actions or Services.
2. No complex queries — anything beyond a simple lookup goes in a scope, custom query builder, or View Model.
3. No inline validation once rules are non-trivial — use a Form Request.
4. At most the seven resource methods: `index`, `create`, `store`, `show`, `edit`, `update`, `destroy`.
5. Every method fits on one screen. If you scroll, extract.
6. Dependencies are injected — no `new`, no static calls to your own classes.

## Cruddy by Design

Never add custom actions (`publish`, `cancel`, `archive`, `subscribe`) to a resource controller. Model them as CRUD on a new resource:

- Publish a post → `PublishedPostController@store`; unpublish → `PublishedPostController@destroy`.
- Subscribe → `SubscriptionController@store`.
- Single-action endpoints → invokable controller: `CancelOrderController::__invoke`.

```php
class CancelOrderController
{
    public function __invoke(CancelOrderRequest $request, Order $order, CancelOrderAction $cancelOrder): RedirectResponse
    {
        $cancelOrder->execute($order, $request->toDto());

        return to_route('orders.show', $order)->with('status', 'Order cancelled.');
    }
}
```

## Route model binding

- Always type-hint models in route parameters instead of `findOrFail($id)`. Laravel returns 404 automatically.
- Use custom keys (`{post:slug}`) or `getRouteKeyName()` for slugs.
- Use scoped bindings (`->scopeBindings()` or `{user}/{post:slug}`) for nested resources so a child must belong to its parent.
- Do not add null checks after binding — the model is guaranteed.

## Routes

- Use `Route::resource()` / `Route::apiResource()`; use `->only()` / `->except()` to limit methods.
- Name every route. Use dot notation (`orders.items.index`).
- Group with `Route::middleware()->prefix()->name()->group()` rather than repeating options.
- Middleware, rate limiters, and exception handling are configured in `bootstrap/app.php` and service providers — there is no `app/Http/Kernel.php` in modern Laravel.
- Apply authorization at the route with `->can('update', 'post')` or in the controller with `Gate::authorize()`.

## Web vs. API controllers

- Web and API controllers share the same Actions; only the response format differs.
- API controllers live in `App\Http\Controllers\Api` (versioned: `Api\V1`) and return API Resources with proper status codes (`201` on create, `204` on delete).
- Never return raw Eloquent models or arrays built by hand from API endpoints.

## Responses

- Use `to_route()`, `back()`, `response()->noContent()`, resources, and `view()`/`Inertia::render()` — keep the response the last line.
- Flash messages and redirects belong in the controller, never in Actions.
