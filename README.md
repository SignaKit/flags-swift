# SignaKitFlags

Official Swift SDK for [SignaKit](https://signakit.com) Feature Flags & A/B Testing — local evaluation for iOS, macOS, tvOS, and watchOS.

- Local evaluation — flag config is fetched once from CloudFront and cached. No network call on the hot `decide()` path.
- Deterministic bucketing — the same `userId` always sees the same variation, across every SignaKit SDK.
- Built-in bot detection — bots get the `off` variation and skip event tracking.
- Swift concurrency — `async/await` throughout, actor-isolated config, main-thread safe.

**Requirements:** Swift 5.9+, iOS 16+ / macOS 13+ / tvOS 16+ / watchOS 9+

## Installation

### Swift Package Manager (Xcode)

Go to **File → Add Package Dependencies** and enter:

```
https://github.com/SignaKit/flags-swift
```

Select **Up to Next Major Version** from `1.0.0`.

### Package.swift

```swift
dependencies: [
    .package(url: "https://github.com/SignaKit/flags-swift", from: "1.0.0"),
],
targets: [
    .target(
        name: "YourTarget",
        dependencies: [
            .product(name: "SignaKitFlags", package: "flags-swift"),
        ]
    ),
]
```

## Quick Start

### 1. Create the client once

```swift
import SignaKitFlags

// Singleton — create once and share across your app
final class SignaKitService {
    static let shared = SignaKitService()

    let client: SignaKitClient?

    private init() {
        client = SignaKit.createInstance(config: .init(
            sdkKey: "sk_dev_yourOrgId_yourProjectId_random"
        ))
    }
}
```

> **Never create the client inside a `View` or `build()` method.** Each instance fetches config independently and has its own deduplication state, causing redundant network calls and duplicate exposure events on every render.

### 2. Await readiness and create a user context

```swift
guard let client = SignaKitService.shared.client else { return }

let result = await client.onReady()
guard result.success else {
    print("SignaKit failed to load: \(result.reason ?? "unknown")")
    return
}

let userContext = await client.createUserContext(
    "user-123",
    attributes: [
        "plan":    .string("pro"),
        "country": .string("US"),
    ]
)
```

### 3. Evaluate a flag

```swift
let decision = userContext?.decide("new-checkout-flow")

if decision?.enabled == true {
    // Show the new experience
}

// Or branch on variation key for A/B tests
switch decision?.variationKey {
case "treatment-a": CheckoutV2()
case "treatment-b": CheckoutV3()
default:            LegacyCheckout()
}
```

### 4. Track a conversion

```swift
await userContext?.trackEvent("purchase_completed", options: .init(
    value: 99.99,
    metadata: ["plan": .string("pro")]
))
```

## SwiftUI Integration

A typical SwiftUI pattern is to await readiness on app launch and share the resolved user context through an observable model:

```swift
@main
struct MyApp: App {
    @StateObject private var flags = FlagsModel()

    var body: some Scene {
        WindowGroup {
            Group {
                if flags.isReady {
                    ContentView(flags: flags)
                } else {
                    ProgressView()
                }
            }
            .task { await flags.load(userId: Auth.shared.userId) }
        }
    }
}

@MainActor
final class FlagsModel: ObservableObject {
    @Published var isReady = false
    private(set) var userContext: SignaKitUserContext?

    private let client = SignaKit.createInstance(config: .init(
        sdkKey: "sk_dev_yourOrgId_yourProjectId_random"
    ))

    func load(userId: String) async {
        guard let client else { return }
        let result = await client.onReady()
        guard result.success else { return }
        userContext = await client.createUserContext(userId)
        isReady = true
    }

    func reload(userId: String) async {
        guard let client else { return }
        userContext = await client.createUserContext(userId)
        isReady = true
    }
}
```

Call `flags.reload(userId:)` after a user signs in or out to re-evaluate flags with the new identity.

## Bot Detection

Pass `$userAgent` as an attribute to enable automatic bot filtering. Detected bots receive `enabled: false` / `variationKey: "off"` for every flag, and no events are fired.

```swift
let userContext = await client.createUserContext(
    userId,
    attributes: [
        "$userAgent": .string(userAgentString),
        "plan": .string("pro"),
    ]
)
```

The `$userAgent` key is stripped from `userContext.attributes` after bot detection runs — it will not appear in targeting rules or event payloads.

## API Reference

### `SignaKit.createInstance(config:)`

Creates a new client and immediately starts fetching flag config.

```swift
let client: SignaKitClient? = SignaKit.createInstance(config: .init(
    sdkKey: "sk_dev_…",
    pollingInterval: 30   // seconds; set to 0 to disable
))
```

| Option | Type | Default | Description |
|---|---|---|---|
| `sdkKey` | `String` | required | Your SignaKit SDK key (`sk_dev_…` or `sk_prod_…`) |
| `pollingInterval` | `TimeInterval` | `30` | How often (seconds) to re-fetch config. Uses ETags — a no-op poll is a lightweight conditional GET. Set to `0` to disable. |

**Returns** `SignaKitClient?` — `nil` if the SDK key format is invalid.

---

### `client.onReady()`

Resolves once the initial config fetch completes. Never throws.

```swift
let result = await client.onReady()

if !result.success {
    print("SignaKit failed to load: \(result.reason ?? "unknown")")
    // decide() returns nil when not ready — treat as disabled/control
}
```

| Field | Type | Description |
|---|---|---|
| `success` | `Bool` | `true` when config was fetched successfully |
| `reason` | `String?` | Human-readable error message when `success` is `false` |

---

### `client.createUserContext(_:attributes:)`

Creates a user context for flag evaluation. `async` because config is actor-isolated.

```swift
let userContext: SignaKitUserContext? = await client.createUserContext(
    "user-123",
    attributes: [
        "plan":    .string("pro"),
        "country": .string("US"),
        "age":     .number(28),
        "beta":    .boolean(true),
    ]
)
```

| Parameter | Type | Description |
|---|---|---|
| `userId` | `String` | Stable unique identifier. The same ID always produces the same variation for a given config. |
| `attributes` | `[String: AttributeValue]` | Key-value pairs for audience targeting. Pass `$userAgent` to enable bot detection. |

**Returns** `SignaKitUserContext?` — `nil` if `onReady()` has not resolved with `success: true`.

#### `AttributeValue`

| Case | Example |
|---|---|
| `.string(String)` | `.string("premium")` |
| `.number(Double)` | `.number(28)` |
| `.boolean(Bool)` | `.boolean(true)` |
| `.strings([String])` | `.strings(["US", "CA"])` |

---

### `userContext.decide(_:)`

Evaluates a single flag synchronously. Fires an `$exposure` event automatically (fire-and-forget) for A/B test and multi-armed-bandit rules.

```swift
let decision: SignaKitDecision? = userContext.decide("new-checkout-flow")

// Feature flag gate
let showFeature = decision?.enabled ?? false

// A/B test variation
if decision?.variationKey == "treatment" { ... }
```

**Returns** `SignaKitDecision?` — `nil` if the flag does not exist or is archived.

#### `SignaKitDecision`

| Field | Type | Description |
|---|---|---|
| `flagKey` | `String` | The flag key you passed in |
| `enabled` | `Bool` | Whether the flag is on for this user |
| `variationKey` | `String` | Which variation the user is in (`"control"`, `"treatment"`, or your custom key) |
| `ruleKey` | `String?` | The targeting rule that matched, or `nil` for default/disabled paths |
| `ruleType` | `RuleType?` | `.abTest`, `.multiArmedBandit`, or `.targeted`. `nil` for default/disabled paths. |
| `variables` | `[String: VariableValue]` | Resolved variable values for the matched variation |

---

### `userContext.decideAll()`

Evaluates all flags synchronously. Returns `[String: SignaKitDecision]`. Archived flags are excluded.

```swift
let decisions = userContext.decideAll()
let showSidebar = decisions["new-sidebar"]?.enabled ?? false
```

Use `decide("specific-flag")` when only one flag is needed — `decideAll()` fires an exposure event for every flag the user is bucketed into.

---

### `userContext.trackEvent(_:options:)`

Tracks a conversion event. Fire-and-forget — never throws.

```swift
await userContext.trackEvent("purchase_completed", options: .init(
    value: 99.99,
    metadata: ["itemCount": .number(3)]
))
```

| Parameter | Type | Description |
|---|---|---|
| `eventKey` | `String` | The event name as defined in the SignaKit dashboard |
| `options.value` | `Double?` | Optional numeric value (e.g. purchase amount) |
| `options.metadata` | `[String: JSONValue]?` | Optional metadata. Silently dropped if serialised size exceeds 5 KB. |

Events are automatically annotated with the user's current flag decisions for experiment attribution. Events from detected bots are silently dropped.

---

### `client.destroy()`

Cancels the background polling task and releases resources. Not needed in most app contexts, but important in tests or short-lived services.

```swift
await client.destroy()
```

## How It Works

1. **Config fetch** — On `createInstance()`, the SDK immediately fetches a JSON config (flag definitions, rules, audience conditions) from the SignaKit CDN.
2. **Local evaluation** — All `decide()` / `decideAll()` calls are pure in-memory operations against the cached config.
3. **Background polling** — Config is re-fetched on the configured interval using conditional GETs (`If-None-Match`). A 304 Not Modified response is nearly free.
4. **Consistent bucketing** — MurmurHash3 on `userId + flagSalt` deterministically assigns a bucket. The same user ID always gets the same variation for the same config version, across every SignaKit SDK.
5. **Automatic exposure tracking** — `decide()` fires a fire-and-forget `$exposure` event for A/B test and multi-armed-bandit rules. Targeted rollout rules are excluded — they are not experiments.
6. **Event attribution** — `trackEvent()` automatically includes the user's current decisions so conversion events are correctly attributed to active experiment arms.

## Contributing

Bug reports and pull requests are welcome. See [CONTRIBUTING.md](https://github.com/SignaKit/signakit/blob/main/CONTRIBUTING.md) for development setup, test conventions, and PR guidelines.

## License

MIT
