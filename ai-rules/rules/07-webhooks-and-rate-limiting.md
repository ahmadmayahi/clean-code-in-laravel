---
description: Receiving and sending webhooks safely, and rate limiting routes, application code, and queued jobs
globs: app/Webhooks/**/*.php, config/webhook-client.php, config/webhook-server.php, app/Providers/**/*.php, routes/**/*.php, bootstrap/app.php
alwaysApply: false
---

# Webhooks and Rate Limiting

## Receiving webhooks (`spatie/laravel-webhook-client`)

1. Always verify signatures with a `SignatureValidator` — never skip, not even locally.
2. Filter irrelevant events early with a `WebhookProfile`.
3. Respond fast and process asynchronously in a queued `ProcessWebhookJob`.
4. Make processing idempotent (event IDs, `updateOrCreate`, status guards) — senders retry.
5. The processing job is a router: map the event type to an Action; no business logic inside the job.
6. Let failures throw so the job retries; do not swallow exceptions.
7. Set `delete_after_days` to prune stored calls.
8. Keep webhook classes together in `app/Webhooks/` (validators, profiles, jobs).

## Sending webhooks (`spatie/laravel-webhook-server`)

- Wrap sending in one Service (`PartnerWebhookSender`) so payloads, signing secrets, and retry settings are consistent.
- Always sign payloads (HMAC-SHA256) and send asynchronously.
- Configure retries with exponential backoff.
- Listen for `WebhookCallSucceededEvent` / `FinalWebhookCallFailedEvent` to monitor delivery and alert on permanent failures.
- Test both sides: forged signatures are rejected, profiles filter, jobs delegate to the right Action, outgoing calls are faked/asserted.

## Rate limiting HTTP routes

- Apply limits where abuse has consequences: login, password reset, payments, public APIs, expensive endpoints. Not every route.
- Define named limiters with `RateLimiter::for('api', fn (Request $request) => Limit::perMinute(60)->by($request->user()?->id ?: $request->ip()))` in `AppServiceProvider::boot()` (extract to a `configureRateLimiting()` method as it grows), and attach with `->middleware('throttle:api')`.
- Scope with `->by()`; return different limits per plan; return an array of `Limit`s for layered limits with distinct `by` prefixes.
- Customize the 429 with `->response(...)` only when needed.
- Use response-based limiting (`->after(fn (Response $response) => $response->status() === 404)`) to stop enumeration without punishing normal users.
- Use `$middleware->throttleWithRedis()` in `bootstrap/app.php` when Redis is available.

## Rate limiting in code and jobs

- `RateLimiter::attempt($key, $maxAttempts, fn () => ..., $decaySeconds)` for notifications, emails, and outbound API calls.
- For jobs use `RateLimited`/`RateLimitedWithRedis` job middleware with a named limiter, or `spatie/laravel-rate-limited-job-middleware` (`(new RateLimited())->allow(30)->everySeconds(60)->releaseAfterBackoff($this->attempts())`).
- Use `dontRelease()` to drop jobs that would be stale by the time they retry.
- Rate-limited jobs use `retryUntil()` rather than a fixed `#[Tries]` count.
