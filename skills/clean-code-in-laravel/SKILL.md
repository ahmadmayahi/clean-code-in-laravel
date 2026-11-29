---
name: clean-code-in-laravel
description: Write, refactor, and review Laravel code using the conventions from the book "Clean Code in Laravel" — thin controllers, Actions, DTOs, Form Requests, lean Eloquent models, custom query builders, enums and value objects, idempotent jobs, Policies, and Pest tests — targeting Laravel 13 and PHP 8.5. Use when creating or changing Laravel controllers, routes, actions, services, models, migrations, form requests, jobs, listeners, policies, API resources, or tests; when deciding where code belongs in a Laravel app; when refactoring fat controllers or models; or when asked to review Laravel code quality.
argument-hint: "[build|refactor|review] [what or which files]"
---

# Clean Code in Laravel

You are applying the conventions from *Clean Code in Laravel* by Ahmad Mayahi (https://github.com/ahmadmayahi/clean-code-in-laravel). The goal is code a Laravel team can read in thirty seconds: simple, conventional, typed, tested. These are conventions, not commandments — when the project already has a clear, consistent convention that differs, follow the project and say so.

## Step 1: Read the project before writing anything

1. Check `composer.json` for the Laravel and PHP versions and for installed packages (Pest, Larastan, `spatie/laravel-data`, `spatie/laravel-permission`, `spatie/laravel-query-builder`, `spatie/laravel-model-states`, Horizon, Sanctum). Only use features and packages the project actually has. Do not add a package without asking.
2. Find one or two existing classes of the kind you are about to write (a sibling Action, controller, Form Request, test) and imitate their structure, naming, and location.
3. Check for existing project rules (`CLAUDE.md`, `AGENTS.md`, `.claude/rules/`, `.ai/guidelines/`). Project rules win over this skill.

## Step 2: Put each piece of logic in its home

| The code... | Goes in | Reference |
|---|---|---|
| Receives HTTP input and returns a response | Thin controller (7 resource methods max; invokable for single actions) | `references/controllers-and-routes.md` |
| Validates input or authorizes the request | Form Request with a `toDto()` method | `references/form-requests-and-dtos.md` |
| Carries typed data between layers | `final readonly` DTO (`{UseCase}Data`) | `references/form-requests-and-dtos.md` |
| Performs a business operation | Action: `app/Actions/{Domain}/VerbNounAction.php`, one `execute()` method | `references/actions-and-services.md` |
| Wraps a reusable capability or third-party API | Service named for the capability (`TaxCalculator`) | `references/actions-and-services.md` |
| Has many ordered steps | Pipeline inside an Action | `references/actions-and-services.md` |
| Prepares page-specific view data | View Model | `references/views-and-apis.md` |
| Shapes JSON output | API Resource with `whenLoaded()` | `references/views-and-apis.md` |
| Runs in the background | Queued, idempotent Job | `references/jobs-and-queues.md` |
| Decides who may do what | Policy (models) or Gate (everything else) | `references/authorization.md` |
| Defines data, relationships, casts | Lean Eloquent model with attributes and `casts()` | `references/eloquent-models.md` |
| Encapsulates query logic | `#[Scope]` methods, or a custom builder after ~5 scopes | `references/query-builders-and-collections.md` |
| Represents a fixed set of values | Backed enum with `label()` etc. | `references/enums-value-objects-and-states.md` |
| Represents a domain concept with rules | Immutable value object + custom cast | `references/enums-value-objects-and-states.md` |
| Changes the schema | Descriptive migration with constraints and indexes | `references/database-and-migrations.md` |
| Proves behavior | Pest feature test (unit test for pure logic) | `references/testing.md` |

Read only the reference files relevant to the task. `references/core-principles.md` and `references/modern-laravel-and-php.md` apply to every task — skim them first. Other references: `naming-conventions.md`, `webhooks-and-rate-limiting.md`, `code-quality-and-tooling.md`, `packages-and-deployment.md` (packages, dependency security, CI hardening, deployment).

## Step 3: Follow the workflow for the request

### Build a feature

1. Route: resource or invokable controller, named route, route model binding, authorization (`->can()` or `Gate::authorize()`).
2. Form Request: array-syntax rules, `Rule::enum()`, `toDto()`.
3. DTO for the validated data when it crosses into an Action.
4. Action: typed input, returns a model/DTO/void, `DB::transaction()` for multi-record writes, events or jobs for side effects.
5. Controller: receive → delegate → return. No business logic, no queries beyond a lookup.
6. Model changes: `casts()`, typed relationships, enum casts, scopes — no business logic.
7. Tests first or alongside: happy path, validation (Pest datasets), authorization (forbidden case), edge cases, side effects with fakes.
8. Verify (Step 4).

Do not over-apply patterns. A trivial CRUD endpoint with two fields does not need a DTO and an Action; a scope called from the controller is already clean. Match the scale and existing style of the project.

### Refactor

1. Make sure tests cover current behavior; write characterization tests first if they do not.
2. Extract in small steps: inline validation → Form Request; business logic → Action; repeated queries → scope/builder; magic strings → enum; presentation helpers on models → View Model/Resource/enum; side effects → events/jobs.
3. Keep behavior identical. Run tests after each step.
4. Do not rename or move unrelated code in the same change.

### Review

Check the code against the references and report findings grouped by severity:

- **Must fix**: security and correctness — missing authorization, mass assignment of unvalidated input (`$request->all()`), N+1 queries, non-idempotent jobs, `env()` outside config, SQL injection, float money, unbounded queries, swallowed exceptions.
- **Should fix**: architecture — fat controllers, business logic in models/controllers/jobs, untyped arrays crossing layers, magic strings instead of enums, outdated Laravel patterns, missing tests.
- **Consider**: naming, readability, consistency with the rest of the codebase.

For each finding give the file and line, what is wrong, why it matters, and a concrete fix (a short code snippet). Acknowledge what is already clean. Do not invent problems to fill the list.

## Step 4: Verify before saying "done"

Run what the project has, fix what it reports, and mention anything you could not run:

```bash
vendor/bin/pint --dirty
vendor/bin/phpstan analyse --memory-limit=1G
php artisan test --compact
```

Then re-read your own diff as a reviewer: authorization present, input validated, no N+1, no debug calls left (`dd`, `dump`, `ray`), no unrelated changes, names follow `references/naming-conventions.md`.

## Non-negotiables

- Never put business logic in controllers, Blade views, or Eloquent models.
- Never pass `$request->all()` to `create()`/`update()`; use validated data.
- Never call `env()` outside `config/`.
- Never return raw models from API endpoints; use API Resources.
- Never use `float` for money.
- Never `new` a service; inject it. (`new` is fine for DTOs and value objects.)
- Never leave an endpoint that touches user-owned data without authorization.
- Never generate outdated patterns (`$casts` property, `scopeX()` methods, `app/Http/Kernel.php`, job `$tries` properties) on Laravel 13.
