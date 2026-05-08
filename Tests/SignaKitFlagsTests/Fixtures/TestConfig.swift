import Foundation
@testable import SignaKitFlags

// MARK: - Test fixtures matching the flags-node SDK test fixtures

let testSdkKey = "sk_dev_testorg_testproj_abc123"

/// A mock ProjectConfig with 6 flags covering all evaluation paths.
let testConfig = ProjectConfig(
    projectId: "testproj",
    environmentKey: .development,
    sdkKey: testSdkKey,
    version: 1,
    flags: [
        premiumFeaturesFlag,
        newCheckoutFlowFlag,
        darkModeFlag,
        disabledFlag,
        archivedFlag,
        testVariablesFlag,
    ],
    generatedAt: "2024-01-01T00:00:00.000Z"
)

// MARK: - Flag 1: A/B test with audience targeting

let premiumFeaturesFlag = ConfigFlag(
    id: "flag-1",
    key: "premium-features",
    variations: [
        Variation(key: "control", variables: ["color": .string("blue")]),
        Variation(key: "treatment", variables: ["color": .string("green")]),
    ],
    variables: [
        FlagVariable(key: "color", type: .string, defaultValue: .string("blue")),
    ],
    allocation: VariationAllocation(ranges: [
        VariationAllocationRange(variation: "control", start: 0, end: 9999),
    ]),
    salt: "premium-features-salt",
    status: .active,
    running: true,
    rules: [
        ConfigRule(
            ruleKey: "premium-ab-test",
            ruleType: .abTest,
            audienceMatchType: .any,
            audiences: [
                ConfigRuleAudience(conditions: [
                    AudienceCondition(
                        attribute: "plan",
                        op: .equals,
                        value: .string("premium")
                    ),
                ]),
            ],
            trafficPercentage: 50,
            variationAllocation: VariationAllocation(ranges: [
                VariationAllocationRange(variation: "control", start: 0, end: 4999),
                VariationAllocationRange(variation: "treatment", start: 5000, end: 9999),
            ]),
            allowlist: nil,
            eventKeys: ["purchase"],
            primaryEventKey: "purchase"
        ),
    ]
)

// MARK: - Flag 2: Targeted rollout (no audience, 100% traffic)

let newCheckoutFlowFlag = ConfigFlag(
    id: "flag-2",
    key: "new-checkout-flow",
    variations: [
        Variation(key: "off", variables: nil),
        Variation(key: "on", variables: nil),
    ],
    variables: nil,
    allocation: VariationAllocation(ranges: [
        VariationAllocationRange(variation: "off", start: 0, end: 9999),
    ]),
    salt: "new-checkout-flow-salt",
    status: .active,
    running: true,
    rules: [
        ConfigRule(
            ruleKey: "beta-rollout",
            ruleType: .targeted,
            audienceMatchType: nil,
            audiences: nil,
            trafficPercentage: 100,
            variationAllocation: VariationAllocation(ranges: [
                VariationAllocationRange(variation: "on", start: 0, end: 9999),
            ]),
            allowlist: [
                AllowlistEntry(userId: "allowlisted-user", variation: "on"),
            ],
            eventKeys: nil,
            primaryEventKey: nil
        ),
    ]
)

// MARK: - Flag 3: Always-on (100% default allocation, no rules)

let darkModeFlag = ConfigFlag(
    id: "flag-3",
    key: "dark-mode",
    variations: [
        Variation(key: "off", variables: nil),
        Variation(key: "on", variables: nil),
    ],
    variables: nil,
    allocation: VariationAllocation(ranges: [
        VariationAllocationRange(variation: "on", start: 0, end: 9999),
    ]),
    salt: "dark-mode-salt",
    status: .active,
    running: true,
    rules: nil
)

// MARK: - Flag 4: Disabled (running: false)

let disabledFlag = ConfigFlag(
    id: "flag-4",
    key: "disabled-flag",
    variations: [
        Variation(key: "off", variables: nil),
        Variation(key: "on", variables: nil),
    ],
    variables: nil,
    allocation: VariationAllocation(ranges: [
        VariationAllocationRange(variation: "on", start: 0, end: 9999),
    ]),
    salt: "disabled-flag-salt",
    status: .active,
    running: false,
    rules: nil
)

// MARK: - Flag 5: Archived (excluded from decideAll)

let archivedFlag = ConfigFlag(
    id: "flag-5",
    key: "archived-flag",
    variations: [
        Variation(key: "off", variables: nil),
        Variation(key: "on", variables: nil),
    ],
    variables: nil,
    allocation: VariationAllocation(ranges: [
        VariationAllocationRange(variation: "on", start: 0, end: 9999),
    ]),
    salt: "archived-flag-salt",
    status: .archived,
    running: true,
    rules: nil
)

// MARK: - Flag 6: Multiple variable types

let testVariablesFlag = ConfigFlag(
    id: "flag-6",
    key: "test-variables",
    variations: [
        Variation(key: "control", variables: nil),
        Variation(
            key: "treatment",
            variables: [
                "title": .string("New Title"),
                "count": .number(42),
                "enabled": .boolean(true),
            ]
        ),
    ],
    variables: [
        FlagVariable(key: "title", type: .string, defaultValue: .string("Default Title")),
        FlagVariable(key: "count", type: .number, defaultValue: .number(0)),
        FlagVariable(key: "enabled", type: .boolean, defaultValue: .boolean(false)),
    ],
    allocation: VariationAllocation(ranges: [
        VariationAllocationRange(variation: "control", start: 0, end: 4999),
        VariationAllocationRange(variation: "treatment", start: 5000, end: 9999),
    ]),
    salt: "test-variables-salt",
    status: .active,
    running: true,
    rules: nil
)

// MARK: - Mock HTTP Client

final class MockHTTPClient: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _handler: @Sendable (URLRequest) async throws -> (Data, URLResponse)

    init(handler: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)) {
        self._handler = handler
    }

    var handler: @Sendable (URLRequest) async throws -> (Data, URLResponse) {
        get { lock.withLock { _handler } }
        set { lock.withLock { _handler = newValue } }
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await handler(request)
    }
}

func mockResponse(url: URL, data: Data, statusCode: Int = 200, etag: String? = nil) -> (Data, URLResponse) {
    var headers: [String: String] = [:]
    if let etag { headers["ETag"] = etag }
    let response = HTTPURLResponse(
        url: url,
        statusCode: statusCode,
        httpVersion: "HTTP/1.1",
        headerFields: headers
    )!
    return (data, response)
}

func encodedTestConfig() throws -> Data {
    try JSONEncoder().encode(testConfig)
}
