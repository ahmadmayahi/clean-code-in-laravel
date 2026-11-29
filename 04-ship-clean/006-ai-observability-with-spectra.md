A few years ago, the slowest and most expensive thing in a typical Laravel request was a database query. Today, in many applications, it is a call to an AI model. One chat completion can take ten seconds, cost more than the hosting for the request that triggered it, and return a different answer every time you ask the same question.

That makes AI calls a strange kind of dependency. They are slow, they are billed per use, and they are not deterministic. And most applications treat them like any other HTTP call: fire the request, read the response, move on. Nobody knows what the feature costs until the invoice arrives.

This chapter is about seeing what your AI calls actually do in production, using [Spectra](https://spectraphp.com), an observability package for Laravel. We will install it, attach the right context to every call without cluttering the code, put limits on spending, get alerted when things break, and keep it all fast and cheap to run in production.

## The Most Expensive Dependency You Have

Think about the support chatbot in your application. A customer asks a question. Your code embeds the question, searches your help articles, sends the results and the conversation history to a model, maybe lets the model call a tool to look up the customer's order, and streams the answer back.

That is four or five AI calls for one message. Now ask yourself a few questions about it:

- **What does this feature cost?** Not the whole OpenAI bill. This feature, per day, per message.
- **Who spends the most?** Which user, which team, which customer on the free plan is costing you real money?
- **Which model is slow?** Is the p95 latency of the chat model getting worse, or is it the embedding call?
- **Why did that answer fail?** A customer reports a broken reply from yesterday at 14:02. What did your app send, and what came back?
- **Did the prompt change help?** You shortened the system prompt last week. Are answers cheaper now? Are they worse?

If you cannot answer these questions, you are not running an AI feature. You are hoping one runs. Every other part of your application has monitoring. The part that is slowest, most expensive and least predictable usually has none.

### Why Logs and APM Are Not Enough

The first instinct is to log the calls. Wrap the client, write the prompt and response to a log channel, done. This breaks down quickly. Logs are text. You cannot sum the cost of a feature from a log file, compare two prompt versions, or see which user is burning through tokens, unless you build all of that yourself. And every provider reports usage differently: Anthropic leaves cached tokens out of `input_tokens`, OpenAI nests reasoning tokens inside `completion_tokens_details`, image and audio models bill per image or per minute. Turning those numbers into money means keeping a price list for every model you use and updating it every time a provider changes its prices.

Generic application monitoring tools like [Laravel Pulse](https://laravel.com/docs/pulse) and [Laravel Nightwatch](https://nightwatch.laravel.com) are excellent at what they do. They will tell you that your app made a slow outgoing request to `api.openai.com`, how long it took, and whether it returned a 200. That is useful, but it is the wrong level of detail for this job. They see an HTTP request. They do not see a model, a token count, a price, a conversation, or a prompt version. A 200 response from a streaming endpoint can still be a failed answer, and a fast request can still be the most expensive line on your invoice.

AI calls need monitoring that understands what an AI call is. That is what AI observability means.

## What Spectra Is

Spectra records every call your Laravel application makes to an AI provider and stores what happened: the provider, the model that actually answered, the tokens it used, what it cost, how long it took, whether it failed, and who it was for. It ships with a dashboard to explore all of it, plus budgets, alerts, and tools for measuring answer quality.

I built Spectra because I kept asking those five questions about my own AI features and could not find a tool that answered them from inside the Laravel application itself. I am its creator and maintainer, so weigh my opinions accordingly. Everything in this chapter is based on Spectra 4.4.

The design goal that matters most for clean code is this: in most applications, you do not change your code at all. Spectra watches the HTTP requests your app already sends. Your services and Actions stay exactly as they are, and when you need to add context, you add it in one place.

## Installation

Install the package with Composer, then run the installer:

```bash
composer require spectra-php/laravel-spectra
php artisan spectra:install
```

It publishes `config/spectra.php` and the migrations, and asks whether to run them. Run it again after each upgrade so new migrations are published. Spectra needs MySQL 8.0+ or PostgreSQL 13+, and supports Laravel 12 and 13. If you use text-to-speech models, also install `james-heinrich/getid3`, which Spectra uses to read the audio duration from binary responses.

The configuration file has one master switch, `SPECTRA_ENABLED`. When it is `false`, Spectra does nothing: no interception, no tracking, no database writes.

### Protecting the Dashboard

The dashboard lives at `/spectra`. Out of the box, it only opens in the `local` environment. In every other environment, access goes through a gate called `viewSpectra`, which Spectra defines as local-only unless you define it yourself. A second gate, `manageSpectra`, guards the actions that change things: deleting data, pausing recording, editing budgets, and sending requests from the Playground. It is also local-only by default, so letting someone view the dashboard in production does not let them spend money from it.

Define both in a service provider:

```php
// app/Providers/AppServiceProvider.php
use App\Models\User;
use Illuminate\Support\Facades\Gate;

public function boot(): void
{
    Gate::define('viewSpectra', fn (User $user): bool => $user->isAdmin());
    Gate::define('manageSpectra', fn (User $user): bool => $user->isOwner());
}
```

Treat this dashboard like Horizon or Telescope. It holds your users' prompts and your model's replies, so the gate should be as strict as any admin panel (see [Security](/books/clean-code-in-laravel/security)). The `dashboard.middleware` option adds middleware such as `auth` to its routes, and `SPECTRA_PATH` moves it to another path.

## Automatic Tracking

Once installed, Spectra tracks calls made through:

- **Laravel's HTTP client.** Spectra registers itself as global HTTP client middleware. Any request sent through the `Http` facade to a known provider host and a trackable endpoint (such as `/v1/chat/completions` or `/v1/embeddings`) is recorded.
- **The OpenAI PHP SDK.** When `openai-php/laravel` is installed, Spectra rebinds its client to one whose Guzzle stack runs the same tracking middleware, so every SDK method is covered.
- **Laravel's AI SDK and Prism.** Both [`laravel/ai`](https://laravel.com/docs/ai-sdk) and [Prism](https://prismphp.com) send their requests through Laravel's HTTP client, so they are tracked with no extra setup.

The built-in providers are OpenAI (including Azure OpenAI), Anthropic, Google Gemini, Groq, xAI, OpenRouter, Ollama, Replicate, Cohere, Mistral, fal.ai, Scaleway, ElevenLabs, Together AI, Fireworks AI, DeepInfra, and Cerebras. You can add your own by writing a provider class and registering it in the `providers` section of the config.

Here is an agent built with Laravel's AI SDK. Nothing in it mentions Spectra, and nothing needs to:

```php
// src/Domain/Helpdesk/Agents/SupportAgent.php
namespace Domain\Helpdesk\Agents;

use Laravel\Ai\Attributes\Model;
use Laravel\Ai\Attributes\Provider;
use Laravel\Ai\Contracts\Agent;
use Laravel\Ai\Enums\Lab;
use Laravel\Ai\Promptable;

#[Provider(Lab::Anthropic)]
#[Model('claude-sonnet-4-6')]
class SupportAgent implements Agent
{
    use Promptable;

    public function instructions(): string
    {
        return view('prompts.support-answer')->render();
    }
}
```

Every call this agent makes shows up in Spectra with its provider, model, tokens, cost and latency.

Spectra never consumes a response body your code still needs to read, and your code gets exactly the response it would get without Spectra. Saving a record never throws into your application: if the write fails, the error goes to your exception handler and your user still gets their answer. A connection failure is recorded as a failed call and still thrown to your code, so your own error handling keeps working.

### What Gets Recorded

For every call, Spectra stores:

- **The provider and the model.** Both the model you asked for and the snapshot the provider actually served, which can differ when you use aliases or routers.
- **Usage.** Prompt and completion tokens, normalized across providers so the totals always mean the same thing, with cached tokens, cache writes and reasoning tokens broken out. For media models, the image count, megapixels, seconds, minutes, characters or pages instead.
- **Cost.** Worked out from the usage and a built-in price list (more on that below).
- **Latency and status.** The total latency, the HTTP status, the finish reason, and the provider's error message when it failed.
- **Context.** The signed-in user, the trace it belongs to, and its origin: the queued job class, the Artisan command, or the route pattern (`POST /chats/{chat}`, never the URL with its ids and query string).
- **The payload.** The request and response bodies, subject to your storage, sampling and redaction settings.

A call counts as failed when it got no 2xx status, or when the provider reported an error inside a 200: an async job that ended `failed`, or a stream that broke off halfway. That second case is exactly what a generic HTTP monitor misses.

![A single request in Spectra](/images/books/clean-code-in-laravel/spectra-request-detail.png)

### Streaming and Time to First Token

Chat interfaces stream. Spectra tracks streamed responses through the same clients without reading the stream itself: it reads the events as your code reads them, and records the call when the stream ends, when your code closes it, or when the user stops the reply. It understands server-sent events, newline-delimited JSON (Ollama), and streamed JSON arrays (Gemini).

For streams, Spectra also records the time to the first token. For a chat feature, that number matters more than total latency. A user who sees the first word after 400 milliseconds feels a fast product, even if the full answer takes eight seconds.

One provider quirk worth knowing: when you stream from OpenAI's Chat Completions API, include `'stream_options' => ['include_usage' => true]` in the request. Without it, OpenAI sends no usage in the stream and the call is recorded with zero tokens and zero cost. The Responses API always includes usage.

## The Dashboard

Before we add any context, look at what you already have. Open `/spectra` after a day of traffic.

![Spectra overview dashboard](/images/books/clean-code-in-laravel/spectra-overview.png)

The overview answers "how much AI are we using, and what does it cost?" at a glance: requests, spend, tokens and average latency for the period, media usage, requests over time, the top models, your alert rules and whether they are firing, and a performance card with each model's error rate and its p50, p95 and p99 latency. When calls were recorded at $0 because their model has no price, the spend card tells you how many and which models, so a missing price never hides silently.

From there, the sidebar takes you to the requests list (filter by model, provider, tag, finish reason or trackable type, and sort by cost or latency), traces, conversations, errors grouped by cause, prompts, costs, and per-user analytics. Every list keeps its filters in the URL, so you can send a teammate a link to "all failed `gpt-5.4` calls tagged `support-bot` this week".

One rule holds everywhere in the dashboard, and it is worth remembering when you read the numbers: request counts include failed calls, while cost and latency cover successful calls only. A failed call never adds spend or skews latency.

## Adding Context Without Cluttering Your Code

Automatic tracking tells you that a call happened. To answer "what does this feature cost?" and "who spends the most?", the call needs context: which feature made it, which user or team it was for, which conversation it belongs to, and which prompt version it used.

The question is where to add that context. The wrong answer is the controller. Controllers should stay thin (see [Controllers](/books/clean-code-in-laravel/controllers)), and AI bookkeeping is not an HTTP concern. The right answer is the class that already owns the AI call: the [Action](/books/clean-code-in-laravel/actions) or Service that talks to the model. That class knows what the feature is, which prompt it uses, and who it is working for. Putting the context there keeps it next to the code it describes, and every entry point (a controller, a queued job, an Artisan command) gets it for free.

Here is the Action that answers a support question:

```php
// src/Domain/Helpdesk/Actions/AnswerSupportQuestionAction.php
namespace Domain\Helpdesk\Actions;

use Domain\Helpdesk\Agents\SupportAgent;
use Domain\Helpdesk\Models\Conversation;
use Spectra\Facades\Spectra;

class AnswerSupportQuestionAction
{
    public function __construct(
        private SupportAgent $agent,
    ) {}

    public function execute(Conversation $conversation, string $question): string
    {
        Spectra::forTrackable($conversation->team)
            ->forConversation($conversation, turn: $conversation->userMessageCount());

        return Spectra::withTags(['support-bot'], fn (): string => Spectra::withPrompt(
            'support-answer',
            'v3',
            fn (): string => $this->agent->prompt($question)->text,
        ));
    }
}
```

The controller validates the message, calls `$answerQuestion->execute()`, and returns the reply. It does not know Spectra exists. Each line in the Action does one job, so let us go through them.

### Attribution: Users, Teams and Other Trackables

By default, Spectra links every call to the signed-in user (`tracking.auto_track_user`). In the dashboard, that gives you per-user spend, tokens and latency without any code.

![Per-user analytics in Spectra](/images/books/clean-code-in-laravel/spectra-trackable-detail.png)

In a B2B application, the user is often the wrong unit. You bill teams, so you want to know what each team costs. `Spectra::forTrackable()` attributes every call for the rest of the request or job to any Eloquent model. A trackable you set yourself always wins over the signed-in user. `Spectra::forUser()` does the same for a user, and accepts an id as well as a model.

Spectra stores the trackable as a polymorphic relation, using the model's morph alias. Add the `Spectra\Concerns\HasAiUsage` trait to any model you track, and it gains usage queries and the budget methods we will use later. A billing page can then show a team what it has used this month, straight from Spectra:

```php
$usage = $team->aiUsageThisMonth();

$usage->requestCount;
$usage->totalTokens;
$usage->totalCostInCents;
```

`Spectra::usage()` gives you the same numbers through a query builder when you need to filter: `Spectra::usage()->forTrackable($team)->model('gpt-5.4')->lastDays(7)->totalCostDollars()`.

### Tags, Metadata and Prompt Versions

Tags are plain labels for filtering and grouping: the feature, the experiment, the environment. `Spectra::withTags()` applies tags only to the calls made inside its callback, so one request can tag each of its AI calls differently. Tags nest, they are removed again when the callback ends (even if it throws), and queued jobs dispatched inside the callback inherit them. For tags on every call of a request or job, use `Spectra::addGlobalTags(['production', 'eu-west-1'])`.

Metadata is structured key-value context: a tenant id, a workflow id, an experiment variant. Use it for values with many distinct values, where a tag would be the wrong tool:

```php
Spectra::withMetadata([
    'tenant_id' => $tenant->id,
    'workflow' => 'ticket-triage',
]);
```

Do not put secrets, access tokens or raw personal data in metadata. It is stored as JSON on every call.

`Spectra::withPrompt()` records which prompt template and version a call used. Spectra does not store or manage your prompts. You keep them in Blade views, files, or the database, and tell Spectra which one a call used. The dashboard's Prompts screen then puts the versions side by side, as we will see in the quality section.

All of these are global to the current request, job or command, or scoped to a callback. They never leak: Spectra is a scoped service, reset between queued jobs and between Octane requests. Because the Action sets them itself, a queued job that runs the same Action gets the same context as the controller does. If you need to reset them in a long-running command, call `Spectra::clearGlobals()`.

### Conversations

A chat is many back-and-forth messages. Each turn is one user message and every call made to answer it: the embeddings, the chat call, the tool calls. `Spectra::forConversation()` takes an id or a model and an optional turn number, and applies to every call for the rest of the request or job. The dashboard then groups those calls into a transcript, with what each turn cost and what the conversation has cost so far. The transcript reads the stored prompts and responses, so it needs `store_prompts` and `store_responses`, which are on by default.

### Tracking Calls Spectra Cannot See

Automatic tracking covers known provider hosts and endpoints, through the clients listed above. For everything else, you have three tools.

A request to a proxy or an endpoint Spectra does not know goes through the `withAITracking()` macro, which also takes per-request options: `Http::withAITracking('openai', 'gpt-5.4', ['tags' => ['nightly-digest']])->post(...)`. A Guzzle client of your own gets Spectra's middleware on its handler stack: `$stack->push(GuzzleMiddleware::create('auto'))` detects the provider from the host.

For an SDK with its own HTTP client, such as an in-house Anthropic client your platform team maintains, wrap the call in `Spectra::track()`. The callback receives a `RequestContext`, and everything you set on it is stored with the call:

```php
// src/Domain/Billing/Services/InvoiceExtractor.php
namespace Domain\Billing\Services;

use Domain\Billing\Models\Invoice;
use Platform\Anthropic\Client as AnthropicClient;
use Spectra\Facades\Spectra;
use Spectra\Support\Tracking\RequestContext;

class InvoiceExtractor
{
    public function __construct(
        private AnthropicClient $anthropic,
    ) {}

    /** @return array<string, mixed> */
    public function extract(Invoice $invoice): array
    {
        $response = Spectra::track('anthropic', 'claude-sonnet-4-6', function (RequestContext $ctx) use ($invoice): array {
            $ctx->forTrackable($invoice->team)
                ->addTag('invoice-extraction')
                ->addMetadata('invoice_id', $invoice->id)
                ->usingPrompt('invoice-extraction', 'v2');

            return $this->anthropic->messages([
                'model' => 'claude-sonnet-4-6',
                'max_tokens' => 2048,
                'messages' => [['role' => 'user', 'content' => $invoice->ocrText()]],
            ])->toArray();
        });

        return json_decode($response['content'][0]['text'], true, flags: JSON_THROW_ON_ERROR);
    }
}
```

`track()` returns whatever the callback returns, records a success, or a failure if the callback throws (and rethrows the exception). Return the provider's raw response, as an array or an object with `toArray()`, so Spectra can read the usage from it. If the SDK reports usage separately, set it yourself with `$ctx->setUsage()`.

Use one tracking mechanism per call path. If the call already goes through Laravel's HTTP client or the OpenAI SDK, use the scoped helpers from the previous section instead of wrapping it in `track()`. Spectra merges two records of the same call when the provider returns a response id, but the scoped helpers make the question disappear entirely.

## Traces and Spans

One user action often makes several AI calls. On the requests list, the four calls behind one support answer are four unrelated rows. A trace ties them together. Every call made in the same HTTP request, queued job or Artisan command shares one trace id, and a job dispatched during a request keeps the request's trace. You get this without writing any code. Spectra uses Laravel's [Context](https://laravel.com/docs/context) to carry the trace id into jobs, as hidden context, so it does not end up in your logs.

Open a trace and you see its calls on one timeline, in the order they started, with the cost, calls and tokens per model.

![A trace timeline in Spectra](/images/books/clean-code-in-laravel/spectra-trace-detail.png)

To see your own steps on that timeline, such as the search before the prompt, wrap them in `Spectra::span()`. AI calls made inside a span nest under it:

```php
public function execute(Conversation $conversation, string $question): string
{
    $articles = Spectra::span('retrieve-articles', fn (): Collection => $this->articles->search($question));

    return $this->agent->prompt($this->promptFor($question, $articles))->text;
}
```

Tools the model asks for can be drawn on the timeline too. Run them through `Spectra::tool($name, $callback, $arguments)` to record each tool's arguments, result, duration and whether it threw, or set `SPECTRA_TOOL_SPANS=true` to have Spectra read them from the tool results your agent loop sends back to the model.

For a long-running command that handles many separate items, call `Spectra::newTrace()` at the top of each iteration so each item gets its own trace. `Spectra::currentTraceId()` returns the current trace id, which is handy for logging, and for user feedback, as we will see shortly.

## Costs and Pricing

Cost is the number that gets the most attention, so it is worth understanding how Spectra arrives at it.

Spectra prices every call from a pricing catalog: a JSON file bundled with the package that lists each provider's models, their pricing tiers, and how each one bills. It is read once per process, indexed, cached, and looked up in memory. Pricing a call costs no database query and no network call.

Costs are stored in cents of your reporting currency (`spectra.costs.currency`, default `USD`), with decimal precision, so a call that cost `0.0042` cents is stored as exactly that. Each call stores `prompt_cost`, `completion_cost`, and `total_cost_in_cents`.

![The costs screen in Spectra](/images/books/clean-code-in-laravel/spectra-costs.png)

### More Than Tokens

Text models bill per token, but with several prices: uncached input, cache reads, 5-minute and 1-hour cache writes, audio and image tokens, and output, which includes reasoning tokens. Spectra splits the prompt and the output into those parts and bills each at its own price. That is why it normalizes token counts first: `prompt_tokens` always holds the full prompt, and `completion_tokens` the full output, whatever the provider reported.

Other models bill in other units, and each catalog entry names its own:

- **`image`** for models priced per generated image, such as DALL-E.
- **`megapixel`** for fal.ai FLUX models.
- **`video`** or **`second`** for video models.
- **`minute`** for speech-to-text, priced by audio duration.
- **`characters`** for text-to-speech models priced per million input characters.
- **`page`** for OCR models, **`search`** for rerankers, and **`request`** for flat per-call pricing.

On top of that, Spectra adds fees for built-in tool calls (such as OpenAI's web search) and applies the provider's cost multipliers (such as Anthropic's surcharge for US-only inference). When the provider reports the real cost in the response, as OpenRouter, xAI and DeepInfra do, Spectra uses that figure instead of the catalog estimate.

### Pricing Tiers

The same model can have several prices: `standard`, `batch` (cheaper, slower), `flex`, `priority`, Anthropic's `fast`, OpenAI's `ultrafast`, and `hd` for higher-quality media. Spectra picks the tier in a fixed order: a tier you set yourself, then the tier the provider says it served in the response, then the tier the request asked for, then the provider's `default_tier` from the config, then `standard`. The response wins over the request, so a `priority` request that the provider served at `standard` is priced at `standard`.

When a nightly job uses a provider's Batch API, call `Spectra::withPricingTier('batch')` at the top of its `handle()` method, and every call the job records is priced at the batch rate.

### Keeping Prices Current

A price list is only useful if it is right. Spectra's repository checks the bundled catalog against public price feeds every 24 hours. When a price changes or a new model appears, a maintainer checks the change against the provider's own pricing page and releases it as a patch version. To get new prices, update the package:

```bash
composer update spectra-php/laravel-spectra
```

Then restart your queue workers, Horizon or Octane. Long-running processes load the price index once and keep it in memory (see [Queue Workers](/books/clean-code-in-laravel/queue-workers)).

For prices you need sooner, or prices of your own (a fine-tune, a negotiated rate, a custom provider), point Spectra at a pricing file in the same format:

```env
SPECTRA_PRICING_PATH=resources/spectra/pricing.json
```

```json
{
    "providers": {
        "openai": {
            "models": {
                "ft:gpt-4o:acme:support-v2": {
                    "display_name": "Support Fine-tune v2",
                    "capabilities": ["text"],
                    "tiers": [{ "tier": "standard", "input_price": 300, "output_price": 1200 }]
                }
            }
        }
    }
}
```

Prices are in cents per million tokens. A model in your file replaces the bundled model with the same id, and every other model keeps its bundled price. Commit the file, so every environment bills the same. `php artisan spectra:pricing-sync --dry-run` shows what the public feed would change in your file before it writes anything.

A cost is calculated once, when the call is recorded. If you add a missing price later, the Maintenance screen's Recalculate costs button prices the stored calls again from the current catalog. And when you need a number before a call, `CostCalculator::estimate()` prices a given number of prompt and completion tokens for a provider, model and tier.

## Budgets

Observability tells you what happened. Budgets decide what is allowed to happen. A free-plan user who scripts your chatbot overnight should hit a wall, not your margin.

### Defining a Budget

Any model with the `HasAiUsage` trait can have a budget. The builder takes cost limits in cents, token limits and request-count limits, per day, week, month or lifetime:

```php
// src/Domain/Billing/Actions/ApplyPlanLimitsAction.php
namespace Domain\Billing\Actions;

use Domain\Billing\Enums\Plan;
use Domain\Teams\Models\Team;

class ApplyPlanLimitsAction
{
    public function execute(Team $team, Plan $plan): void
    {
        $team->configureAiBudget()
            ->name("{$plan->label()} plan")
            ->dailyRequestLimit($plan->dailyAiRequests())
            ->monthlyCostLimitInCents($plan->monthlyAiBudgetInCents())
            ->warningThresholdPercentage(75)
            ->criticalThresholdPercentage(90)
            ->hardLimit()
            ->save();
    }
}
```

A hard limit blocks calls once a limit is reached. A soft limit (`->softLimit()`) lets them through and only fires events, which suits internal tools where you want to know, not to stop. You can also restrict a budget to certain providers and models with `allowProviders()` and `allowModels()`. Any call to something outside the list is blocked, whatever the spend.

Notice that the budget lives in an Action, called when a team changes plan. The plan decides the limits. The dashboard can change a budget too (each trackable's page has a Budget card, editable by users the `manageSpectra` gate allows), but when your code saves the budget again, the limits it sets replace the ones set on the card. If budgets should only ever come from code, set `SPECTRA_DASHBOARD_BUDGETS=false`.

In code, `getBudgetStatus()`, `hasExceededBudget()` and `getRemainingBudget()` tell you where a model stands, which is useful for a "you have used 82% of your AI credits" banner.

### Enforcing at the Edge

A limit is enforced before the AI call runs, and the cleanest place for that is the edge of the application: route middleware. The Action should not have to check whether it is allowed to run. Spectra ships the `spectra.budget` middleware for this:

```php
Route::middleware(['auth', 'spectra.budget:anthropic,claude-sonnet-4-6'])
    ->post('/conversations/{conversation}/messages', [SupportMessageController::class, 'store']);
```

When the budget is used up and the limit is hard, the middleware returns a `429 Too Many Requests`, as JSON with the limit details when the client expects JSON. The provider and model come from the middleware arguments, or from `budget.default_provider` and `budget.default_model` in the config, never from the request input, so a user cannot choose which model their budget is checked against. If the check itself fails (the database or cache is down), Spectra reports the error and lets the request through. Only a budget decision returns a 429.

The built-in middleware checks the signed-in user. When you budget teams, write a small middleware of your own around Spectra's `BudgetEnforcer`:

```php
// app/Http/Middleware/EnforceTeamAiBudget.php
namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Spectra\Exceptions\BudgetExceededException;
use Spectra\Support\Budget\BudgetEnforcer;
use Symfony\Component\HttpFoundation\Response;
use Throwable;

class EnforceTeamAiBudget
{
    public function __construct(
        private BudgetEnforcer $enforcer,
    ) {}

    public function handle(Request $request, Closure $next, string $provider, string $model): Response
    {
        $team = $request->user()->currentTeam;

        try {
            $this->enforcer->enforce($team, $provider, $model);
        } catch (BudgetExceededException $e) {
            abort(429, $e->getMessage());
        } catch (Throwable $e) {
            report($e);
        }

        return $next($request);
    }
}
```

Register it as an alias and use it exactly like the built-in one: `team.ai-budget:anthropic,claude-sonnet-4-6`. Like Spectra's middleware, it lets the request through when the check itself breaks, because an outage in your budget storage should not take your product down with it. Budget usage is counted per trackable, so a team budget only sees the calls attributed to the team. That is exactly what the support Action's `forTrackable()` call does.

Enforcement is pre-flight. It uses the spend recorded from previous calls, because it cannot know what the current call will cost. So the call that crosses a limit always completes, and every call after it is blocked. If you need to react to the crossing itself, listen for the event.

### Reacting with Listeners

Spectra dispatches two budget events. `BudgetThresholdReached` fires when usage hits the warning or critical threshold. `BudgetExceeded` fires when a request is blocked (`wasBlocked` is `true`) and when recorded spend crosses a cost limit (`wasBlocked` is `false`). The threshold and crossing alerts fire once per budget, limit and period, so a monthly warning fires once in October and again in November if usage reaches it again. A blocked request dispatches `BudgetExceeded` every time. Spectra keeps the "already sent" mark in your default cache store, so use a shared store such as Redis when you run more than one server.

Notifying people is a side effect, and side effects belong in listeners, not in the Action that answers questions:

```php
// src/Domain/Billing/Listeners/NotifyTeamOwnerOfAiBudget.php
namespace Domain\Billing\Listeners;

use Domain\Billing\Notifications\AiBudgetRunningLow;
use Domain\Teams\Models\Team;
use Spectra\Events\BudgetThresholdReached;

class NotifyTeamOwnerOfAiBudget
{
    public function handle(BudgetThresholdReached $event): void
    {
        if (! $event->budgetable instanceof Team) {
            return;
        }

        $event->budgetable->owner->notify(new AiBudgetRunningLow(
            percentageUsed: $event->percentageUsed,
            isCritical: $event->isCritical(),
        ));
    }
}
```

```php
// app/Providers/AppServiceProvider.php
Event::listen(BudgetThresholdReached::class, NotifyTeamOwnerOfAiBudget::class);
```

The result is a clean split: the plan sets the limits in one Action, the middleware enforces them at the edge, the listener reacts, and the support Action never mentions budgets at all.

## Alerts

Budgets watch one user or team. Alerts watch your whole application, or one provider or model, while you are not looking at the dashboard. A rule is a sentence: "tell me when more than 10% of calls failed in the last 15 minutes". You write the rules in the config:

```php
// config/spectra.php
'alerts' => [
    'rules' => [
        ['name' => 'High error rate', 'metric' => 'error_rate', 'above' => 0.1, 'window' => 15],
        ['name' => 'Slow Anthropic', 'metric' => 'latency_p95', 'above' => 20000, 'provider' => 'anthropic'],
        ['name' => 'Spend spike', 'metric' => 'cost', 'above' => 5000, 'window' => 60],
        ['name' => 'Support bot is silent', 'metric' => 'requests', 'below' => 1, 'window' => 30, 'model' => 'claude-sonnet-4-6'],
    ],
    'notify' => [
        'mail' => env('SPECTRA_ALERTS_MAIL'),
        'slack_webhook_url' => env('SPECTRA_ALERTS_SLACK_WEBHOOK_URL'),
        'webhook_url' => env('SPECTRA_ALERTS_WEBHOOK_URL'),
    ],
],
```

The metrics are `error_rate` (0 to 1), `latency_p95` and `latency_avg` (milliseconds), `cost` (cents), and `requests` (a count). Each rule takes exactly one of `above` or `below`, a `window` in minutes (default 15), and an optional `provider` or `model`. Error-rate and latency rules wait for `min_requests` calls in the window (default 10), so one failure out of two calls does not page anyone at 3 a.m.

Rules are evaluated by a command. Schedule it:

```php
// routes/console.php
use Illuminate\Support\Facades\Schedule;

Schedule::command('spectra:check-alerts')->everyFiveMinutes();
```

A broken rule notifies once, then again every `cooldown` minutes while it keeps firing (60 by default), and once more when it recovers. Each rule's state lives in your cache store, so the check can run on any server. Run `php artisan spectra:check-alerts` by hand to see every rule's current value.

Every firing also dispatches `Spectra\Events\AlertTriggered`, and every recovery `AlertResolved`, with the rule and its value. That opens the door to automatic reactions in a listener, such as checking `$event->rule->provider` and switching the support bot to a fallback provider for an hour while the primary is struggling.

## Improving Quality

Cost and latency tell you what an answer cost. They do not tell you whether it was any good. A cheaper prompt that gives wrong answers is not an improvement. Spectra has a few tools for closing that gap. You do not need all of them on day one; start with scores and prompt versions, and reach for the rest when you start changing prompts often.

### Scores

A score is a named grade attached to a call, a trace or a conversation: a yes or no, a number, or a category. It can come from a user (a thumbs up), a model judging the answer, a reviewer on your team, or your own code (did the answer parse as JSON?). The dashboard shows scores next to cost, so you can see quality and spend in the same place.

User feedback usually arrives in a later request than the answer it rates. Return `Spectra::currentTraceId()` with the answer, and send it back with the thumbs up or down:

```php
// src/Domain/Helpdesk/Actions/RecordAnswerFeedbackAction.php
namespace Domain\Helpdesk\Actions;

use App\Models\User;
use Spectra\Enums\ScoreSource;
use Spectra\Facades\Spectra;

class RecordAnswerFeedbackAction
{
    public function execute(User $user, string $traceId, bool $helpful, ?string $comment): void
    {
        Spectra::score(
            'helpful',
            $helpful,
            traceId: $traceId,
            comment: $comment,
            source: ScoreSource::User,
            author: $user,
        );
    }
}
```

Use the same name for the same measure everywhere (`helpful` for every thumbs up), so the dashboard can add them up.

### Comparing Prompt Versions

Because the support Action wraps its call in `Spectra::withPrompt('support-answer', 'v3', ...)`, the Prompts screen lists each version of the prompt with its calls, error rate, average cost, tokens, latency and top scores. To compare two versions over the same days, send a share of traffic to the new one, for example `Lottery::odds(1, 10)->choose() ? 'v4' : 'v3'`, and pass the chosen version to `withPrompt()`. A week later, you know whether `v4` is cheaper, faster, and rated better, from real traffic instead of a hunch.

### Datasets and Evaluations

User feedback tells you about changes after they ship. Evaluations tell you before. A dataset is a fixed list of test cases (an input and, optionally, the answer you expect), and an evaluation runs your AI code over every example and grades each answer with scorers. Because the list stays the same, a difference between two runs comes from your change.

You can build a dataset in code with `Spectra::dataset('refund-questions')->add(...)`, or from real calls: every request page in the dashboard has an Add to dataset card, which is the fastest way to turn last week's bad answer into a permanent test. An evaluation is a class that extends `Spectra\Evaluations\Evaluation`:

```php
// app/Evals/SupportAnswerEval.php
namespace App\Evals;

use Domain\Helpdesk\Agents\SupportAgent;
use Illuminate\Support\Str;
use Spectra\Evaluations\Evaluation;
use Spectra\Evaluations\Scorers\Contains;
use Spectra\Models\SpectraDatasetExample;

class SupportAnswerEval extends Evaluation
{
    public function __construct(
        private SupportAgent $agent,
    ) {}

    public function dataset(): string
    {
        return 'refund-questions';
    }

    public function run(mixed $input, SpectraDatasetExample $example): mixed
    {
        return $this->agent->prompt($input['prompt'])->text;
    }

    public function scorers(): array
    {
        return [
            'mentions_refund' => new Contains('refund'),
            'short' => fn (string $output): bool => Str::length($output) < 400,
        ];
    }
}
```

Run it with `php artisan spectra:eval SupportAnswerEval`. Each run is saved, each example runs in its own trace tagged `eval` (so it is easy to tell apart from real traffic), and the dashboard's Evals screen compares any two runs example by example. Spectra ships two scorers, `ExactMatch` and `Contains`; anything else is a closure, including a closure that asks a cheaper model to judge the answer.

### The Playground

Sometimes you want to try one thing: open the call that went wrong, add a sentence to the system prompt, and see whether the answer improves. The Playground does exactly that from the dashboard. Open any recorded call, change its prompt, model or settings, run it, and compare the new reply, cost, tokens and latency with the original. Every run is a real call that costs money, so it is off until you set `SPECTRA_PLAYGROUND_ENABLED=true`, and using it needs the `manageSpectra` gate. When you find a prompt you like, you copy it into your code yourself. Spectra never changes your code.

## Running Spectra in Production

Spectra saves a row for every AI call. At a few calls a minute, that needs no thought. At thousands a minute, three things start to matter: how long saving a call holds up your app, how big the table gets, and what you are storing about your users.

### Save Calls Off the Request

By default, Spectra saves each call synchronously, inside the request. That is fine in development. In production, move the write somewhere else. There are two options:

```env
# Save after the HTTP response is sent (web requests only)
SPECTRA_AFTER_RESPONSE=true

# Or dispatch a PersistSpectraRequestJob to a queue
SPECTRA_QUEUE_ENABLED=true
SPECTRA_QUEUE_CONNECTION=redis
SPECTRA_QUEUE_NAME=spectra
```

Prefer the queue, on Redis. In the package's own benchmarks, a synchronous save added about 32 ms (p95) to a call on MySQL at 83 calls a second, while queueing on Redis added about 3 ms at 500 calls a second. After-response mode only works in web requests; console commands and queue workers save synchronously unless the queue is on. Run enough workers for your peak, on their own queue so analytics never compete with payments (see [Queue Workers](/books/clean-code-in-laravel/queue-workers)):

```bash
php artisan queue:work redis --queue=spectra
```

As a rule of thumb from those benchmarks, one worker saves about 70 calls a second, but measure on your own database.

### A Database of Its Own

For a busy application, give Spectra its own database connection with `SPECTRA_DB_CONNECTION`. This keeps observability writes and heavy dashboard reports off your application database, so a cost report can never slow down your checkout. It also keeps Spectra out of your transactions: on a shared connection, a call tracked inside `DB::transaction()` joins it, and disappears if you roll back.

### Keep the Table Small

Most of what Spectra stores is request and response bodies. A row without its bodies is around 1 KB. The bodies of a typical chat call are around 10 KB. Spectra gives you several levers:

- **Sample the bodies.** `SPECTRA_PAYLOAD_SAMPLE_RATE=0.1` keeps bodies for 10% of traces. Every call is still recorded with its tokens, cost, latency and status, so budgets, alerts and the dashboard's numbers stay exact. Failed calls keep their bodies by default (`keep_failures`), because those are the ones you need when debugging.
- **Store less.** `store_prompts`, `store_responses`, `store_system_prompts` and `store_tools` control what goes into the stored bodies. Embedding vectors are stripped by default (`store_embeddings`).
- **Prune often.** `spectra:prune` deletes old calls with their spans, scores and media, in chunks. `--payload-hours` deletes old bodies while keeping the calls themselves. Daily stats are kept unless you pass `--stats-days`, so the overview and cost charts still show the days you pruned.

```php
// routes/console.php
Schedule::command('spectra:prune --hours=168 --payload-hours=24 --pause=10')->hourly();
```

That keeps a week of calls and a day of bodies. A call older than a day still shows its model, tokens, cost and latency; it just has no prompt or response to show. Pruning cannot be undone, so pick a retention period that matches your audit and privacy requirements before you schedule it.

The dashboard reads daily rollups rather than individual calls for most screens, so the overview and cost screens stay fast as the table grows. If a stats write ever fails, `spectra:rebuild-stats --yesterday` repairs it.

### Redact What You Store

Your users type things into chat boxes that you do not want sitting in a database: email addresses, phone numbers, card numbers, API keys they pasted by mistake. Turn on redaction and Spectra masks them before anything is stored or queued:

```php
// config/spectra.php
'storage' => [
    'redaction' => [
        'enabled' => env('SPECTRA_REDACTION_ENABLED', false),
        'patterns' => ['email', 'credit_card', 'api_key', 'ip_address', 'phone'],
        'custom' => [
            'customer_number' => '/CUST-\d{8}/',
        ],
    ],
],
```

A match is replaced with a label such as `[REDACTED:email]`. Token counts and costs are not affected, and the payload keeps its shape. For anything a regex cannot express, register a callback in a service provider with `Spectra::redactUsing(fn (string $text): string => ...)`. Redaction only applies to new rows, so turn it on before you go live.

Two related settings deserve a look for privacy: `tracking.capture_ip` and `tracking.capture_user_agent` are on by default, and you may want them off. And when you would rather not store prompts at all, `SPECTRA_STORE_PROMPTS=false` is simpler than redacting them.

### Pausing

During a load test or an incident, `php artisan spectra:pause` stops recording without a deploy, and `spectra:resume` starts it again. AI calls keep working while paused, but their cost is not recorded, so it does not count toward budgets either. The flag lives in your cache store, so every server and worker sharing that store sees it within a few seconds.

## Testing Code That Calls AI

Your test suite should never call a real model. It is slow, it costs money, and the answer changes every run. Fake the HTTP layer with `Http::fake()`, as you would for any external API (see [The Art of Testing](/books/clean-code-in-laravel/the-art-of-testing)).

With Spectra installed, there is one more thing to decide: whether tests write to Spectra's tables. They should not. `Spectra::fake()` swaps Spectra for an in-memory fake. Calls that would be saved are kept in memory instead, so you need no migrations and no cleanup, and you can assert on what was tracked. Because the HTTP middleware reports to whatever Spectra instance is in the container, calls faked with `Http::fake()` are still captured by the fake.

Take a service that summarizes an order for the support team:

```php
// src/Domain/Orders/Services/OrderSummaryService.php
namespace Domain\Orders\Services;

use Domain\Orders\Models\Order;
use Illuminate\Support\Facades\Http;
use Spectra\Facades\Spectra;

class OrderSummaryService
{
    public function summarize(Order $order): string
    {
        return Spectra::withTags(['order-summary'], fn (): string => Http::withToken(config('services.openai.api_key'))
            ->post('https://api.openai.com/v1/chat/completions', [
                'model' => config('services.openai.model'),
                'messages' => [
                    ['role' => 'system', 'content' => 'Summarize this order for a support agent in one sentence.'],
                    ['role' => 'user', 'content' => $order->toPromptText()],
                ],
            ])
            ->throw()
            ->json('choices.0.message.content'));
    }
}
```

The test fakes the provider, runs the service, and asserts both the result and the tracking:

```php
use Domain\Orders\Models\Order;
use Domain\Orders\Services\OrderSummaryService;
use Illuminate\Support\Facades\Http;
use Spectra\Facades\Spectra;

it('summarizes an order and tags the call by feature', function (): void {
    $spectra = Spectra::fake();

    Http::fake([
        'api.openai.com/*' => Http::response([
            'id' => 'chatcmpl-123',
            'object' => 'chat.completion',
            'model' => 'gpt-5.4',
            'choices' => [
                ['message' => ['role' => 'assistant', 'content' => 'Two items, shipped Tuesday.'], 'finish_reason' => 'stop'],
            ],
            'usage' => ['prompt_tokens' => 120, 'completion_tokens' => 12, 'total_tokens' => 132],
        ]),
    ]);

    $summary = app(OrderSummaryService::class)->summarize(Order::factory()->make());

    expect($summary)->toBe('Two items, shipped Tuesday.');

    $spectra->assertRequestCount(1);
    $spectra->assertProviderUsed('openai');
    $spectra->assertSuccessful();
    $spectra->assertTrackedWithTags(['order-summary']);
    $spectra->assertTotalTokens(132);
});
```

Why assert on tracking at all? Because the tag is a business requirement. If someone refactors the service and drops `withTags()`, the order-summary feature silently disappears from your cost reports. This test catches it.

The fake has assertions for most things you would want to check: `assertNothingTracked()`, `assertModelUsed()`, `assertFailed()`, `assertTrackedWithMetadata()`, `assertSpanRecorded()`, `assertToolCalled()`, `assertScored()`, and `assertTracked()` with a callback for anything else. It also runs `Spectra::span()`, `Spectra::tool()` and `Spectra::score()` and keeps their results in memory.

Two practical notes. If you fake at a higher level, with an SDK's own fake that never sends an HTTP request, Spectra has nothing to see, so assert on tracking with `Http::fake()` instead. And for tests that do not care about tracking at all, either call `Spectra::fake()` in your base test case or set `config(['spectra.enabled' => false])` in `setUp()`. The fake is usually the better default, because adding a tracking assertion later needs no extra setup.

## MCP and OpenTelemetry

Two integrations are worth knowing about, even if you do not need them on day one.

### The MCP Server

When a customer reports a bad answer, your coding agent can only read your code and guess. With Spectra's MCP server, it can open the conversation Spectra recorded, read the prompt your app sent and the reply that came back, and then look at the code that built the prompt. It is built on [Laravel MCP](https://laravel.com/docs/mcp), read-only, and off by default. Install `laravel/mcp`, set `SPECTRA_MCP_ENABLED=true`, and connect your agent to `php artisan mcp:start spectra`.

Its tools (`search-requests`, `get-request`, `get-trace`, `get-conversation`, `get-costs`, `get-errors`, `get-overview`, `get-trackable`) go through the same `viewSpectra` gate as the dashboard. What the agent reads goes to the agent's own AI provider, so decide who should see your users' prompts before you turn it on outside your own machine.

### OpenTelemetry

If you already run Grafana Tempo, Jaeger, Datadog, Honeycomb or another OTLP backend, Spectra can export every AI call as a span, with its provider, model, tokens, cost and latency, nested under the request, job or span it ran in:

```env
SPECTRA_OTEL_ENABLED=true
SPECTRA_OTEL_ENDPOINT=http://localhost:4318/v1/traces
```

The export follows the same persistence mode as storage, so with the queue on, it happens in a queued job. When an incoming request carries a W3C `traceparent` header, Spectra joins that trace, so your AI calls appear inside the same distributed trace as the rest of your system. If you want to build an integration of your own, listen for the `RequestTracked` event, which fires for every tracked call.

## When You Do Not Need Spectra

The [Packages](/books/clean-code-in-laravel/packages) chapter argued that every dependency is a bet, and that applies to this one too. If your application makes one small AI call in a side feature, say a monthly job that writes a two-sentence summary of a report, you do not need an observability package. The provider's usage page and a log line will tell you everything you need to know, and a migration and a dashboard are more than the feature is worth.

Spectra earns its place when AI is part of the product: when calls are made on behalf of users, when you need to know what each feature and each customer costs, when you limit usage per plan, or when you change prompts and need to know whether the change helped. That is the point where hoping stops being a strategy.

## Summary

- AI calls are the slowest, most expensive and least predictable dependency in many Laravel applications. Without observability, you cannot say what a feature costs, who spends the most, which model is slow, why an answer failed, or whether a prompt change helped.
- Logs and generic APM tools like Pulse and Nightwatch see an HTTP request. AI observability sees a model, tokens, a price, a conversation and a prompt version, and treats a broken stream inside a 200 as a failure.
- Spectra tracks calls made through Laravel's HTTP client, the OpenAI PHP SDK, Laravel's AI SDK and Prism with no code changes, across 17 built-in providers. Use `Http::withAITracking()`, the Guzzle middleware, or `Spectra::track()` for anything else, and one tracking mechanism per call path.
- Protect the dashboard with the `viewSpectra` gate and its write actions with `manageSpectra`. Both are local-only until you define them.
- Add context in the Action or Service that owns the AI call, not in the controller: `forTrackable()` for teams, `forConversation()` for chats, `withTags()` for features, `withMetadata()` for structured context, and `withPrompt()` for prompt versions. Spectra is a scoped service, so this context never leaks between jobs or Octane requests.
- Traces group the calls of one request, job or command automatically, and follow queued jobs. `Spectra::span()` and `Spectra::tool()` add your own steps to the timeline.
- Costs come from a bundled pricing catalog that understands token, image, megapixel, video, minute, second, character, page, search and per-request pricing, plus pricing tiers, cache prices and reported costs. It is checked daily and reviewed by hand; add your own prices with `SPECTRA_PRICING_PATH`.
- Budgets set cost, token and request limits per user, team or any model. Set them from your plan logic, enforce them at the edge with `spectra.budget` or a small middleware around `BudgetEnforcer`, and react to `BudgetThresholdReached` and `BudgetExceeded` in listeners.
- Alert rules on error rate, latency, cost and volume are checked by a scheduled `spectra:check-alerts` and notify by mail, Slack or webhook, with `AlertTriggered` and `AlertResolved` events for automatic reactions.
- Scores, prompt versions, datasets, evaluations and the Playground measure whether answers are good, not just what they cost.
- In production, save calls on a Redis queue, consider a separate database, sample and prune bodies, turn on redaction, and decide what personal data you store at all.
- In tests, `Spectra::fake()` plus `Http::fake()` keeps everything in memory and lets you assert that the calls your business depends on are tracked with the right context.
- If AI is a single small call in a side feature, you probably do not need any of this.

## References

- [Spectra Documentation](https://spectraphp.com) — Spectra
- [spectra-php/laravel-spectra](https://github.com/spectra-php/laravel-spectra) — Spectra, GitHub
- [Introducing Laravel Spectra](https://mayahi.net/blog/introducing-laravel-spectra) — Ahmad Mayahi
- [AI SDK](https://laravel.com/docs/ai-sdk) — Laravel Documentation
- [HTTP Client](https://laravel.com/docs/http-client) — Laravel Documentation
- [Context](https://laravel.com/docs/context) — Laravel Documentation
- [Laravel MCP](https://laravel.com/docs/mcp) — Laravel Documentation
- [Pulse](https://laravel.com/docs/pulse) — Laravel Documentation
- [Laravel Nightwatch](https://nightwatch.laravel.com) — Laravel
- [OpenAI PHP for Laravel](https://github.com/openai-php/laravel) — OpenAI PHP, GitHub
- [Prism](https://prismphp.com) — Prism
- [OpenTelemetry](https://opentelemetry.io/docs/) — OpenTelemetry Documentation
- [W3C Trace Context](https://www.w3.org/TR/trace-context/) — W3C
- [Model Context Protocol](https://modelcontextprotocol.io) — Model Context Protocol
