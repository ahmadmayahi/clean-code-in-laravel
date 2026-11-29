---
description: Authorization with Policies, Gates, spatie/laravel-permission, and Sanctum API authentication
globs: app/Policies/**/*.php, app/Providers/**/*.php, app/Http/Controllers/**/*.php, app/Http/Requests/**/*.php, routes/**/*.php, database/seeders/**/*.php, resources/views/**/*.blade.php
alwaysApply: false
---

# Authorization

Every endpoint that reads or changes user-owned data must be authorized. Check generated code for this explicitly — it is the most common omission.

## Policies (default for anything model-related)

- One Policy per model, `{Model}Policy` in `app/Policies`, auto-discovered by convention (or bound with `#[UsePolicy(OrderPolicy::class)]` on the model).
- Methods match the abilities: `viewAny`, `view`, `create`, `update`, `delete`, `restore`, `forceDelete`, plus domain abilities (`cancel`, `refund`).
- Return `Response::allow()` / `Response::deny('reason')` / `Response::denyAsNotFound()` when the reason matters.
- Use `before()` for super-admin overrides sparingly; return `null` to fall through.

## Gates (everything else)

- Use Gates for checks not tied to a model: `viewDashboard`, feature access, global settings. Define them in `AppServiceProvider::boot()`.
- Do not put model-specific logic in Gates; that is what Policies are for.

## Enforcing

- Prefer `Gate::authorize('update', $order)` (throws, becomes 403) over `if (! ...) abort(403)`.
- Route level: `->can('update', 'order')` middleware.
- Form Request `authorize()` may delegate to the Policy.
- Blade: `@can('update', $order)` for UI only — the server check is the security boundary.
- Inertia: share computed booleans (`'can' => ['update' => $request->user()->can('update', $order)]`).
- Scope queries to the user (`$request->user()->orders()`) in addition to authorizing single records.

## Roles and permissions (`spatie/laravel-permission`)

- Check permissions, not roles: `$user->can('edit posts')`, never `$user->hasRole('editor')` in application logic.
- Define roles and permissions in a version-controlled seeder (`RoleAndPermissionSeeder`); clear the permission cache after changes.
- Combine with Policies: the Policy holds the logic (ownership, status), permissions provide the data (`return $user->can('edit posts') && $post->author()->is($user);`).
- Use the package middleware (`permission:`, `role_or_permission:`) for coarse route protection.

## API authentication (Sanctum)

- First-party SPA: Sanctum cookie/session authentication with `statefulApi()`. Third-party integrations and mobile apps: personal access tokens.
- Scope tokens with abilities (`createToken('ci', ['orders:read'])`) and check them with `tokenCan()` or the `abilities`/`ability` middleware.
- Abilities restrict the token; Policies restrict the user — use both.
- Set token expiration and prune expired tokens (`sanctum:prune-expired`); revoke tokens on logout/password change.
- Use Passport only when you must be a full OAuth2 server.

## Testing

- Assert both the allowed and the forbidden case for every ability (`->assertForbidden()`, `->assertOk()`).
- Test token abilities with `Sanctum::actingAs($user, ['orders:read'])`.
- Unit-test complex Policy methods directly.
