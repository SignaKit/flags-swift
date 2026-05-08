import Foundation

// MARK: - SignaKitUserContext

/// Represents a user for flag evaluation and event tracking.
/// Created via `SignaKitClient.createUserContext()`.
///
/// The config snapshot is captured at creation time, so `decide()` and `decideAll()`
/// are synchronous with no network calls.
public final class SignaKitUserContext: @unchecked Sendable {
    private let config: ProjectConfig
    private let sdkKey: String
    private let urlSession: URLSession
    private let lock = NSLock()
    private var _cachedDecisions: [String: String] = [:]

    let _isBot: Bool

    public let userId: String
    public let attributes: UserAttributes

    init(
        config: ProjectConfig,
        sdkKey: String,
        userId: String,
        attributes: UserAttributes,
        urlSession: URLSession
    ) {
        var attrs = attributes
        var uaString: String?
        if case .string(let ua) = attrs["$userAgent"] {
            uaString = ua
            attrs.removeValue(forKey: "$userAgent")
        }
        self.config = config
        self.sdkKey = sdkKey
        self.userId = userId
        self.attributes = attrs
        self._isBot = isBot(uaString)
        self.urlSession = urlSession
    }

    // MARK: - Public Methods

    /// Evaluate a single feature flag for this user.
    ///
    /// Returns `nil` only if the flag key does not exist or the flag is archived.
    /// Bots always receive `variationKey: "off"` and never fire exposure events.
    ///
    /// ```swift
    /// let decision = userContext.decide("new-checkout-flow")
    /// if decision?.enabled == true {
    ///     // show new checkout
    /// }
    /// ```
    public func decide(_ flagKey: String) -> SignaKitDecision? {
        if _isBot {
            return SignaKitDecision(
                flagKey: flagKey,
                variationKey: "off",
                enabled: false,
                ruleKey: nil,
                ruleType: nil,
                variables: [:]
            )
        }

        guard let flag = config.flags.first(where: { $0.key == flagKey }) else {
            print("[SignaKit] Flag not found: \(flagKey)")
            return nil
        }

        guard let result = evaluateFlag(flag, userId: userId, attributes: attributes) else {
            return nil // archived
        }

        let decision = SignaKitDecision(
            flagKey: flag.key,
            variationKey: result.variationKey,
            enabled: result.enabled,
            ruleKey: result.ruleKey,
            ruleType: result.ruleType,
            variables: result.variables
        )

        lock.withLock { _cachedDecisions[flagKey] = result.variationKey }
        trackExposure(decision)

        return decision
    }

    /// Evaluate all feature flags for this user.
    ///
    /// Archived flags are excluded from the result.
    /// Bots receive `"off"` for all flags and no exposure events are fired.
    public func decideAll() -> SignaKitDecisions {
        if _isBot { return botDecisions() }

        let decisions = evaluateAllFlags(config, userId: userId, attributes: attributes)

        lock.withLock {
            _cachedDecisions = [:]
            for (key, decision) in decisions {
                _cachedDecisions[key] = decision.variationKey
            }
        }
        for decision in decisions.values {
            trackExposure(decision)
        }

        return decisions
    }

    /// Track a conversion event for this user.
    ///
    /// Cached flag decisions are included for experiment attribution.
    /// Events from bots are silently dropped.
    ///
    /// ```swift
    /// // Simple event
    /// await userContext.trackEvent("signup")
    ///
    /// // Event with revenue value
    /// await userContext.trackEvent("purchase", options: .init(value: 99.99))
    /// ```
    public func trackEvent(_ eventKey: String, options: TrackEventOptions = TrackEventOptions()) async {
        guard !_isBot else { return }

        let sanitizedKey = String(eventKey.prefix(Constants.maxEventKeyLength))
        let sanitizedUserId = String(userId.prefix(Constants.maxUserIDLength))
        let cachedDecisions = lock.withLock { _cachedDecisions }

        var event = SignaKitEvent(
            eventKey: sanitizedKey,
            userId: sanitizedUserId,
            timestamp: ISO8601DateFormatter().string(from: Date()),
            attributes: sanitizeAttributes(attributes),
            decisions: cachedDecisions.isEmpty ? nil : cachedDecisions,
            value: options.value,
            metadata: nil
        )

        if let metadata = options.metadata {
            let encoded = (try? JSONEncoder().encode(metadata)).flatMap { String(data: $0, encoding: .utf8) }
            if let encoded, encoded.utf8.count <= Constants.maxMetadataSizeBytes {
                event = SignaKitEvent(
                    eventKey: event.eventKey,
                    userId: event.userId,
                    timestamp: event.timestamp,
                    attributes: event.attributes,
                    decisions: event.decisions,
                    value: event.value,
                    metadata: metadata
                )
            } else {
                print("[SignaKit] metadata exceeds \(Constants.maxMetadataSizeBytes) bytes, dropping")
            }
        }

        await sendEvent(event)
    }

    // MARK: - Internal Helpers

    private func botDecisions() -> SignaKitDecisions {
        var decisions = SignaKitDecisions()
        for flag in config.flags where flag.status != .archived {
            decisions[flag.key] = SignaKitDecision(
                flagKey: flag.key,
                variationKey: "off",
                enabled: false,
                ruleKey: nil,
                ruleType: nil,
                variables: [:]
            )
        }
        return decisions
    }

    /// Fire-and-forget exposure event. Skipped for `targeted` rules.
    private func trackExposure(_ decision: SignaKitDecision) {
        guard decision.ruleType != .targeted else { return }

        let event = SignaKitEvent(
            eventKey: "$exposure",
            userId: String(userId.prefix(Constants.maxUserIDLength)),
            timestamp: ISO8601DateFormatter().string(from: Date()),
            attributes: sanitizeAttributes(attributes),
            decisions: [decision.flagKey: decision.variationKey],
            value: nil,
            metadata: nil
        )

        Task {
            await sendEvent(event)
        }
    }

    private func sendEvent(_ event: SignaKitEvent) async {
        guard let url = URL(string: Constants.eventsURL) else { return }

        do {
            let payload = EventsPayload(events: [event])
            let body = try JSONEncoder().encode(payload)

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(sdkKey, forHTTPHeaderField: "X-SDK-Key")
            request.httpBody = body

            let (_, response) = try await urlSession.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                print("[SignaKit] Failed to send event: HTTP \(http.statusCode)")
            }
        } catch {
            print("[SignaKit] Failed to send event: \(error)")
        }
    }
}

// MARK: - Attribute Sanitization

func sanitizeAttributes(_ attributes: UserAttributes) -> UserAttributes? {
    guard !attributes.isEmpty else { return nil }

    var result = UserAttributes()
    let keys = Array(attributes.keys.prefix(Constants.maxAttributesCount))

    for key in keys {
        let sanitizedKey = String(key.prefix(Constants.maxAttributeKeyLength))
        guard let value = attributes[key] else { continue }
        switch value {
        case .string(let s):
            result[sanitizedKey] = .string(String(s.prefix(Constants.maxAttributeValueLength)))
        case .strings(let arr):
            result[sanitizedKey] = .strings(
                Array(arr.prefix(100)).map { String($0.prefix(Constants.maxAttributeValueLength)) }
            )
        default:
            result[sanitizedKey] = value
        }
    }

    return result.isEmpty ? nil : result
}

// MARK: - SignaKitClient

/// The SignaKit Feature Flags client.
///
/// Create once at app startup via `SignaKit.createInstance()`, call `onReady()`,
/// then use `createUserContext()` on each request/user session to evaluate flags.
public final class SignaKitClient: Sendable {
    private let configManager: ConfigManager
    private let sdkKey: String
    private let pollingInterval: TimeInterval
    private let urlSession: URLSession
    private let readyTask: Task<OnReadyResult, Never>

    init(
        sdkKey: String,
        pollingInterval: TimeInterval,
        httpClient: HTTPClient,
        urlSession: URLSession
    ) throws {
        let parsed = try parseSdkKey(sdkKey)

        // Create local references so the Task closure captures them directly
        // rather than capturing `self` before initialization is complete.
        let cm = ConfigManager(
            orgId: parsed.orgId,
            projectId: parsed.projectId,
            environment: parsed.environment,
            httpClient: httpClient
        )
        let interval = pollingInterval

        self.sdkKey = sdkKey
        self.pollingInterval = pollingInterval
        self.urlSession = urlSession
        self.configManager = cm
        self.readyTask = Task {
            do {
                try await cm.fetchConfig()
                if interval > 0 {
                    await cm.startPolling(interval: interval)
                }
                return OnReadyResult(success: true, reason: nil)
            } catch {
                return OnReadyResult(success: false, reason: error.localizedDescription)
            }
        }
    }

    /// Wait for the client to finish loading flag config from the CDN.
    /// Returns `{ success: true }` on success, or `{ success: false, reason: ... }` on failure.
    public func onReady() async -> OnReadyResult {
        await readyTask.value
    }

    /// Stop the background polling loop and release resources.
    /// Call this when the client is no longer needed (e.g., in tests or on app teardown).
    public func destroy() async {
        await configManager.stopPolling()
    }

    /// Create a user context for evaluating flags.
    ///
    /// Returns `nil` if the client is not yet ready — call `onReady()` first.
    ///
    /// ```swift
    /// let ctx = await client.createUserContext("user-123", attributes: ["plan": .string("premium")])
    /// let decision = ctx?.decide("new-feature")
    /// ```
    public func createUserContext(
        _ userId: String,
        attributes: UserAttributes = [:]
    ) async -> SignaKitUserContext? {
        guard let config = await configManager.getConfig() else {
            print("[SignaKit] SignaKitClient is not ready. Call onReady() first.")
            return nil
        }
        return SignaKitUserContext(
            config: config,
            sdkKey: sdkKey,
            userId: userId,
            attributes: attributes,
            urlSession: urlSession
        )
    }
}
