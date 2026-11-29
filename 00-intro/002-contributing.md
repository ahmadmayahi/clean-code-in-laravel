This book is open to contributions. If you spot an error, have a better example, or want to add a section that fills a gap, you are welcome to submit a pull request.

## What Makes a Good Contribution

Every chapter in this book follows a pattern: explain *why* a practice matters, then show *how* to apply it in Laravel. A good contribution does the same. It does not just show code — it explains the problem the code solves and why the reader should care.

Before you write, read two or three existing chapters to absorb the tone. The writing is direct, opinionated, and practical. No hedging, no filler, no "it depends" without explaining on what. Sentences are short. Paragraphs get to the point. Code examples use real-world scenarios, not `FooBar` abstractions.

Here is what to aim for:

- **Start with the problem.** Show the messy or naive approach first, then introduce the clean version. The reader should feel the pain before seeing the cure.
- **Explain the why, not just the what.** "Use Actions" is not useful. "Use Actions because they give you a single place to test business logic without HTTP overhead" is.
- **Use Laravel 13 and PHP 8.5.** Constructor property promotion, enums, match expressions, typed properties — use modern PHP. No legacy patterns.
- **Keep examples realistic.** Orders, users, subscriptions, payments — things that exist in real applications.
- **Skip the obvious.** Do not explain what a controller is. The reader already knows Laravel. Explain what makes a controller *clean*.

## What to Contribute

- **Fix errors.** Typos, broken code examples, outdated patterns, wrong Laravel version behavior.
- **Improve examples.** If a code sample could be clearer or more realistic, improve it.
- **Add missing topics.** If a chapter skips something important, add a section. Open an issue first to discuss scope.
- **Update references.** If a linked article has moved or disappeared, find the new URL or a suitable replacement.

## What Not to Contribute

- Do not rewrite existing sections to match a different opinion. The book is opinionated on purpose. If you disagree with a pattern, open an issue for discussion instead of submitting a rewrite.
- Do not add chapters about topics the book intentionally skips. If it is not here, there is probably a reason. Ask first.
- Do not add comments, docblocks, or type annotations to code you did not change. Keep diffs focused.

## Keeping the AI Rules in Sync

The book ships with AI rules in [`ai-rules/rules/`](https://github.com/ahmadmayahi/clean-code-in-laravel/tree/main/ai-rules) and a Claude Code skill in `skills/clean-code-in-laravel/`. When you change a convention in a chapter, update the matching rule file too, so the book and the rules never disagree. The rule files are the source of truth for the skill — after editing one, regenerate the skill's references:

```bash
scripts/sync-skill-references.sh
```

Rules are written for an agent, not a reader: short, imperative, and specific. "Never pass `$request->all()` to `create()`" is a rule. A paragraph explaining mass assignment belongs in the chapter.

## How to Submit

Fork the repository, make your changes, and open a pull request. In the PR description, explain what you changed and why. If you are adding new content, include a brief outline of the section so I can review the direction before the details.
