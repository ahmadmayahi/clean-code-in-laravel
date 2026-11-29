---
description: Core clean-code principles for every Laravel task — simplicity, conventions, YAGNI, dependency injection, and the verification loop
globs: **/*.php
alwaysApply: true
---

# Clean Code in Laravel — Core Principles

These rules come from the book *Clean Code in Laravel* (https://github.com/ahmadmayahi/clean-code-in-laravel). Target Laravel 13 and PHP 8.5. They are conventions, not commandments: follow them consistently, and when the project already has a different established convention, follow the project and mention the difference.

## Before writing any code, answer three questions

1. Is this the simplest way to solve the problem? Prefer a built-in Laravel feature or a plain PHP class over a new pattern, package, or abstraction.
2. Will a new team member understand this in thirty seconds?
3. Am I following Laravel's conventions (names, locations, framework features)?

## Simplicity

- Simple beats clever. More lines for more clarity is always a good trade. No nested ternaries, no one-liners that need a second look.
- Code reads like English: `Order::paid()->recent()->forUser($user)->get()`.
- Favor the reader: clarity over brevity, boring over clever, explicit over implicit.
- If code needs a comment to explain *what* it does, rename or restructure until it does not. Comments explain *why*, never *what*.
- Use what Laravel gives you before building anything custom (validation, policies, rate limiting, HTTP client, collections, pipelines, casts, queues).

## You are not going to need it

- Solve the problem in front of you. Do not add interfaces, repositories, factories, or abstract base classes for imaginary future requirements.
- Do not use the Repository Pattern on top of Eloquent. Eloquent already is the data-access layer; use scopes and custom query builders.
- Write an abstraction after you have two concrete implementations, not before you have one.
- Avoid ravioli code: do not wrap one-line operations in classes. `GetActiveFlightsAction` containing only `Flight::active()->get()` is noise — call the scope from the controller.
- Match the existing scale. A five-route CRUD app does not need Actions, DTOs, and Form Requests for every endpoint.

## Dependency injection

- Never use `new` for services. Inject them through the constructor (shared dependencies) or the method (action-specific dependencies, e.g. controller methods, `handle()` on jobs).
- `new` is fine for data: DTOs, value objects, exceptions.
- Avoid `app()`/`resolve()` and facades inside your own domain classes when injection is possible; they hide dependencies.
- Create an interface only when there are multiple implementations or a real need to swap one in tests; bind it in a service provider.

## Where logic lives

| Concern | Home |
|---|---|
| HTTP in/out | Thin controller |
| Validation + request authorization | Form Request |
| A business operation (what the app *does*) | Action (`app/Actions/{Domain}/VerbNounAction.php`) |
| Reusable capability / third-party wrapper (what the app *uses*) | Service (`TaxCalculator`, `StripeGateway`) |
| Typed data crossing boundaries | DTO (`app/DataTransferObjects`) |
| Page-specific view data | View Model (`app/ViewModels`) |
| Background work | Queued Job |
| Model authorization | Policy |
| Fixed set of values | Backed enum (`app/Enums`) |
| Immutable domain concept | Value object (`app/Support/ValueObjects`) + custom cast |
| Query logic | Scope, or custom query builder (`app/Builders`) when there are many |
| JSON output | API Resource |

Actions call Services, never the other way around. Controllers delegate; models define data.

## Consistency over preference

- Follow the patterns already in the codebase. Find a similar, well-written class and imitate its structure, naming, and location.
- Do not mix styles (e.g. some validation inline, some in Form Requests) without a written team rule for when each applies.
- Follow the Spatie Laravel & PHP guidelines (https://spatie.be/guidelines/laravel) for style questions.

## Verification loop — required before you say "done"

1. `vendor/bin/pint --dirty` (format).
2. `vendor/bin/phpstan analyse` (Larastan) when the project has it.
3. `php artisan test --compact` or `vendor/bin/pest` filtered to affected tests; add or update tests for every behavior change.
4. Re-read the diff as a reviewer: no dead code, no debug calls (`dd`, `dump`, `ray`, `logger` left behind), no unrelated changes.
