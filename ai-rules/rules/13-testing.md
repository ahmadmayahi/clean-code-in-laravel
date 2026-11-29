---
description: Testing with Pest — feature vs unit tests, testing actions, controllers, form requests, models, jobs, fakes, factories, and pitfalls
globs: tests/**/*.php, database/factories/**/*.php, phpunit.xml
alwaysApply: false
---

# Testing

Tests are what make clean code safe to change. Every behavior change ships with tests.

## Defaults

- Use Pest (`it()`/`test()` + `expect()`), the Laravel default. Follow the project's existing style if it uses PHPUnit classes.
- Most tests are feature tests (`tests/Feature`) that boot the framework and hit the database. Unit tests (`tests/Unit`) only for pure logic: value objects, enums, DTOs, collections built with `make()`.
- Use `RefreshDatabase` (configured once in `tests/Pest.php`) and model factories with states — never manual inserts.
- Generate with `php artisan make:test --pest OrderCancellationTest` (add `--unit` for unit tests).

## What a good test looks like

- One behavior per test, descriptive name that reads as a specification: `it('refunds the payment when a paid order is cancelled')`.
- Arrange–Act–Assert, self-contained, no dependence on other tests or execution order.
- Test behavior, not implementation. Assert on outcomes (database state, responses, dispatched jobs), not on which private methods ran.
- Cover edge cases and failure paths: zero/negative values, missing records, unauthorized users, failed external calls, invalid state transitions.

## By layer

- Actions: build a DTO, call `execute()`, assert the returned model and database state; fake side effects (`Event::fake()`, `Queue::fake()`).
- Controllers: HTTP tests asserting status, redirects, session flashes, view data, JSON structure (`assertJsonPath`, `assertJsonStructure`), and authorization (`assertForbidden()`).
- Form Requests: HTTP tests with Pest datasets — one labeled entry per invalid payload — asserting `assertInvalid(['field'])` / `assertValid()`.
- Models: relationships, casts, accessors, scopes; builders against real queries; collections with `make()`.
- Jobs: `Queue::fake()` + `assertPushed` for dispatch; call `handle()` directly for logic.
- Policies and token abilities: allowed and forbidden cases.
- Webhooks: forged signatures rejected, valid calls processed, duplicates ignored.

## Fakes and mocks

- Prefer Laravel fakes: `Http::fake()` (+ `Http::preventStrayRequests()`), `Mail::fake()`, `Notification::fake()`, `Event::fake([OrderPlaced::class])`, `Queue::fake()`, `Bus::fake()`, `Storage::fake()`, `Date`/`$this->travelTo()` for time.
- Mock (`$this->mock(PaymentGateway::class, ...)`) only your own boundaries and third-party SDKs. Over-mocking couples tests to implementation.
- Fake only what the test needs; faking everything hides real behavior.

## Organization and speed

- Mirror the app structure (`tests/Feature/Orders/CancelOrderTest.php`), group with `describe()` blocks.
- Use datasets for input matrices.
- Keep tests fast: fakes over real services, minimal data, in-memory SQLite or a dedicated test database, `--parallel` in CI.
- Use architecture tests (`arch()->expect('App\Actions')->toHaveSuffix('Action')`, `arch()->preset()->laravel()`, `->not->toUse(['dd', 'dump', 'ray'])`) to enforce conventions.
- Run: `php artisan test --compact`, filter with `--filter`, rerun failures with `vendor/bin/pest --retry`.
