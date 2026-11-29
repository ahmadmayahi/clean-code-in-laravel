# Clean Code in Laravel — AI Rules

The conventions from *Clean Code in Laravel*, written as instructions for AI coding agents. Install them into a Laravel project, and Claude Code, Cursor, GitHub Copilot, Junie, Codex, Windsurf/Devin, Gemini, and Laravel Boost will follow the book's patterns when they write and review code.

The rules target Laravel 13 and PHP 8.5. The book chapter [Teaching AI Your Conventions](../05-clean-code-in-the-ai-era/002-teaching-ai-your-conventions.md) explains how to use them.

## Install

Run this from the root of your Laravel project:

```bash
curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash
```

The installer asks three questions:

1. **Which integrations do you want to install?** Claude Code and Cursor are selected. Tools it finds in the project are labelled "found in this project" but not selected, because tools like Laravel Boost create files such as `AGENTS.md` and `.junie` for you. Move with the arrow keys, toggle with Space, press `a` to toggle all, and Enter to confirm.
2. **Also add the rules to AGENTS.md?** No is the default. Say yes if you use Codex, Zed, Amp, or another agent that reads `AGENTS.md`. Your own content in the file is kept; the rules go in a marked block.
3. **Would you like to install the Clean Code in Laravel skill?** Yes is the default. The skill is copied into each selected integration that supports skills: `.claude/skills`, `.cursor/skills`, `.github/skills`, `.junie/skills`, `.agents/skills` (Codex), and `.ai/skills` (Boost).

To skip the questions, say what you want on the command line:

```bash
curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash -s -- --agent claude,cursor,copilot --skills all
```

Without a terminal (in CI, for example) or with `--yes`, the installer uses the defaults for anything you did not pass.

From a local clone of the book:

```bash
bash ai-rules/install.sh --agent all --dir ../my-laravel-app
```

Run the same command again to update the rules. To remove them:

```bash
bash ai-rules/install.sh --agent all --uninstall
```

## What gets installed

| `--agent` | Files written | Notes |
|---|---|---|
| `claude` | `.claude/rules/clean-code-laravel/*.md` and `.claude/skills/clean-code-in-laravel/` | Topic rules load only for matching `paths`. The skill loads on demand. |
| `cursor` | `.cursor/rules/clean-code-laravel-*.mdc` | Uses `globs` and `alwaysApply`. |
| `copilot` | `.github/instructions/clean-code-laravel-*.instructions.md` | Uses `applyTo`. |
| `windsurf` | `.windsurf/rules/clean-code-laravel-*.md` | Uses `trigger: glob` / `always_on`. |
| `devin` | `.devin/rules/clean-code-laravel-*.md` | Devin Desktop, the successor to Windsurf. |
| `junie` | Managed block in `.junie/AGENTS.md`, plus `ai-rules/*.md` | Same slim block as `agents`. |
| `agents` | Managed block in `AGENTS.md`, plus `ai-rules/*.md` | Read by Codex, Cursor, Copilot, Junie, Zed, Amp, and others. Your own content outside the block is preserved. |
| `gemini` | Managed block in `GEMINI.md`, plus `ai-rules/*.md` | Same slim block as `agents`. |
| `boost` | `.ai/guidelines/clean-code-laravel.md` and `.ai/skills/clean-code-in-laravel/` | Run `php artisan boost:update` afterwards so Boost distributes them to every agent. |
| `all` | Everything above | |

### Keeping always-loaded files small

`AGENTS.md`, `GEMINI.md`, `.junie/AGENTS.md`, and Laravel Boost's guidelines are read on every request, so the installer never puts all seventeen rule files in them. They get only the two always-on files (core principles and modern Laravel, about 150 lines) plus a short index:

- For `agents`, `gemini`, and `junie`, the index is a table that tells the agent which file in `ai-rules/` to read for each topic. The full files are copied to `ai-rules/` in your project.
- For `boost`, the index points to the `clean-code-in-laravel` skill, which Boost installs for every agent and loads only when a task needs it. With `--no-skill`, Boost gets the `ai-rules/` table instead.

The path-scoped targets (`claude`, `cursor`, `copilot`, `windsurf`, `devin`) install every topic file, because those tools load each one only when the agent touches matching files.

Other options: `--skills LIST` (`all`, `none`, or names), `--no-skill`, `--yes`, `--dir PATH`, `--dry-run`, `--list`, `--uninstall`, `--help`.

Commit the generated files. Rules only help if the whole team, and every agent session, shares them.

## The rules

| File | Applies to |
|---|---|
| [`00-core-principles.md`](rules/00-core-principles.md) | Always: simplicity, YAGNI, dependency injection, where logic lives, the verification loop |
| [`01-naming-conventions.md`](rules/01-naming-conventions.md) | Naming for every Laravel building block |
| [`02-controllers-and-routes.md`](rules/02-controllers-and-routes.md) | Thin, Cruddy-by-Design controllers, route model binding |
| [`03-actions-and-services.md`](rules/03-actions-and-services.md) | Actions, Services, Concerns, Support, Pipelines, folder structure |
| [`04-form-requests-and-dtos.md`](rules/04-form-requests-and-dtos.md) | Validation, `toDto()`, readonly DTOs |
| [`05-views-and-apis.md`](rules/05-views-and-apis.md) | View Models, Blade, API Resources, pagination, errors, versioning |
| [`06-jobs-and-queues.md`](rules/06-jobs-and-queues.md) | Idempotent jobs, retries, middleware, workers, Horizon |
| [`07-webhooks-and-rate-limiting.md`](rules/07-webhooks-and-rate-limiting.md) | Receiving and sending webhooks, rate limiters |
| [`08-authorization.md`](rules/08-authorization.md) | Policies, Gates, permissions, Sanctum |
| [`09-eloquent-models.md`](rules/09-eloquent-models.md) | Lean models, casts, relationships, scopes, ordering |
| [`10-query-builders-and-collections.md`](rules/10-query-builders-and-collections.md) | Custom builders and collections |
| [`11-enums-value-objects-and-states.md`](rules/11-enums-value-objects-and-states.md) | Enums, value objects, the State Pattern |
| [`12-database-and-migrations.md`](rules/12-database-and-migrations.md) | N+1, indexes, migrations, large datasets, schema |
| [`13-testing.md`](rules/13-testing.md) | Pest, fakes, factories, testing each layer |
| [`14-code-quality-and-tooling.md`](rules/14-code-quality-and-tooling.md) | Pint, Larastan, Rector, CI |
| [`15-packages-and-deployment.md`](rules/15-packages-and-deployment.md) | Choosing packages, dependency audits, CI hardening, config and secrets, deployments |
| [`16-modern-laravel-and-php.md`](rules/16-modern-laravel-and-php.md) | Always: Laravel 13 / PHP 8.5 idioms and the outdated patterns models tend to generate |

Each file starts with front matter (`description`, `globs`, `alwaysApply`). The installer converts it to whatever each tool expects.

## Customizing

These are a starting point. If your team decides differently, for example to use the `Job` suffix or skip DTOs for small features, edit the installed files in your project and commit them. Treat the rules like code: when an agent makes the same mistake twice, add a line.

To keep your edits, run the installer only for the tools you have not customized, or keep your team rules in a separate file next to the installed ones.

## Contributing

`ai-rules/rules/` is the source of truth. After editing a rule, regenerate the Claude Code skill's references:

```bash
scripts/sync-skill-references.sh
```
