import Foundation
import Testing
@testable import SignaKitFlags

@Suite("SignaKitClient")
struct SignaKitClientTests {

    // MARK: - createInstance

    @Test func createInstanceWithValidKeySucceeds() {
        let client = SignaKit.createInstance(config: .init(sdkKey: testSdkKey))
        #expect(client != nil)
    }

    @Test func createInstanceWithInvalidKeyReturnsNil() {
        let client = SignaKit.createInstance(config: .init(sdkKey: "bad-key"))
        #expect(client == nil)
    }

    // MARK: - onReady

    @Test func onReadySuccessWhenConfigFetchSucceeds() async throws {
        let client = try makeClient()
        let result = await client.onReady()
        #expect(result.success)
        #expect(result.reason == nil)
    }

    @Test func onReadyFailureWhenConfigFetchFails() async throws {
        let client = try makeClient(httpClient: MockHTTPClient { _ in throw URLError(.notConnectedToInternet) })
        let result = await client.onReady()
        #expect(!result.success)
        #expect(result.reason != nil)
    }

    // MARK: - createUserContext

    @Test func createUserContextReturnsNilBeforeReady() async throws {
        // A mock that hangs forever — config will never load
        let neverClient = MockHTTPClient { _ in
            try await Task.sleep(nanoseconds: 10_000_000_000)
            throw URLError(.timedOut)
        }
        let client = try makeClient(httpClient: neverClient)
        // Don't await onReady() — context must be nil because config is not loaded
        let ctx = await client.createUserContext("user-1")
        #expect(ctx == nil)
    }

    @Test func createUserContextReturnsContextAfterReady() async throws {
        let client = try makeClient()
        _ = await client.onReady()
        let ctx = await client.createUserContext("user-1", attributes: ["plan": .string("premium")])
        #expect(ctx != nil)
        #expect(ctx?.userId == "user-1")
    }

    @Test func userContextStripsUserAgentFromAttributes() async throws {
        let client = try makeClient()
        _ = await client.onReady()
        let ctx = await client.createUserContext("user-1", attributes: [
            "plan": .string("premium"),
            "$userAgent": .string("Mozilla/5.0 (compatible; Googlebot/2.1)"),
        ])
        #expect(ctx?.attributes["$userAgent"] == nil, "$userAgent should be stripped")
        #expect(ctx?.attributes["plan"] == .string("premium"))
    }

    // MARK: - decide

    @Test func decideReturnsCorrectVariationForKnownFlag() async throws {
        let ctx = try await makeReadyContext("user-1")
        // new-checkout-flow: 100% traffic targeted rule — all users get "on"
        let decision = ctx.decide("new-checkout-flow")
        #expect(decision != nil)
        #expect(decision?.variationKey == "on")
        #expect(decision?.enabled == true)
        #expect(decision?.flagKey == "new-checkout-flow")
    }

    @Test func decideReturnsNilForUnknownFlag() async throws {
        let ctx = try await makeReadyContext("user-1")
        #expect(ctx.decide("does-not-exist") == nil)
    }

    @Test func decideReturnsOffForDisabledFlag() async throws {
        let ctx = try await makeReadyContext("user-1")
        let decision = ctx.decide("disabled-flag")
        #expect(decision?.variationKey == "off")
        #expect(decision?.enabled == false)
    }

    @Test func decideIsDeterministic() async throws {
        let ctx = try await makeReadyContext("deterministic-user")
        let d1 = ctx.decide("premium-features")
        let d2 = ctx.decide("premium-features")
        #expect(d1?.variationKey == d2?.variationKey)
    }

    // MARK: - decide — bot behavior

    @Test func googlebotGetsOffVariation() async throws {
        let ctx = try await makeReadyContext("user-1", userAgent: "Mozilla/5.0 (compatible; Googlebot/2.1)")
        #expect(ctx._isBot)
        let decision = ctx.decide("new-checkout-flow")
        #expect(decision?.variationKey == "off")
        #expect(decision?.enabled == false)
    }

    @Test func curlIsDetectedAsBot() async throws {
        let ctx = try await makeReadyContext("user-1", userAgent: "curl/7.68.0")
        #expect(ctx._isBot)
    }

    @Test func pythonRequestsIsDetectedAsBot() async throws {
        let ctx = try await makeReadyContext("user-1", userAgent: "python-requests/2.28.0")
        #expect(ctx._isBot)
    }

    @Test func realBrowserIsNotABot() async throws {
        let ua = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
        let ctx = try await makeReadyContext("user-1", userAgent: ua)
        #expect(!ctx._isBot)
    }

    // MARK: - decideAll

    @Test func decideAllExcludesArchivedFlag() async throws {
        let ctx = try await makeReadyContext("user-1")
        #expect(ctx.decideAll()["archived-flag"] == nil)
    }

    @Test func decideAllIncludesDisabledFlagAsOff() async throws {
        let ctx = try await makeReadyContext("user-1")
        let decisions = ctx.decideAll()
        #expect(decisions["disabled-flag"]?.variationKey == "off")
        #expect(decisions["disabled-flag"]?.enabled == false)
    }

    @Test func decideAllReturnsAllActiveFlags() async throws {
        let ctx = try await makeReadyContext("user-1")
        let decisions = ctx.decideAll()
        #expect(decisions["premium-features"] != nil)
        #expect(decisions["new-checkout-flow"] != nil)
        #expect(decisions["dark-mode"] != nil)
        #expect(decisions["disabled-flag"] != nil)
        #expect(decisions["test-variables"] != nil)
        #expect(decisions["archived-flag"] == nil)
    }

    @Test func decideAllForBotReturnsOffForEverything() async throws {
        let ctx = try await makeReadyContext("user-1", userAgent: "Googlebot/2.1")
        let decisions = ctx.decideAll()
        #expect(decisions.values.allSatisfy { $0.variationKey == "off" && !$0.enabled })
    }

    @Test func decideAllIsDeterministic() async throws {
        let ctx = try await makeReadyContext("consistent-user")
        let d1 = ctx.decideAll()
        let d2 = ctx.decideAll()
        for key in d1.keys {
            #expect(d1[key]?.variationKey == d2[key]?.variationKey)
        }
    }

    // MARK: - Flag variables

    @Test func decideIncludesVariableDefaults() async throws {
        let ctx = try await makeReadyContext("user-1")
        let decision = ctx.decide("test-variables")
        #expect(decision?.variables["title"] != nil)
        #expect(decision?.variables["count"] != nil)
        #expect(decision?.variables["enabled"] != nil)
    }

    @Test func flagWithNoVariablesHasEmptyDict() async throws {
        let ctx = try await makeReadyContext("user-1")
        let decision = ctx.decide("dark-mode")
        #expect(decision?.variables.isEmpty == true)
    }

    // MARK: - Allowlist

    @Test func allowlistedUserAlwaysGetsSpecifiedVariation() async throws {
        let ctx = try await makeReadyContext("allowlisted-user")
        let decision = ctx.decide("new-checkout-flow")
        #expect(decision?.variationKey == "on")
        #expect(decision?.ruleKey == "beta-rollout")
    }

    // MARK: - destroy

    @Test func destroyStopsPollingButClientRemainsUsable() async throws {
        let client = try makeClient()
        _ = await client.onReady()
        await client.destroy()
        // Config is still cached — user context creation still works
        let ctx = await client.createUserContext("user-1")
        #expect(ctx != nil)
    }
}

// MARK: - Test Helpers

private func makeClient(httpClient: HTTPClient? = nil) throws -> SignaKitClient {
    let http: HTTPClient
    if let httpClient {
        http = httpClient
    } else {
        let configData = try encodedTestConfig()
        http = MockHTTPClient { request in mockResponse(url: request.url!, data: configData) }
    }
    return try SignaKitClient(
        sdkKey: testSdkKey,
        pollingInterval: 0,
        httpClient: http,
        urlSession: URLSession.shared
    )
}

private func makeReadyContext(
    _ userId: String,
    userAgent: String? = nil
) async throws -> SignaKitUserContext {
    let client = try makeClient()
    _ = await client.onReady()
    var attributes: UserAttributes = [:]
    if let ua = userAgent { attributes["$userAgent"] = .string(ua) }
    guard let ctx = await client.createUserContext(userId, attributes: attributes) else {
        throw URLError(.unknown) // never happens after onReady succeeds
    }
    return ctx
}
