---
description: Queued jobs, idempotency, retries, job middleware, unique jobs, queue workers, Supervisor, and Horizon
globs: app/Jobs/**/*.php, app/Listeners/**/*.php, config/queue.php, config/horizon.php, routes/console.php
alwaysApply: false
---

# Jobs and Queue Workers

## Writing jobs

1. Implement `ShouldQueue` and use the single `Illuminate\Foundation\Queue\Queueable` trait.
2. Constructor receives data only (models, IDs, scalars, DTOs). Services are injected into `handle()`.
3. Pass IDs or models (serialized as identifiers), not large collections, file contents, or closures.
4. Configure with attributes: `#[Queue('payments')]`, `#[Tries(5)]`, `#[Backoff(60)]` (or `[10, 60, 300]`), `#[Timeout(120)]`, `#[MaxExceptions(2)]`, `#[UniqueFor(3600)]`.
5. Make every job idempotent: guard at the top of `handle()` (`if ($this->order->isPaid()) { return; }`) and prefer `updateOrCreate()` / `upsert()` over `create()`.
6. Implement `failed(Throwable $e)` to notify someone when a job permanently fails.
7. Dispatch inside transactions with `->afterCommit()` (or set `after_commit` on the connection).
8. Make jobs self-contained: capture values that can change between dispatch and execution (exchange rates, feature flags, commit hashes) at dispatch time.
9. One job, one task. Compose with `Bus::chain([...])` for ordered steps and `Bus::batch([...])` for parallel work with `then`/`catch`/`finally`.
10. Business logic lives in Actions; a job may simply call an Action.
11. No mutable static state — workers reuse the process across jobs.

```php
#[Queue('payments')]
#[Tries(5)]
#[Backoff([10, 60, 300])]
final class ProcessOrderPayment implements ShouldQueue
{
    use Queueable;

    public function __construct(
        public readonly Order $order,
    ) {}

    public function handle(PaymentGateway $gateway): void
    {
        if ($this->order->isPaid()) {
            return;
        }

        $gateway->charge($this->order);
    }

    public function failed(Throwable $exception): void
    {
        $this->order->user->notify(new PaymentFailedNotification($this->order));
    }
}
```

## Retries and releases

- When a precondition is not met or a rate limit is hit, `$this->release($seconds)` instead of throwing.
- Each release consumes an attempt; when you expect many releases use `retryUntil(): DateTime` instead of `#[Tries]`.
- Distributed limits across workers: `Redis::throttle('key')->allow(10)->every(60)->then(...)` (rate) and `Redis::funnel('key')->limit(3)->then(...)` (concurrency); release when the lock is not acquired.
- Do not catch and swallow exceptions in `handle()` — let the job fail so it retries and surfaces in `failed_jobs`/Horizon.

## Job middleware

Keep cross-cutting concerns out of `handle()` with `middleware(): array`:

- `new WithoutOverlapping($this->order->id)` — exclusive execution per key.
- `new RateLimited('stripe')` / `RateLimitedWithRedis` — named limiter from `RateLimiter::for()`.
- `new ThrottlesExceptions(10, 5 * 60)` — back off after repeated failures from an external service.
- `Skip::when(...)` / `Skip::unless(...)` — skip without failing.
- `FailOnException([AuthorizationException::class])` — fail immediately on non-retryable errors.
- Custom middleware lives in `app/Jobs/Middleware`.

## Unique jobs

- `ShouldBeUnique` (+ `uniqueId()`, `#[UniqueFor]`) discards duplicates at dispatch time — use for reports and syncs.
- `ShouldBeUniqueUntilProcessing` releases the lock when processing starts.
- `WithoutOverlapping` queues duplicates but runs them one at a time. Combine both when you need both guarantees.

## Organization and choice

- Organize by domain: `app/Jobs/Order/ProcessOrderPayment.php`.
- Action = synchronous, returns a value. Job = asynchronous, returns nothing. Listener = reacts to an event that already happened. A common flow: Action does the core work, then dispatches jobs or events.
- Listeners that do slow work implement `ShouldQueue`.

## Testing

- `Queue::fake()` / `Bus::fake()` and `Queue::assertPushed(ProcessOrderPayment::class, fn ($job) => $job->order->is($order))`.
- Test job logic by instantiating the job and calling `handle()` with real or faked dependencies.

## Workers and infrastructure

- Use Redis in production (required for Horizon). The `database` driver is acceptable for low traffic; never use `sync` in production.
- `queue:work` in production; `queue:listen` only locally.
- Always set `--tries`, `--timeout`, and `--max-jobs` or `--max-time`. `retry_after` (connection config) must be longer than `--timeout`.
- Keep workers alive with Supervisor (or Horizon under Supervisor); `stopwaitsecs` must exceed the longest job timeout.
- Separate queues by priority (`payments`, `default`, `emails`) with dedicated workers or Horizon supervisors.
- Prefer Horizon: code-driven `config/horizon.php` environments and supervisors, `auto` balancing, metrics, long-wait notifications (`waits`), silenced noisy jobs.
- Restart workers on every deploy: `php artisan queue:restart` or `php artisan horizon:terminate`.
- Monitor wait times (Horizon, Pulse, Nightwatch); scale workers when jobs wait too long.
