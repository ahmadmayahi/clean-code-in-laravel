<p align="center">
  <img src="cover.png" alt="Clean Code in Laravel" width="200">
</p>

<h1 align="center">Clean Code in Laravel</h1>

<p align="center">
  A practical guide to writing maintainable, readable Laravel applications using PHP 8.5 and Laravel 13 — and to keeping them clean when AI writes half the code.
</p>

<p align="center">
  <a href="https://mayahi.net/books/clean-code-in-laravel"><img src="https://img.shields.io/badge/Read_Online-mayahi.net-blue?style=flat-square" alt="Read Online"></a>
  <a href="https://github.com/ahmadmayahi/clean-code-in-laravel/stargazers"><img src="https://img.shields.io/github/stars/ahmadmayahi/clean-code-in-laravel?style=flat-square&color=yellow" alt="Stars"></a>
  <a href="https://github.com/ahmadmayahi/clean-code-in-laravel/network/members"><img src="https://img.shields.io/github/forks/ahmadmayahi/clean-code-in-laravel?style=flat-square" alt="Forks"></a>
  <img src="https://img.shields.io/badge/Laravel-13.44-FF2D20?style=flat-square&logo=laravel&logoColor=white" alt="Laravel 13">
  <img src="https://img.shields.io/badge/PHP-8.5-777BB4?style=flat-square&logo=php&logoColor=white" alt="PHP 8.5">
  <a href="https://creativecommons.org/licenses/by-nc-nd/4.0/"><img src="https://img.shields.io/badge/License-CC_BY--NC--ND_4.0-lightgrey?style=flat-square" alt="License"></a>
</p>

## Table of Contents

### Introduction
- [Preface](00-intro/001-preface.md)
- [About the Author](00-intro/000-about-the-author.md)
- [Contributing](00-intro/002-contributing.md)
- [What's New in This Edition](00-intro/003-whats-new.md)

### Part 1 — Think Clean
1. [The Philosophy of Simplicity](01-think-clean/001-the-philosophy-of-simplicity.md)
2. [Naming Conventions](01-think-clean/002-naming-conventions.md)
3. [Code Quality and Automation](01-think-clean/003-code-quality-and-automation.md)
4. [Dependency Injection](01-think-clean/004-dependency-injection.md)

### Part 2 — Write Clean
5. [Controllers](02-write-clean/001-controllers.md)
6. [Actions](02-write-clean/002-actions.md)
7. [Data Transfer Objects](02-write-clean/003-data-transfer-objects.md)
8. [Organizing Your Application](02-write-clean/004-organizing-your-application.md)
9. [Form Requests and Validation](02-write-clean/005-form-requests-and-validation.md)
10. [View Models](02-write-clean/006-view-models.md)
11. [Jobs](02-write-clean/007-jobs.md)
12. [Pipelines](02-write-clean/008-pipelines.md)
13. [APIs](02-write-clean/009-apis.md)
14. [Webhooks](02-write-clean/010-webhooks.md)
15. [Rate Limiting](02-write-clean/011-rate-limiting.md)
16. [Authorization](02-write-clean/012-authorization.md)

### Part 3 — Model Clean
17. [Eloquent Models Done Right](03-model-clean/001-eloquent-models-done-right.md)
18. [Custom Query Builders and Collections](03-model-clean/002-custom-query-builders-and-collections.md)
19. [Enums, Value Objects, and Type Safety](03-model-clean/003-enums-value-objects-and-type-safety.md)
20. [The State Pattern](03-model-clean/004-the-state-pattern.md)
21. [Database Best Practices](03-model-clean/005-database-best-practices.md)

### Part 4 — Ship Clean
22. [The Art of Testing](04-ship-clean/001-the-art-of-testing.md)
23. [Queue Workers](04-ship-clean/002-queue-workers.md)
24. [Packages](04-ship-clean/003-packages.md)
25. [Security](04-ship-clean/004-security.md)
26. [Deployments](04-ship-clean/005-deployments.md)
27. [AI Observability with Spectra](04-ship-clean/006-ai-observability-with-spectra.md)

### Bonus — Clean Code in the AI Era
28. [Why Clean Code Still Matters](05-clean-code-in-the-ai-era/001-why-clean-code-still-matters.md)
29. [Teaching AI Your Conventions](05-clean-code-in-the-ai-era/002-teaching-ai-your-conventions.md)

### Afterword
- [Thank You](06-outro/001-thank-you.md)

## Use the Book With Your AI Agents

Every convention in this book is available as instructions for AI coding agents.

**AI rules** — install them into any Laravel project. The installer asks which tools you use (Claude Code and Cursor by default; also GitHub Copilot, Windsurf/Devin, Junie, Codex and other `AGENTS.md` agents, Gemini, and Laravel Boost) and whether to add the Clean Code in Laravel skill, then writes everything in each tool's format:

```bash
curl -fsSL https://mayahi.net/laravel/ai-rules.sh | bash
```

Skip the questions with flags, for example `bash -s -- --agent claude,cursor --skills all`. See [`ai-rules/`](ai-rules/README.md) for every option.

**Claude Code skill** — build features, refactor safely, and review code against the book:

```
/plugin install clean-code-in-laravel --marketplace ahmadmayahi/clean-code-in-laravel
```

On older Claude Code versions, run `/plugin marketplace add ahmadmayahi/clean-code-in-laravel` and then `/plugin install clean-code-in-laravel@clean-code-in-laravel`. Then ask Claude to `/clean-code-in-laravel review app/Http/Controllers`.

## About

This book covers real patterns from real Laravel applications. Every chapter addresses a problem I have seen in production and every solution is something I actually use.

Topics include thin controllers, Actions, DTOs, Form Requests, View Models, Pipelines, Eloquent best practices, the State Pattern, testing strategies, queue management, dependency security, deployment workflows, AI observability, and writing clean code with AI agents.

## Contributing

Found a typo, unclear explanation, or something that could be better? Contributions are welcome.

1. Fork this repository
2. Edit the relevant `.md` file
3. Submit a pull request

You can also click the **Edit on GitHub** button on any chapter page at [mayahi.net](https://mayahi.net/books/clean-code-in-laravel) to jump directly to the file.

## Author

**Ahmad Mayahi** — [mayahi.net](https://mayahi.net)

## License

This work is licensed under [Creative Commons Attribution-NonCommercial-NoDerivatives 4.0 International](https://creativecommons.org/licenses/by-nc-nd/4.0/).

You are free to read and share this book. You may not use it commercially or create derivative works without permission.
