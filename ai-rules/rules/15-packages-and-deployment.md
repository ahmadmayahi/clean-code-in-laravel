---
description: Choosing and maintaining Composer packages, dependency security audits, CI hardening, configuration and secrets, and safe deployments
globs: composer.json, package.json, config/**/*.php, deploy.php, .env.example, .github/workflows/**/*.yml, .github/actions/**/*.yml, .github/dependabot.yml
alwaysApply: false
---

# Packages, Security, Configuration, and Deployment

## Packages

- Every `composer require` is a long-term dependency. Before adding one, ask: does Laravel already do this? Can we build it in reasonable time? Is the package actively maintained (recent releases, tests, multiple maintainers, supports the current Laravel version)?
- Never invent a package name. Verify it exists on Packagist and supports the project's Laravel/PHP version before suggesting it.
- Simple API integrations rarely need an SDK package; Laravel's `Http` client plus a small Service is enough.
- Packages that have earned their place: Larastan, Pint, Rector, Pest, Debugbar (dev), Horizon, Pulse, `spatie/laravel-data`, `spatie/laravel-permission`, `spatie/laravel-query-builder`, `spatie/laravel-model-states`, `spatie/laravel-backup`, `spatie/laravel-activitylog`, `spatie/laravel-medialibrary`, Scout, Pennant.
- Build it yourself when the integration is small, the package does far more than you need, or the feature is core business logic.
- Keep dependencies healthy: `composer outdated`, `composer audit`, update one package at a time, remove unused packages.
- Dev-only tools go in `require-dev`.

## Dependency security

- Audit dependencies in CI: `composer audit --locked` and `npm audit --omit=dev`, with `--abandoned=fail` for Composer.
- Run the audit workflow on pull requests (blocks new vulnerable packages), on a schedule such as every six hours (catches new advisories for unchanged lock files), on `workflow_dispatch`, and via `workflow_call` so deploy workflows can reuse it.
- On scheduled runs, report findings as one GitHub issue per ecosystem: fingerprint the report so repeats stay quiet, update the issue when findings change, close it when the audit passes.
- Make the audit a required job before deploying (`needs: [tests, security-audit]`).
- Never disable the audit to get a green build. Ignore a single advisory in `composer.json` `config.audit.ignore` with a written reason.
- Keep Dependabot enabled for `composer`, `npm`, and `github-actions`, plus security updates.

## CI hardening

- Start every workflow with minimal `permissions` (`{}` or `contents: read`); grant more per job.
- Pin third-party actions to a full commit SHA with the version in a comment; GitHub's own `actions/*` may use tags.
- Keep deploy secrets in GitHub environments restricted to the right branch.
- Never interpolate untrusted input (`${{ github.event.pull_request.title }}`, branch names) directly into `run:` scripts; pass it through `env:`.

## Configuration

- Never call `env()` outside `config/*.php`; after `config:cache`, `env()` returns `null`. Read values with `config('services.stripe.secret')` or `Config::string(...)`.
- Every new env variable is added to `.env.example` with a safe placeholder and to a config file.
- Never commit secrets. A committed secret must be rotated, not just deleted. Use `php artisan env:encrypt --env=production` when an environment file has to live in the repository.
- Production must run with `APP_DEBUG=false`, `APP_ENV=production`, HTTPS, `SESSION_SECURE_COOKIE=true`, CSRF protection (`PreventRequestForgery`) enabled, and dashboards (Horizon, Pulse, Telescope, Spectra) behind a gate.

## Deployment sequence

1. Tag the release with an annotated semantic version tag (`git tag -a v1.4.0 -m "..."`).
2. `composer install --no-dev --optimize-autoloader --no-interaction`
3. `npm ci && npm run build`
4. `php artisan migrate --force`
5. `php artisan optimize` (config, routes, views, events)
6. `php artisan queue:restart` or `php artisan horizon:terminate` — never skip; workers run old code until restarted.
7. Reload PHP-FPM (`sudo service php8.5-fpm reload`) or restart Octane.
8. Verify: smoke-test the app, check logs, confirm workers process jobs.

- Prefer zero-downtime releases (atomic symlink swap): Deployer (`dep deploy`, `dep rollback`), Forge zero-downtime deployments, or Laravel Cloud.
- Migrations must be backward compatible with the currently running code during zero-downtime deploys (add columns before using them, remove columns after code stops using them).
- Deploy from CI on version tags.
