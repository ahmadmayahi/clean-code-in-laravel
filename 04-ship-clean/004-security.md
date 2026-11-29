Most Laravel applications are not breached through clever exploits. They are breached through boring, predictable gaps: a package with a published vulnerability that nobody updated, an API key committed to Git six months ago, `APP_DEBUG=true` on a production server, an endpoint that forgot to check who owns the order.

The earlier chapters already handle the application side. [Authorization](/books/clean-code-in-laravel/authorization) decides who may do what. [Form Requests](/books/clean-code-in-laravel/form-requests-and-validation) reject bad input. [Rate limiting](/books/clean-code-in-laravel/rate-limiting) stops brute force. [Webhooks](/books/clean-code-in-laravel/webhooks) verify signatures. This chapter covers the part that happens around your code: the dependencies you ship, the pipeline that ships them, the secrets they need, and the configuration they run with.

The theme is the same as everywhere else in this book. Do not rely on someone remembering. Automate the check, and make failures impossible to ignore.

## Your Dependencies Are Your Attack Surface

Open your `composer.lock` and count the packages. A fresh Laravel application has well over a hundred. Add Horizon, Sanctum, a few Spatie packages, and an SDK or two, and you are past two hundred. Your `package-lock.json` is usually much bigger.

You wrote none of that code, but you ship all of it. When a vulnerability is published for one of those packages, your application is vulnerable too — whether or not you ever heard of the package. Most of them are transitive dependencies: packages your packages depend on.

The good news is that vulnerabilities in public packages are published in advisory databases, and both Composer and npm can check your lock files against them in seconds. The bad news is that nobody runs those checks by hand. So we will make the machine do it.

## Auditing Dependencies

Composer has a built-in audit command:

```bash
composer audit
```

It checks every installed package against the security advisories published on Packagist and the GitHub Advisory Database, and exits with a non-zero status when it finds one. A few options matter in practice:

- **`--locked`** audits the lock file instead of the `vendor/` directory. Use it in CI, where you do not want to install dependencies just to audit them.
- **`--no-dev`** skips `require-dev` packages. Production risk lives in production dependencies, but auditing dev tools too is cheap.
- **`--abandoned=fail`** treats abandoned packages as a failure instead of a warning. An abandoned package will never receive a security fix.
- **`--format=json`** gives you machine-readable output for reports.

Composer also runs an audit automatically after `composer require` and `composer update`, so you see new advisories the moment you touch your dependencies.

The frontend has the same tool:

```bash
npm audit --omit=dev
```

The `--omit=dev` flag limits the audit to packages that end up in the browser. A vulnerable build tool on your laptop is a different risk from a vulnerable library in your users' browsers.

Sometimes an advisory does not apply to you — the vulnerable function is never called, or there is no fixed version yet and you have mitigated it another way. Do not silence the whole audit. Ignore that one advisory, with a written reason, in `composer.json`:

```json
{
    "config": {
        "audit": {
            "ignore": {
                "CVE-2026-12345": "Only affects the XML driver, which we do not use. Remove when 3.2 is out."
            }
        }
    }
}
```

The reason is for the next developer — and for you in six months, wondering why the advisory is still there.

## Running Audits in CI

An audit you run when you remember is an audit you do not run. Put it in a GitHub Actions workflow with three triggers:

```yaml
name: security audit

on:
  pull_request:
    branches: [ main, staging ]
  schedule:
    # Every six hours, in UTC. Scheduled runs audit the default branch.
    - cron: '43 */6 * * *'
  workflow_dispatch:
  workflow_call:

permissions:
  contents: read

concurrency:
  group: security-audit-${{ github.ref }}
  cancel-in-progress: true

jobs:
  composer:
    runs-on: ubuntu-latest
    outputs:
      report: ${{ steps.audit.outputs.report }}
    steps:
      - uses: actions/checkout@v7

      - name: Setup PHP
        uses: shivammathur/setup-php@v2
        with:
          php-version: '8.5'

      - name: Composer Audit
        id: audit
        run: |
          set +e
          composer audit --locked --no-ansi > "$RUNNER_TEMP/audit.txt" 2>&1
          status=$?
          set -e
          cat "$RUNNER_TEMP/audit.txt"
          { echo 'report<<AUDIT_REPORT'; cat "$RUNNER_TEMP/audit.txt"; echo 'AUDIT_REPORT'; } >> "$GITHUB_OUTPUT"
          exit $status

  npm:
    runs-on: ubuntu-latest
    outputs:
      report: ${{ steps.audit.outputs.report }}
    steps:
      - uses: actions/checkout@v7

      - name: Setup Node
        uses: actions/setup-node@v7
        with:
          node-version: '22'
          cache: 'npm'

      - name: NPM Audit
        id: audit
        run: |
          set +e
          npm audit --omit=dev --no-color > "$RUNNER_TEMP/audit.txt" 2>&1
          status=$?
          set -e
          cat "$RUNNER_TEMP/audit.txt"
          { echo 'report<<AUDIT_REPORT'; cat "$RUNNER_TEMP/audit.txt"; echo 'AUDIT_REPORT'; } >> "$GITHUB_OUTPUT"
          exit $status
```

Every decision in this file is deliberate:

- **On pull requests**, the audit blocks a change that adds or upgrades to a vulnerable package. The problem is caught before it is merged, by the person who caused it.
- **On a schedule**, the audit catches the case pull requests cannot: new advisories for code that has not changed. Your lock file is the same as yesterday, but the world learned something new about one of its packages overnight. Every six hours is frequent enough to matter and cheap enough to forget about. The odd minute (`43`) avoids the top of the hour, when GitHub's scheduler is busiest.
- **`workflow_dispatch`** lets you run it on demand — after a big advisory makes the news, for example.
- **`workflow_call`** lets other workflows reuse it. We will use that to block deployments in a moment.
- **`permissions: contents: read`** gives the job the least access it needs. A workflow that only reads code should not be able to push to it.
- **Capturing the output** into a job output, instead of just failing, means the next job can turn the findings into something a human will actually read.

## Turning Findings Into Issues

A red scheduled run is easy to miss. Nobody watches the Actions tab, and a failure email at 4am gets archived with the rest. What you want is a single, visible, assignable record of the problem that stays open until it is fixed.

Add a third job that reports each ecosystem's result as a GitHub issue:

```yaml
  report:
    needs: [composer, npm]
    if: ${{ !cancelled() && (github.event_name == 'schedule' || github.event_name == 'workflow_dispatch') }}
    runs-on: ubuntu-latest
    permissions:
      contents: read
      issues: write
    strategy:
      fail-fast: false
      matrix:
        include:
          - ecosystem: Composer
            result: ${{ needs.composer.result }}
            report: ${{ needs.composer.outputs.report }}
          - ecosystem: npm
            result: ${{ needs.npm.result }}
            report: ${{ needs.npm.outputs.report }}
    steps:
      - uses: actions/checkout@v7
        with:
          sparse-checkout: .github/actions

      - uses: ./.github/actions/sync-issue
        with:
          title: ${{ matrix.ecosystem }} audit found vulnerabilities
          intro: The scheduled ${{ matrix.ecosystem }} audit on `${{ github.ref_name }}` found vulnerabilities.
          result: ${{ matrix.result }}
          report: ${{ matrix.report }}
          token: ${{ github.token }}
```

The job only runs for scheduled and manual runs. On a pull request, the failing check on the pull request itself is the report.

The `sync-issue` action is a small composite action that lives in the repository at `.github/actions/sync-issue/action.yml`. Its job is to keep exactly one open issue per title, and to keep it honest:

````yaml
name: Sync a report issue
description: >-
  Keeps one open issue with the given title. A failed check creates it, a repeated failure
  with the same report leaves it alone, changed findings update it with one comment, and
  a passing check closes it.

inputs:
  title: { description: Exact title of the issue to keep., required: true }
  intro: { description: One sentence placed above the report., required: true }
  result: { description: The checking job's result., required: true }
  report: { description: The checking job's output., required: false, default: '' }
  token: { description: Token with issues write permission., required: true }

runs:
  using: composite
  steps:
    - name: Open, update or close the issue
      shell: bash
      env:
        GH_TOKEN: ${{ inputs.token }}
        GH_REPO: ${{ github.repository }}
        TITLE: ${{ inputs.title }}
        INTRO: ${{ inputs.intro }}
        RESULT: ${{ inputs.result }}
        REPORT: ${{ inputs.report }}
        RUN_URL: ${{ github.server_url }}/${{ github.repository }}/actions/runs/${{ github.run_id }}
      run: |
        issue="$(gh issue list --state open --limit 200 --json number,title,body \
          --jq "[.[] | select(.title == \"$TITLE\")][0] // empty")"
        number="$(jq -r '.number // empty' <<< "$issue")"

        if [ "$RESULT" = success ]; then
          if [ -n "$number" ]; then
            gh issue close "$number" --comment "The check passed again: $RUN_URL"
          fi
          exit 0
        fi

        if [ -z "$REPORT" ]; then
          REPORT="The job ended with status '$RESULT' before producing a report. See the run."
        fi
        fingerprint="$(printf '%s' "$REPORT" | sha256sum | cut -c1-16)"
        body="$(printf '<!-- report-fingerprint: %s -->\n%s Latest run: %s\n\n```\n%s\n```\n' \
          "$fingerprint" "$INTRO" "$RUN_URL" "$(head -c 60000 <<< "$REPORT")")"

        if [ -z "$number" ]; then
          gh issue create --title "$TITLE" --body "$body"
        elif jq -e --arg fingerprint "$fingerprint" \
          '.body | contains("<!-- report-fingerprint: \($fingerprint) -->")' <<< "$issue" > /dev/null; then
          echo "Issue #$number already reports these findings."
        else
          gh issue edit "$number" --body "$body"
          gh issue comment "$number" --body "The findings changed: $RUN_URL"
        fi
````

The behavior is what makes this pleasant to live with:

- **A failed audit opens an issue** with the full report and a link to the run. Assign it, discuss it, link the fix to it.
- **The same failure four times a day does not create four issues.** The report is fingerprinted with a hash, and an unchanged report leaves the issue alone. No noise.
- **Changed findings update the issue and add one comment**, so subscribers get notified when something new appears — and only then.
- **A passing audit closes the issue** with a link to the green run. Nobody has to remember to clean up.

Because the action takes a generic title, report, and result, you can reuse it for any scheduled check. A daily `composer outdated --locked --direct --strict` job and an `npm outdated` job can feed the same action with a "packages have updates available" title, giving you one tidy issue that tracks how far behind your dependencies are.

## Blocking Deployments on a Failed Audit

If a deployment goes out while a known vulnerability is in the lock file, the audit did its job and nobody listened. Make the audit a gate. Because the workflow supports `workflow_call`, a deploy workflow can run it as a required job:

```yaml
name: deploy staging

on:
  push:
    branches: [ staging ]

jobs:
  tests:
    uses: ./.github/workflows/tests.yml
    secrets: inherit

  security-audit:
    uses: ./.github/workflows/security_audit.yml
    secrets: inherit

  deploy:
    runs-on: ubuntu-latest
    needs: [ tests, security-audit ]
    steps:
      - name: Deploy to staging
        run: curl -sS -X POST "${{ secrets.DEPLOY_HOOK_URL_STAGING }}"
```

The `deploy` job only runs when every job in `needs` succeeds. Add Pint, PHPStan, and Rector from [Code Quality and Automation](/books/clean-code-in-laravel/code-quality-and-automation) to the same list, and the only way to ship is to ship clean.

## Keeping Dependencies Up to Date

Audits tell you when something is already broken. Regular updates keep you from getting there. The longer you wait, the bigger and scarier each update becomes, and the more likely you are to be stuck on a vulnerable version when an advisory lands.

GitHub's Dependabot can open pull requests for you. Configure it for every ecosystem in the repository — including GitHub Actions themselves:

```yaml
# .github/dependabot.yml
version: 2
updates:
  - package-ecosystem: composer
    directory: /
    schedule:
      interval: weekly
    groups:
      laravel:
        patterns: ['laravel/*']

  - package-ecosystem: npm
    directory: /
    schedule:
      interval: weekly

  - package-ecosystem: github-actions
    directory: /
    schedule:
      interval: weekly
```

Turn on Dependabot security updates in the repository settings as well. Those pull requests are opened immediately when an advisory affects you, without waiting for the weekly schedule. Each one runs your full CI, so merging a patch release with green checks takes seconds.

## Securing the Pipeline Itself

Your CI pipeline has access to your code, your secrets, and often your production servers. Treat it like production.

**Pin third-party actions to a commit SHA.** A tag like `@v4` is a pointer the action's owner can move. If an attacker compromises a popular action and re-points its tags at malicious code, every workflow that references the tag runs that code on its next run, with access to that workflow's secrets. This has happened. Pin to the full commit SHA and keep the version as a comment, and let Dependabot update both:

```yaml
- uses: shivammathur/setup-php@eb7c497e18156a6bbabfef1d3a82760b9eda3962 # 2.40.0
```

Actions published by GitHub itself (`actions/*`) are lower risk, and many teams keep tags for those. Third-party actions deserve the SHA.

**Default to no permissions.** Set `permissions: {}` or `contents: read` at the top of every workflow, and grant more only to the job that needs it, as the `report` job does with `issues: write`.

**Keep secrets in environments.** GitHub environments let you restrict a secret to one branch and require approval before a job can use it. A production deploy key belongs in a `production` environment that only `main` can reach.

**Never interpolate untrusted input into `run:` scripts.** A pull request title or branch name inside `${{ }}` in a shell command is a script injection waiting to happen. Pass it through `env:` and reference it as a shell variable, the way the `sync-issue` action does with every input.

## Secrets Belong Outside the Repository

Every secret in your Git history is a secret you have to rotate. Not delete — rotate. Deleting the file does not remove it from history, and you have to assume someone has already cloned it.

- Keep `.env` in `.gitignore` and commit an `.env.example` with placeholder values. Every new variable goes in both.
- Turn on GitHub secret scanning and push protection. Push protection blocks a push that contains a recognizable key before it ever reaches the remote.
- Read secrets through `config()`, never `env()`, as [Deployments](/books/clean-code-in-laravel/deployments) explains.
- If your deployment needs the environment file in the repository, encrypt it. `php artisan env:encrypt --env=production` turns `.env.production` into `.env.production.encrypted`, which you can commit, and `php artisan env:decrypt --env=production` restores it on the server with a key that lives outside the repository.

## Production Configuration

A surprising number of incidents are configuration, not code. Check these on every new environment:

- **`APP_DEBUG=false`**. Debug mode shows stack traces, environment variables, and query details to anyone who triggers an error.
- **`APP_ENV=production`**. Packages and your own code use it to decide what is safe to do.
- **HTTPS everywhere**, with `SESSION_SECURE_COOKIE=true` so session cookies are never sent over plain HTTP. If you run behind a load balancer, configure trusted proxies so Laravel knows the original request was secure.
- **CSRF protection stays on.** In Laravel 13 the `PreventRequestForgery` middleware checks both the CSRF token and the request's origin. Exclude routes from it only when you have a reason, such as signed webhook endpoints.
- **Rate limiting on authentication and other sensitive endpoints**, as [Rate Limiting](/books/clean-code-in-laravel/rate-limiting) describes.
- **Admin panels and dashboards** — Horizon, Pulse, Telescope, Spectra — are protected by a gate that rejects everyone except the people who need them.

## The Application Side, Briefly

The rest of the book already covers the most common application-level holes. As a checklist:

- Authorize every endpoint that touches user-owned data with a Policy or `Gate::authorize()`. See [Authorization](/books/clean-code-in-laravel/authorization).
- Validate all input in Form Requests, and write only validated data to your models. Never pass `$request->all()` to `create()` or `update()`.
- Use `#[FailOnUnknownFields]` on API requests with a strict contract, so unexpected fields fail loudly.
- Never build SQL by concatenating user input. Use the query builder or parameter bindings.
- Escape output with `{{ }}` in Blade. Reach for `{!! !!}` only for HTML you trust.
- Verify the signature of every incoming webhook before you process it.
- Scope API tokens with Sanctum abilities, and give each token only what it needs.

## The Security Checklist

1. **Audit Composer and npm dependencies in CI** — on every pull request and on a schedule
2. **Report scheduled findings as issues** — one issue per ecosystem, updated when findings change, closed when they are fixed
3. **Gate deployments on the audit** — reuse the workflow with `workflow_call` and add it to `needs`
4. **Ignore advisories one at a time, with a reason** — never disable the audit
5. **Keep dependencies current** — Dependabot for Composer, npm, and GitHub Actions, plus security updates
6. **Pin third-party actions to a commit SHA** and start every workflow with minimal `permissions`
7. **Keep secrets out of Git** — environments, secret scanning, push protection, `env:encrypt` when needed
8. **Check production configuration** — debug off, HTTPS, secure cookies, CSRF on, dashboards behind a gate

## Summary

- Your dependencies are your attack surface. Most of the code you ship is not yours, and most of it arrives through transitive dependencies you never chose directly.
- `composer audit` and `npm audit --omit=dev` check your lock files against public advisory databases in seconds. Use `--locked` in CI and `--abandoned=fail` to catch packages that will never be fixed.
- Run audits on pull requests to stop new problems, and on a schedule to catch new advisories for code that has not changed.
- Turn scheduled failures into a single GitHub issue per ecosystem. Fingerprint the report so repeated failures stay quiet, update the issue when findings change, and close it automatically when the audit passes.
- Make the audit a required job for deployments with `workflow_call` and `needs`, next to your tests and static analysis.
- Ignore individual advisories with a written reason in `composer.json` instead of turning the audit off.
- Keep dependencies current with Dependabot, including GitHub Actions, and turn on security updates.
- Secure the pipeline: pin third-party actions to a commit SHA, default to minimal permissions, keep secrets in environments, and never interpolate untrusted input into scripts.
- Keep secrets out of Git, and get production configuration right: debug off, HTTPS, secure cookies, CSRF protection, and dashboards behind a gate.

## References

- [Composer audit](https://getcomposer.org/doc/03-cli.md#audit) — Composer Documentation
- [npm audit](https://docs.npmjs.com/cli/commands/npm-audit) — npm Documentation
- [GitHub Advisory Database](https://github.com/advisories) — GitHub
- [Configuring Dependabot version updates](https://docs.github.com/en/code-security/dependabot/dependabot-version-updates/configuration-options-for-the-dependabot.yml-file) — GitHub Docs
- [Security hardening for GitHub Actions](https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions) — GitHub Docs
- [Reusing workflows](https://docs.github.com/en/actions/sharing-automations/reusing-workflows) — GitHub Docs
- [Secret scanning](https://docs.github.com/en/code-security/secret-scanning/introduction/about-secret-scanning) — GitHub Docs
- [Encrypting environment files](https://laravel.com/docs/configuration#encrypting-environment-files) — Laravel Documentation
- [CSRF Protection](https://laravel.com/docs/csrf) — Laravel Documentation
