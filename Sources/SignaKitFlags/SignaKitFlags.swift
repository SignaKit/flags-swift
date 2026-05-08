import Foundation

/// The SignaKit Feature Flags SDK entry point.
public enum SignaKit {
    /// Create a new SignaKit Feature Flags client instance.
    ///
    /// - Parameter config: Client configuration containing the SDK key and optional polling interval.
    /// - Returns: A `SignaKitClient` instance, or `nil` if the SDK key is invalid.
    ///
    /// ```swift
    /// let client = SignaKit.createInstance(config: .init(sdkKey: "sk_dev_org_proj_abc"))
    ///
    /// guard let client else {
    ///     print("Invalid SDK key")
    ///     return
    /// }
    ///
    /// let result = await client.onReady()
    /// guard result.success else {
    ///     print("Client not ready: \(result.reason ?? "unknown")")
    ///     return
    /// }
    ///
    /// let userCtx = await client.createUserContext("user-123", attributes: ["plan": .string("premium")])
    /// let decision = userCtx?.decide("new-checkout-flow")
    ///
    /// if decision?.enabled == true {
    ///     // show new checkout
    /// }
    ///
    /// await userCtx?.trackEvent("purchase", options: .init(value: 99.99))
    /// ```
    public static func createInstance(config: SignaKitClientConfig) -> SignaKitClient? {
        do {
            return try SignaKitClient(
                sdkKey: config.sdkKey,
                pollingInterval: config.pollingInterval,
                httpClient: URLSession.shared,
                urlSession: URLSession.shared
            )
        } catch {
            print("[SignaKit] Failed to create client: \(error)")
            return nil
        }
    }
}
