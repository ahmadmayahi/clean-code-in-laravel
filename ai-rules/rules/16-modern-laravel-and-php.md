---
description: Modern Laravel 13.x and PHP 8.5 idioms to prefer, and outdated patterns AI models commonly generate
globs: **/*.php
alwaysApply: true
---

# Modern Laravel 13 and PHP 8.5

Language models are trained on years of older Laravel code. Before writing code, check `composer.json` for the installed Laravel and PHP versions, and only use features that version supports. On Laravel 13 / PHP 8.5, prefer the modern forms below.

## Outdated → modern

| Do not generate | Generate instead |
|---|---|
| `protected $casts = [...]` | `protected function casts(): array` |
| `protected $fillable` / `$guarded` / `$hidden` / `$table` properties (Laravel 13) | `#[Fillable([...])]`, `#[Guarded([...])]`, `#[Hidden([...])]`, `#[Table('...')]` |
| `public function scopeActive($query)` | `#[Scope] protected function active(Builder $query): void` |
| `newEloquentBuilder()` / `newCollection()` overrides | `#[UseEloquentBuilder(OrderBuilder::class)]`, `#[CollectedBy(OrderCollection::class)]` |
| Registering observers in a provider | `#[ObservedBy(OrderObserver::class)]` |
| `Gate::policy()` for conventional names | Auto-discovery, or `#[UsePolicy(OrderPolicy::class)]` |
| `public $tries`, `$backoff`, `$timeout`, `$queue` job properties | `#[Tries(5)]`, `#[Backoff([10, 60])]`, `#[Timeout(120)]`, `#[Queue('payments')]` |
| `retryUntil()` returning a fixed window | `#[RetryFor(hours: 1)]` |
| `use Dispatchable, InteractsWithQueue, Queueable, SerializesModels;` | `use Queueable;` (`Illuminate\Foundation\Queue\Queueable`) |
| `app/Http/Kernel.php`, `app/Console/Kernel.php`, `app/Exceptions/Handler.php` | `bootstrap/app.php` (`withMiddleware`, `withExceptions`) and `routes/console.php` for schedules |
| `RouteServiceProvider` rate limiters | `RateLimiter::for()` in `AppServiceProvider::boot()` |
| `$this->middleware('auth')` in controller constructors | Route middleware, `HasMiddleware`, or `#[Middleware('auth')]` / `#[Authorize('update', 'order')]` on the controller |
| `$this->authorize()` from the old `AuthorizesRequests` trait (not in the default base controller) | `Gate::authorize('update', $order)` |
| `'required\|string'` pipe rules | `['required', 'string']` |
| `Rule::in(['pending', 'paid'])` for enum values | `Rule::enum(OrderStatus::class)` |
| `$request->all()` passed to models | `$request->validated()` / `$request->safe()->only([...])` / `toDto()` |
| `env('KEY')` in application code | `config('service.key')` |
| `redirect()->route(...)` | `to_route(...)` (either is fine; be consistent) |
| `DB::raw` interpolation with user input | Parameter bindings |
| Class-constant lists of statuses | Backed enums |
| Mutable DTO classes with setters | `final readonly class` with promoted properties |
| PHPUnit class-based tests in a Pest project | Pest `it()` + `expect()` |
| `$this->assertDatabaseHas()` loops | `assertDatabaseHas()` with arrays, `assertJsonPaths([...])` |

## Laravel 13.x features worth using

Models and Eloquent:
- Model configuration attributes: `#[Table]`, `#[Fillable]`, `#[Guarded]`, `#[Hidden]`, `#[Visible]`, `#[Appends]`, `#[Connection]`, `#[Touches]`, `#[UseFactory]`, `#[UseResource]`, `#[WithoutTimestamps]`, `#[WithoutIncrementing]`, `#[DateFormat]`, `#[RouteKey]`, `#[Refreshes]` (re-reads generated columns after writes).
- `$model->refreshForUpdate()` re-reads an already-loaded model with a `FOR UPDATE` lock inside a transaction.
- `saveOrIgnore()` for inserts that may hit a unique constraint.

Validation and requests:
- `#[FailOnUnknownFields]` on a Form Request (or `FormRequest::failOnUnknownFields()` globally) rejects payload keys that have no rule — strict API contracts.
- `#[StopOnFirstFailure]`, `#[ErrorBag]`, `#[RedirectToRoute]` attributes instead of properties.
- Fluent rule builders: `Rule::numeric()`, `Rule::requiredIf()`, `Rule::enum()`, `Password::min(12)->letters()->numbers()`.
- `$request->enum('status', OrderStatus::class)`, `$request->integer()`, `$request->date()`.

Queues:
- `#[DebounceFor(30, maxWait: 120)]` with a `debounceId()` method collapses bursts of identical jobs into one run.
- `Release::when(fn () => ..., releaseAfter: 60)` job middleware for "not yet" preconditions; `releaseUsingBackoff()` inside `handle()`.
- `#[RetryFor(hours: 1)]`, `#[FailOnTimeout]`, `#[DeleteWhenMissingModels]`, `#[WithoutRelations]`, `#[CountCrashesAsExceptions]`.
- `Queue::route(ProcessPodcast::class, queue: 'podcasts', connection: 'redis')` centralizes queue placement.
- `Queue::assertPushedOnce()` in tests.

HTTP and routing:
- Controller attributes `#[Middleware(...)]`, `#[Authorize(...)]`, `#[WithoutMiddleware(...)]`.
- `->prefersJsonResponses()` on the application builder for API-only apps.
- First-party JSON:API resources (`JsonApiResource`) when the API follows the JSON:API spec.
- `$middleware->insertBefore()` / `insertAfter()` to position middleware.

Testing:
- `assertJsonPaths([...])`, `assertJsonMissingPaths()`, array arguments to `assertDatabaseHas()`.
- `#[Seed]` / `#[Seeder]` test attributes; `#[UnitTest]` for tests that do not need to boot the framework.

## PHP 8.5 features worth using

- `clone($this, ['status' => $status])` ("clone with") for `with*()` methods on readonly value objects and DTOs.
- `array_first()` / `array_last()` instead of `reset()`/`end()` tricks.
- `#[\NoDiscard]` on methods whose return value must be used (e.g. immutable `with*()` methods).
- The pipe operator for short value transformations: `$slug = $title |> trim(...) |> Str::slug(...);`. Not for business workflows — use Actions or Pipelines.
- Closures and first-class callables in constant expressions and attribute arguments.
- `Uri\Rfc3986\Uri` / Laravel's `Uri` class instead of `parse_url()` string juggling.

PHP 8.6 (released November 2026) adds partial function application, `clamp()`, and a native `SortDirection` enum. Use them only when the project's `composer.json` requires PHP 8.6.
