This edition brings the book up to date with Laravel 13.44 (November 2026), adds two bonus chapters on clean code in the AI era, and gives you tools to make your AI agents follow the book's conventions.

## Bonus: Clean Code in the AI Era

Two bonus chapters close the book. They are not a part of their own; they complement everything before them:

- [Why Clean Code Still Matters](/books/clean-code-in-laravel/why-clean-code-still-matters) — AI made writing code cheap, but not understanding, reviewing, or owning it. This chapter explains why your codebase is now your most important prompt, why small focused classes and strong types matter more with AI in the loop, the most common failure modes of AI-generated Laravel code, and a day-to-day workflow that works.
- [Teaching AI Your Conventions](/books/clean-code-in-laravel/teaching-ai-your-conventions) — how agents read instructions, and how to install this book's rules and Claude Code skill into your projects. It also covers enforcing conventions automatically with hooks and Pest architecture tests.

## New Chapters in Ship Clean

- [Security](/books/clean-code-in-laravel/security) — your dependencies are your attack surface. Audit Composer and npm packages in CI on every pull request and on a schedule, turn findings into a single GitHub issue that updates and closes itself, block deployments on a failed audit, and secure the pipeline, your secrets, and your production configuration.
- [AI Observability with Spectra](/books/clean-code-in-laravel/ai-observability-with-spectra) — AI calls are the most expensive and least predictable dependency in a modern Laravel application. Track every request, its cost, and its latency, enforce budgets per user or team, alert on errors and spend, and improve quality with prompts, datasets, and evaluations.

## AI Rules and a Claude Code Skill

Every convention in this book is now available as instructions for AI coding agents:

- **AI rules** — seventeen topic files in the [`ai-rules`](https://github.com/ahmadmayahi/clean-code-in-laravel/tree/main/ai-rules) folder of the repository. Install them into any Laravel project with one command. The installer asks which tools you use and whether to add the skill, with Claude Code and Cursor as the defaults, and writes the rules in the format each one expects: Claude Code, Cursor, GitHub Copilot, Windsurf/Devin, Junie, Codex and other `AGENTS.md` agents, Gemini, and Laravel Boost.

```bash
curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash
```

- **Claude Code skill** — build features, refactor safely, and review code against the book. Install it as a plugin:

```
/plugin install clean-code-in-laravel --marketplace ahmadmayahi/clean-code-in-laravel
```

## Laravel 13 Updates

The chapters now use the features added across the Laravel 13 release line:

- **[Jobs](/books/clean-code-in-laravel/jobs)** — `#[RetryFor]` replaces hand-written `retryUntil()` methods, the `Release` middleware handles "not yet" preconditions declaratively, and a new section covers debounced jobs with `#[DebounceFor]`.
- **[Rate Limiting](/books/clean-code-in-laravel/rate-limiting)** — time-based retry windows use `#[RetryFor]`, and job examples use the single `Queueable` trait.
- **[Form Requests and Validation](/books/clean-code-in-laravel/form-requests-and-validation)** — a new section on rejecting unknown fields with `#[FailOnUnknownFields]`.
- **[Eloquent Models Done Right](/books/clean-code-in-laravel/eloquent-models-done-right)** — a new section on configuring models with attributes (`#[Table]`, `#[Hidden]`, `#[Appends]`, `#[ObservedBy]`, `#[RouteKey]`, and more), scopes written with `#[Scope]` throughout, observers registered with `#[ObservedBy]`, and `#[Refreshes]` for generated columns.
- **[The Art of Testing](/books/clean-code-in-laravel/the-art-of-testing)** — a new section on Pest architecture tests, and parallel test runs.
- **[Packages](/books/clean-code-in-laravel/packages)** — the OpenAI example reads its model from config, and the chapter introduces Laravel's first-party AI SDK.

## Tooling Updates

- **[Code Quality and Automation](/books/clean-code-in-laravel/code-quality-and-automation)** — the PHPStan configuration works with PHPStan 2 (the removed `checkMissingIterableValueType` option is replaced by an error identifier), the level table covers level 10, and the GitHub Actions use `actions/checkout@v7` and `ramsey/composer-install@v4`.
- **[Deployments](/books/clean-code-in-laravel/deployments)** — PHP-FPM commands target PHP 8.5, and Deployer links point to Deployer 8.

## A Note on PHP 8.6

PHP 8.6 was released on November 19, 2026. At the time of writing, Laravel 13 officially supports PHP 8.3 through 8.5, so the book's examples target PHP 8.5. The [AI rules](https://github.com/ahmadmayahi/clean-code-in-laravel/tree/main/ai-rules) tell agents to use PHP 8.6 features — such as partial function application and `clamp()` — only when your project requires PHP 8.6.

## Versions Covered

| Technology | Version |
|---|---|
| Laravel | 13.44 |
| PHP | 8.5 |
| Pest | 4 and 5 |
| PHPStan / Larastan | 2.3 / 3.15 |
| Rector / rector-laravel | 2.9 / 2.7 |
| Laravel Pint | 1.32 |
| Laravel Horizon | 5.52 |
| Laravel Boost | 2.10 |
| Deployer | 8.0 |
| spatie/laravel-data | 4.23 |
| spatie/laravel-permission | 8.5 |
| spatie/laravel-query-builder | 7.3 |
| spatie/laravel-model-states | 2.14 |
| spatie/laravel-webhook-server | 4.0 |
