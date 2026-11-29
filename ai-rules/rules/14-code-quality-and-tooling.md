---
description: Code style with Pint, static analysis with PHPStan/Larastan, automated refactoring with Rector, strict types, and CI workflows
globs: pint.json, phpstan.neon, phpstan.neon.dist, rector.php, composer.json, .github/workflows/**/*.yml
alwaysApply: false
---

# Code Quality and Automation

## Style

- Format with Laravel Pint (`vendor/bin/pint`, or `--dirty` for changed files). Never hand-format or argue about style.
- Follow the Spatie Laravel guidelines for everything Pint does not decide: typed properties, return types on every method, short closures, string interpolation over concatenation, `===`, early returns, no `else` after `return`.
- `declare(strict_types=1);` is optional (Laravel's own code does not use it). If the project uses it, add it to every new file; never mix inside one project.
- Use typed class constants (`public const int MAX_ITEMS = 50;`), constructor property promotion, `readonly`, `match`, enums, named arguments for unclear parameter lists, nullsafe `?->`, first-class callables (`strlen(...)`).
- Mark classes `final` when the project does so (Actions, DTOs, value objects are good candidates).
- Do not add docblocks that repeat native types. Add them only for generics (`Collection<int, Order>`), array shapes, or `@throws`.

## Static analysis

- Use PHPStan with Larastan (`larastan/larastan`) and keep the analysis clean. Start at level 5–6 with a baseline and raise the level over time; never add to the baseline to hide new errors.
- Fix the type, do not suppress it. `@phpstan-ignore` requires an inline reason.

## Automated refactoring

- Rector (`rector/rector` + `driftingly/rector-laravel`) upgrades code to modern PHP and Laravel idioms. Use targeted sets (`LaravelSetList`, `LaravelSetProvider`, `withPhpSets()`), review the diff, and run Pint afterwards.
- Use Laravel Shift for major-version upgrades.

## CI

- Separate GitHub Actions workflows for Pint (auto-fix and commit, or `--test` to fail), PHPStan, Rector (`--dry-run`), and tests. Separate workflows give independent triggers and clear failures.
- Current action majors: `actions/checkout@v7`, `shivammathur/setup-php@v2`, `ramsey/composer-install@v4`.
- Run tests in parallel and cache Composer dependencies.

## For AI agents

After every change, run in this order and fix what they report before handing work back:

```bash
vendor/bin/pint --dirty
vendor/bin/phpstan analyse --memory-limit=1G
php artisan test --compact --parallel
```
