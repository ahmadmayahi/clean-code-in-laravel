The [previous chapter](/books/clean-code-in-laravel/why-clean-code-still-matters) argued that your conventions matter more when AI writes a large share of your code. This chapter is about the practical part: getting your conventions into the agent's head, so it follows them by default instead of by accident.

The problem is simple. Every agent session starts with no memory of your team. It does not know that business logic goes in Actions, that your Form Requests have a `toDto()` method, or that you never use `float` for money. It can infer some of that by reading your code, but inference is unreliable. Monday's session gets it right. Tuesday's session reads a different file and gets it wrong.

The fix is to write your conventions down in a place the agent reads every time. This book ships with a complete set of those conventions — a Claude Code skill and a folder of AI rules — so you do not have to write them from scratch.

## Where Agents Look for Instructions

Every AI coding tool reads instructions from files in your repository. The names differ, but the ideas are the same:

- **Always-loaded instructions.** A file the agent reads at the start of every session: `CLAUDE.md` for Claude Code, `AGENTS.md` for Codex, Cursor, Copilot, Junie, and most other agents, `GEMINI.md` for Gemini. Keep these short. Everything in them costs context on every single request.
- **Path-scoped rules.** Rules that load only when the agent touches matching files: `.claude/rules/` for Claude Code, `.cursor/rules/*.mdc` for Cursor, `.github/instructions/*.instructions.md` for Copilot. Your Eloquent rules load when the agent edits a model, not when it edits a Blade view.
- **Skills.** Packaged expertise that loads on demand when the task matches the skill's description. A skill can be large — it costs nothing until it is needed.

The best setup uses all three. A few core principles are always loaded. Topic rules load when the agent works in that part of the codebase. A skill holds the full playbook for building, refactoring, and reviewing.

If you use [Laravel Boost](https://laravel.com/docs/boost), it adds a fourth layer: it writes version-specific Laravel guidelines into your agent's instructions and gives it an MCP server for searching the documentation and inspecting your application. Boost tells the agent how Laravel works. Your rules tell it how *your team* uses Laravel. You want both.

## The Book's AI Rules

The [`ai-rules`](https://github.com/ahmadmayahi/clean-code-in-laravel/tree/main/ai-rules) folder in this book's repository contains every convention from this book, rewritten as direct instructions for an agent. There is one file per topic:

- Core principles — simplicity, YAGNI, dependency injection, where each piece of logic lives
- Naming conventions
- Controllers and routes
- Actions, Services, and application structure
- Form Requests and DTOs
- View Models, Blade, and APIs
- Jobs and queues
- Webhooks and rate limiting
- Authorization
- Eloquent models
- Custom query builders and collections
- Enums, value objects, and states
- Database and migrations
- Testing
- Code quality and tooling
- Packages and deployment
- Modern Laravel 13 and PHP 8.5 — including a table of the outdated patterns models love to generate, next to what to write instead

Each file is written in the imperative, without the storytelling of the book. "Never pass `$request->all()` to `create()`" is a rule an agent can follow. "Mass assignment is a subtle source of bugs" is an essay it has to interpret.

### Installing the Rules

Run this from the root of your Laravel project:

```bash
curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash
```

The installer asks which integrations you want, with Claude Code and Cursor selected by default, whether to also add the rules to `AGENTS.md` for agents like Codex (No by default), and whether to install the Clean Code in Laravel skill. It then writes the rules in the format each tool expects and copies the skill into every selected tool that supports skills.

To skip the questions, for example in a script, say what you want up front:

```bash
curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash -s -- --agent claude,cursor,copilot --skills all
```

The supported integrations are `claude`, `cursor`, `copilot`, `windsurf`, `devin`, `junie`, `agents`, `gemini`, `boost`, and `all`. For `AGENTS.md` and `GEMINI.md`, the installer writes into a clearly marked block and leaves the rest of your file alone, so running it again updates the rules without touching your own notes. Use `--dry-run` to see what would change and `--uninstall` to remove everything it added.

The installer follows the advice at the start of this chapter. Tools with path-scoped rules — Claude Code, Cursor, Copilot, Windsurf, Devin — get every topic file, because they load each one only when it applies. Files that are read on every request — `AGENTS.md`, `GEMINI.md`, Junie's `.junie/AGENTS.md` — get only the core principles and the modern Laravel rules, about 150 lines, plus a short table telling the agent which file in `ai-rules/` to read before it works on controllers, jobs, models, or tests. The agent pays for the details only when it needs them.

If you use Laravel Boost, install with `--agent boost` and then run `php artisan boost:update`. Boost merges the core rules into the instructions it generates for every agent you have configured, and installs the skill, which holds the rest and loads on demand.

Commit the generated files. Rules only help if the whole team — and every agent session — shares them.

## The Claude Code Skill

The rules tell an agent *what* the conventions are. The skill tells it *how to work* with them. It contains a decision table for where each piece of logic belongs, a step-by-step workflow for building a feature, a safe workflow for refactoring, a review checklist grouped by severity, and the full rule set as reference files it reads only when the task needs them.

Install it as a Claude Code plugin:

```
/plugin install clean-code-in-laravel --marketplace ahmadmayahi/clean-code-in-laravel
```

On older Claude Code versions, add the marketplace first and then install:

```
/plugin marketplace add ahmadmayahi/clean-code-in-laravel
/plugin install clean-code-in-laravel@clean-code-in-laravel
```

The installer above also offers the skill, and copies it into `.claude/skills/` (and `.cursor/skills/`, `.github/skills/`, and so on for the other tools you pick), so it lives in your repository alongside the rules and every teammate gets it automatically.

Claude uses the skill on its own whenever a task involves Laravel controllers, Actions, models, jobs, Form Requests, Policies, migrations, or tests. You can also call it directly:

```
/clean-code-in-laravel build a cancellation endpoint for orders with a refund
/clean-code-in-laravel refactor app/Http/Controllers/CheckoutController.php
/clean-code-in-laravel review app/Actions/Order
```

The review mode is the one I use most. Point it at a pull request's files and it reports what must be fixed (missing authorization, unvalidated input, N+1 queries, non-idempotent jobs), what should be fixed (business logic in the wrong place, magic strings, outdated patterns), and what to consider — each with a file, a line, and a concrete fix.

## Enforce What You Can Automatically

Written rules are suggestions. Agents follow them most of the time, not all of the time. Anything that matters should also be enforced by a tool that cannot be talked out of it.

### Format on Every Edit

Claude Code [hooks](https://code.claude.com/docs/en/hooks) run shell commands at fixed points in a session. This one runs Pint after every file the agent edits, so formatting never reaches review:

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          { "type": "command", "command": "vendor/bin/pint --dirty --quiet" }
        ]
      }
    ]
  }
}
```

Put it in `.claude/settings.json` and commit it.

### Turn Conventions Into Architecture Tests

[Pest's architecture testing](https://pestphp.com/docs/arch-testing) turns conventions into failing tests. When an agent — or a teammate — breaks a rule, the test suite says so:

```php
arch()->preset()->laravel();

arch('debugging functions are not committed')
    ->expect(['dd', 'dump', 'ray', 'var_dump'])
    ->not->toBeUsed();

arch('actions are named and shaped consistently')
    ->expect('App\Actions')
    ->toBeClasses()
    ->toHaveSuffix('Action')
    ->toHaveMethod('execute');

arch('DTOs are immutable')
    ->expect('App\DataTransferObjects')
    ->toBeFinal()
    ->toBeReadonly();

arch('controllers do not talk to the database directly')
    ->expect('App\Http\Controllers')
    ->not->toUse('Illuminate\Support\Facades\DB');

arch('env() is only called in config files')
    ->expect('env')
    ->not->toBeUsedIn('App');
```

These tests run in milliseconds. They are the cheapest code review you will ever get.

### Static Analysis and Tests in the Loop

Tell the agent to run Pint, Larastan, and your tests before it reports a task as done. The book's rules already do this, but it is worth repeating in your own `CLAUDE.md` in one line:

```markdown
Before finishing any task, run `vendor/bin/pint --dirty`, `vendor/bin/phpstan analyse`, and `php artisan test --compact`, and fix what they report.
```

## Writing Your Own Rules

The book's rules are a starting point. Your team will have its own decisions — maybe you use the `Job` suffix, maybe you skip DTOs for small features, maybe you have a house style for API errors. Add those.

Good rules share a few traits:

- **Specific and checkable.** "Keep controllers clean" is useless. "Controllers have at most the seven resource methods; anything else is a new invokable controller" is a rule.
- **Positive where possible.** Tell the agent what to do, not just what to avoid. "Use `Rule::enum(OrderStatus::class)`" beats "do not hard-code statuses."
- **Anchored to an example.** "Follow the structure of `app/Actions/Order/PlaceOrderAction.php`" carries more information than a paragraph of description.
- **Short.** Agents follow ten clear rules better than a hundred vague ones. If the always-loaded file grows past a page, move topic rules into path-scoped files.
- **Maintained.** When the agent makes the same mistake twice, the fix is a new line in the rules, not a longer prompt next time.

Treat your rules like code. Review changes to them in pull requests. Delete rules that no longer apply. Keep them in sync with what the team actually does — a rule that contradicts the codebase confuses the agent more than no rule at all.

## Summary

- Agents start every session without your conventions. Write them down where every agent reads them: always-loaded files (`CLAUDE.md`, `AGENTS.md`), path-scoped rules, and skills.
- Install this book's conventions into any Laravel project with `curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash`. The installer asks which tools you use and whether to add the skill, with Claude Code and Cursor as the defaults, and writes the rules in each tool's format. It supports Claude Code, Cursor, Copilot, Windsurf/Devin, Junie, Codex and other `AGENTS.md` agents, Gemini, and Laravel Boost.
- Install the Claude Code skill with `/plugin install clean-code-in-laravel --marketplace ahmadmayahi/clean-code-in-laravel`. Use it to build features, refactor safely, and review code against the book.
- Laravel Boost and these rules complement each other. Boost teaches the agent Laravel. The rules teach it your team's way of using Laravel.
- Enforce what matters with tools: hooks that run Pint after every edit, Pest architecture tests for structural conventions, and Larastan and your test suite before any task is called done.
- Write your own rules to be specific, positive, anchored to examples, and short. When an agent repeats a mistake, fix the rules.

## References

- [AI Rules for Clean Code in Laravel](https://github.com/ahmadmayahi/clean-code-in-laravel/tree/main/ai-rules) — this book's repository
- [Agent Skills](https://code.claude.com/docs/en/skills) — Claude Code Documentation
- [Memory and Rules](https://code.claude.com/docs/en/memory) — Claude Code Documentation
- [Hooks](https://code.claude.com/docs/en/hooks) — Claude Code Documentation
- [Plugin Marketplaces](https://code.claude.com/docs/en/plugin-marketplaces) — Claude Code Documentation
- [Laravel Boost](https://laravel.com/docs/boost) — Laravel Documentation
- [AGENTS.md](https://agents.md/) — An open format for guiding coding agents
- [Rules](https://cursor.com/docs/context/rules) — Cursor Documentation
- [Adding Repository Custom Instructions](https://docs.github.com/en/copilot/how-tos/configure-custom-instructions/add-repository-instructions) — GitHub Docs
- [Architecture Testing](https://pestphp.com/docs/arch-testing) — Pest Documentation
