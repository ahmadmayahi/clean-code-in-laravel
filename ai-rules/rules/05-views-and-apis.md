---
description: View Models, Blade, API Resources, filtering/sorting, pagination, error responses, and API versioning
globs: app/ViewModels/**/*.php, app/Http/Resources/**/*.php, app/Http/Controllers/Api/**/*.php, routes/api.php, resources/views/**/*.blade.php, bootstrap/app.php
alwaysApply: false
---

# View Models, Views, and APIs

## View Models

- Use a View Model when a page needs more than two lines of data preparation in the controller. For a page that shows one model, pass the model directly.
- One View Model per page, named after it: `DashboardViewModel`, `OrderEditViewModel`, in `app/ViewModels/{Feature}/`.
- Constructor receives the data it needs (models, the user); public methods expose view data. With `spatie/laravel-view-models`, public methods become view variables automatically.
- Presentation logic (`statusBadgeColor()`, `formattedTotal()`) belongs in View Models, enum methods, or API Resources — not on Eloquent models.
- Data shared by every render of a partial (navigation, footer) belongs in a View Composer, not a View Model.
- Test View Models by instantiating them and calling methods; no HTTP needed.

## Blade

- No queries or business logic in views. Never call `Model::where()` or relationship methods that lazy-load inside loops.
- Use components (`<x-order-status-badge :status="$order->status" />`) for repeated markup.
- Use `@can`/`@cannot` for authorization-driven UI; the server still authorizes the request.
- Escape output with `{{ }}`. Use `{!! !!}` only for trusted, sanitized HTML.
- With Inertia, share only what the page needs, and share permissions as booleans computed on the server.

## API Resources

- Never return raw models, `toArray()`, or hand-built arrays from API endpoints. Every response goes through an API Resource (or a typed DTO such as `spatie/laravel-data`).
- Include relationships with `$this->whenLoaded('items')` and counts with `$this->whenCounted('items')` to avoid N+1 queries.
- Use `$this->when()` / `$this->mergeWhen()` for conditional fields; never expose internal columns by default.
- Format dates as ISO 8601 (`$this->created_at?->toIso8601String()`) and enums as their backed value plus label if useful.
- Resource magic properties return `null` on typos — keep resources small and covered by JSON structure tests.

## Lists, filtering, and sorting

- Paginate every list endpoint: `->paginate()`, `->simplePaginate()`, or `->cursorPaginate()` for large/infinite feeds. Never return unbounded collections.
- Use `spatie/laravel-query-builder` (`QueryBuilder::for(Order::class)->allowedFilters([...])->allowedSorts([...])->allowedIncludes([...])`) for consumer-driven filtering; only allowlisted parameters are accepted.
- Complex filters become custom filter classes (`App\Filters`), not controller conditionals.

## Errors and status codes

- Configure JSON exception rendering once in `bootstrap/app.php` with `$exceptions->shouldRenderJsonWhen(fn (Request $request) => $request->is('api/*') || $request->expectsJson())`.
- Every error has the same shape: `message` plus optional `errors` object, with the correct status code.
- Status codes: `200` OK, `201` created (`->response()->setStatusCode(201)` or `response()->json(..., 201)`), `204` no content, `401` unauthenticated, `403` forbidden, `404` not found, `409` conflict, `422` validation, `429` rate limited.
- Domain exceptions that map to HTTP errors implement `render()` (or are mapped in `bootstrap/app.php`), not try/catch in controllers.

## Versioning

- Version from day one with route prefixes: `Route::prefix('v1')->group(...)`, controllers in `Api\V1`, resources in `Http\Resources\V1`.
- A breaking change means a new version; additive changes do not.
- Authenticate APIs with Sanctum (see the authorization rules).
