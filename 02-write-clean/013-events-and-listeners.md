# Events and Listeners

A user places an order. You need to charge their card, send a confirmation email, notify the warehouse, and update analytics. Put all of this in the controller and you have tight coupling, untestable code, and a method that does five things at once.

Events solve this by making your domain changes the single source of truth. Something happened — an order was placed — and other parts of the system react to it without the Order knowing or caring.

## The Problem: Tight Coupling

```php
class PlaceOrderController
{
    public function __invoke(PlaceOrderRequest $request): RedirectResponse
    {
        $order = Order::create([
            'user_id' => $request->user()->id,
            'total' => $request->validated('total'),
        ]);

        $this->paymentGateway->charge(
            $request->user()->defaultPaymentMethod(),
            $order->total,
        );

        Mail::to($request->user())->send(new OrderConfirmationMail($order));

        Http::post('https://warehouse.example.com/orders', [
            'order_id' => $order->id,
        ]);

        Analytics::track('order_placed', ['order_id' => $order->id]);

        return redirect()->route('orders.show', $order);
    }
}
```

This controller knows about payment gateways, email, HTTP clients, and analytics. Adding a new side effect means editing this method. Testing requires mocking all of these dependencies — even though you only want to test that placing an order works.

## The Solution: Domain Events

Create an [Event](https://laravel.com/docs/events) that represents what happened:

```php
namespace App\Events;

use App\Models\Order;
use Illuminate\Broadcasting\InteractsWithSockets;
use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Queue\SerializesModels;

class OrderPlaced
{
    use Dispatchable, InteractsWithSockets, SerializesModels;

    public function __construct(
        public readonly Order $order,
    ) {}
}
```

Register [listeners](https://laravel.com/docs/events#defining-listeners) in your `EventServiceProvider`:

```php
namespace App\Providers;

use App\Events\OrderPlaced;
use App\Listeners\ChargeOrderPayment;
use App\Listeners\SendOrderConfirmation;
use App\Listeners\NotifyWarehouse;
use App\Listeners\TrackOrderAnalytics;
use Illuminate\Foundation\Support\Providers\EventServiceProvider;

class EventServiceProvider extends EventServiceProvider
{
    protected $listen = [
        OrderPlaced::class => [
            ChargeOrderPayment::class,
            SendOrderConfirmation::class,
            NotifyWarehouse::class,
            TrackOrderAnalytics::class,
        ],
    ];
}
```

Create listeners for each responsibility:

```php
namespace App\Listeners;

use App\Events\OrderPlaced;
use App\Services\Payment\PaymentGateway;

class ChargeOrderPayment
{
    public function __construct(
        private readonly PaymentGateway $payment,
    ) {}

    public function handle(OrderPlaced $event): void
    {
        $this->payment->charge(
            customerId: $event->order->user->customer_id,
            amount: $event->order->total,
            orderId: $event->order->id,
        );
    }
}
```

```php
namespace App\Listeners;

use App\Events\OrderPlaced;
use App\Mail\OrderConfirmationMail;
use Illuminate\Support\Facades\Mail;

class SendOrderConfirmation
{
    public function handle(OrderPlaced $event): void
    {
        Mail::to($event->order->user)->send(
            new OrderConfirmationMail($event->order)
        );
    }
}
```

Now dispatch the event from your [Action](/books/clean-code-in-laravel/actions):

```php
namespace App\Actions;

use App\Events\OrderPlaced;
use App\Models\Order;
use Illuminate\Support\Facades\DB;

class PlaceOrderAction
{
    public function execute(PlaceOrderData $data): Order
    {
        $order = DB::transaction(function () use ($data): Order {
            return Order::create([
                'user_id' => $data->user->id,
                'total' => $data->total,
            ]);
        });

        OrderPlaced::dispatch($order);

        return $order;
    }
}
```

## Why This Is Better

Single responsibility for the dispatcher. The Action creates the order. It does not know, and does not care, what happens afterward.

Side effects live in listeners. Each listener does one thing. ChargePayment handles payment. SendConfirmation handles email. This mirrors how [Jobs](/books/clean-code-in-laravel/jobs) handle single units of work.

Testing becomes focused. Test the Action by asserting the Event was dispatched. Test each listener in isolation with the Event as input. You never need to mock four different services in one test.

Adding side effects requires no changes to existing code. Want to send a Slack notification? Create a new listener and register it. The Order, the Action, and the existing listeners stay untouched.

Listeners can be queued. If a listener runs slow work, implement `ShouldQueue`:

```php
namespace App\Listeners;

use App\Events\OrderPlaced;
use Illuminate\Contracts\Queue\ShouldQueue;

class NotifyWarehouse implements ShouldQueue
{
    public function handle(OrderPlaced $event): void
    {
        Http::post('https://warehouse.example.com/orders', [
            'order_id' => $event->order->id,
        ]);
    }
}
```

The event dispatcher handles the queuing automatically. Your Action does not care whether a listener runs synchronously or asynchronously.

## Anonymous Event Listeners

For simple, single-use listeners, Laravel supports anonymous syntax. Define listeners directly in the `EventServiceProvider`:

```php
namespace App\Providers;

use App\Events\OrderPlaced;
use Illuminate\Foundation\Support\Providers\EventServiceProvider;

class EventServiceProvider extends EventServiceProvider
{
    public function boot(): void
    {
        Event::listen(OrderPlaced::class, function (OrderPlaced $event): void {
            $event->order->user->notify(
                new OrderPlacedNotification($event->order)
            );
        });
    }
}
```

Use this for listeners that have no dependencies and no testable logic. For anything with dependencies or business rules, use a proper listener class.

## Event Subscribers

When multiple listeners belong to the same feature, an event subscriber groups them:

```php
namespace App\Listeners;

use App\Events\OrderPlaced;
use App\Events\OrderCancelled;
use App\Events\OrderRefunded;

class OrderEventSubscriber
{
    public function handleOrderPlaced(OrderPlaced $event): void
    {
        // Handle order placed
    }

    public function handleOrderCancelled(OrderCancelled $event): void
    {
        // Handle order cancelled
    }

    public function handleOrderRefunded(OrderRefunded $event): void
    {
        // Handle order refunded
    }

    public function subscribe(Dispatcher $events): array
    {
        return [
            OrderPlaced::class => 'handleOrderPlaced',
            OrderCancelled::class => 'handleOrderCancelled',
            OrderRefunded::class => 'handleOrderRefunded',
        ];
    }
}
```

Register the subscriber:

```php
protected $subscribe = [
    OrderEventSubscriber::class,
];
```

## Testing Events

Assert that events fire:

```php
use App\Actions\PlaceOrderAction;
use App\Events\OrderPlaced;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PlaceOrderActionTest extends TestCase
{
    use RefreshDatabase;

    public function test_dispatches_order_placed_event(): void
    {
        Event::fake([OrderPlaced::class]);

        $user = User::factory()->create();
        $action = new PlaceOrderAction();
        $order = $action->execute(new PlaceOrderData(
            user: $user,
            total: 99.99,
        ));

        Event::assertDispatched(OrderPlaced::class, function ($event) use ($order): bool {
            return $event->order->is($order);
        });
    }
}
```

Test listeners in isolation:

```php
use App\Events\OrderPlaced;
use App\Listeners\SendOrderConfirmation;
use App\Mail\OrderConfirmationMail;
use Illuminate\Support\Facades\Mail;
use Tests\TestCase;

class SendOrderConfirmationTest extends TestCase
{
    public function test_sends_order_confirmation_email(): void
    {
        Mail::fake();

        $order = Order::factory()->create();

        $listener = new SendOrderConfirmation();
        $listener->handle(new OrderPlaced($order));

        Mail::assertSent(OrderConfirmationMail::class, function ($mail) use ($order): bool {
            return $mail->hasTo($order->user->email)
                && $mail->order->is($order);
        });
    }
}
```

`Event::fake()` prevents listeners from running during the test, giving you fast, isolated assertions. Use this when testing code that dispatches events. Use listener-specific tests when testing the listener itself.

## When to Use Events

Events work when:

- Multiple things need to happen in response to one domain change
- You want to decouple the trigger from the side effects
- You need to add or remove reactions without changing the trigger

Events are not a replacement for [Jobs](/books/clean-code-in-laravel/jobs). If the work is slow and should run in the background, use a Job. If the work should happen consistently whenever something occurs, use a listener. Use both: an event can dispatch a Job, and a listener can dispatch a Job.

## When Not to Use Events

Do not use events when:

- Only one thing listens to the event. The indirection adds complexity with no benefit.
- The action and reaction happen in the same request with the same user. A direct call is simpler.
- You are using events to hide dependencies from your constructor. This is a code smell — if a class needs a dependency, accept it explicitly.

Events are a communication pattern, not a hiding mechanism. If you find yourself creating events that only one listener subscribes to, just call that listener directly.
