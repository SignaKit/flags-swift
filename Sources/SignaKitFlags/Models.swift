import Foundation

// MARK: - Public API Types

/// Configuration for creating a SignaKit client instance.
public struct SignaKitClientConfig: Sendable {
    /// SDK key identifying the org, project, and environment.
    /// Format: sk_{env}_{orgId}_{projectId}_{random}
    public let sdkKey: String

    /// How often to re-fetch flag config from the CDN.
    /// Uses ETags so a no-op poll is a lightweight conditional GET (304).
    /// Set to 0 to disable polling. Default: 30 seconds.
    public let pollingInterval: TimeInterval

    public init(sdkKey: String, pollingInterval: TimeInterval = 30) {
        self.sdkKey = sdkKey
        self.pollingInterval = pollingInterval
    }
}

/// Result returned by `onReady()`.
public struct OnReadyResult: Sendable {
    public let success: Bool
    public let reason: String?
}

/// A single attribute value for user targeting.
public enum AttributeValue: Sendable, Equatable {
    case string(String)
    case number(Double)
    case boolean(Bool)
    case strings([String])
}

/// User attributes used for audience targeting and bot detection.
/// Use the `"$userAgent"` string key with an `.string` value for bot detection.
public typealias UserAttributes = [String: AttributeValue]

/// A resolved variable value from a flag decision.
public enum VariableValue: Sendable, Codable, Equatable {
    case string(String)
    case number(Double)
    case boolean(Bool)
    case json([String: VariableValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let v = try? container.decode(Bool.self) { self = .boolean(v); return }
        if let v = try? container.decode(Double.self) { self = .number(v); return }
        if let v = try? container.decode(String.self) { self = .string(v); return }
        if let v = try? container.decode([String: VariableValue].self) { self = .json(v); return }
        throw DecodingError.typeMismatch(
            VariableValue.self,
            .init(codingPath: decoder.codingPath, debugDescription: "Cannot decode VariableValue")
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let v): try container.encode(v)
        case .number(let v): try container.encode(v)
        case .boolean(let v): try container.encode(v)
        case .json(let v): try container.encode(v)
        }
    }
}

/// The result of evaluating a feature flag for a user.
public struct SignaKitDecision: Sendable {
    public let flagKey: String
    public let variationKey: String
    public let enabled: Bool
    public let ruleKey: String?
    /// The rule type that produced this decision, or `nil` for default/disabled paths.
    /// `targeted` rules are simple feature-flag rollouts — the SDK skips `$exposure`
    /// events for them since there is no experiment to attribute.
    public let ruleType: RuleType?
    public let variables: [String: VariableValue]
}

/// All flag decisions for a user.
public typealias SignaKitDecisions = [String: SignaKitDecision]

/// A flexible JSON value used for event metadata.
public enum JSONValue: Codable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null; return }
        if let v = try? container.decode(Bool.self) { self = .bool(v); return }
        if let v = try? container.decode(Double.self) { self = .number(v); return }
        if let v = try? container.decode(String.self) { self = .string(v); return }
        if let v = try? container.decode([JSONValue].self) { self = .array(v); return }
        if let v = try? container.decode([String: JSONValue].self) { self = .object(v); return }
        throw DecodingError.typeMismatch(
            JSONValue.self,
            .init(codingPath: decoder.codingPath, debugDescription: "Cannot decode JSONValue")
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let v): try container.encode(v)
        case .number(let v): try container.encode(v)
        case .bool(let v): try container.encode(v)
        case .null: try container.encodeNil()
        case .array(let v): try container.encode(v)
        case .object(let v): try container.encode(v)
        }
    }
}

/// Options for `trackEvent()`.
public struct TrackEventOptions: Sendable {
    public let value: Double?
    public let metadata: [String: JSONValue]?

    public init(value: Double? = nil, metadata: [String: JSONValue]? = nil) {
        self.value = value
        self.metadata = metadata
    }
}

// MARK: - Config Enums (public for decision type info)

public enum RuleType: String, Codable, Sendable {
    case abTest = "ab-test"
    case multiArmedBandit = "multi-armed-bandit"
    case targeted
}

// MARK: - Internal Config Models (from CDN)

enum Environment: String, Codable, Sendable {
    case development, production
}

enum AudienceMatchType: String, Codable, Sendable {
    case any, all
}

enum FlagStatus: String, Codable, Sendable {
    case active, archived
}

enum ConditionOperator: String, Codable, Sendable {
    case equals
    case notEquals = "not_equals"
    case greaterThan = "greater_than"
    case lessThan = "less_than"
    case greaterThanOrEquals = "greater_than_or_equals"
    case lessThanOrEquals = "less_than_or_equals"
    case `in`
    case notIn = "not_in"
    case contains
    case notContains = "not_contains"
}

/// A polymorphic value in an audience condition. Can be string, number, boolean, or string array.
enum ConditionValue: Codable, Sendable {
    case string(String)
    case number(Double)
    case boolean(Bool)
    case strings([String])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let v = try? container.decode(Bool.self) { self = .boolean(v); return }
        if let v = try? container.decode(Double.self) { self = .number(v); return }
        if let v = try? container.decode(String.self) { self = .string(v); return }
        if let v = try? container.decode([String].self) { self = .strings(v); return }
        throw DecodingError.typeMismatch(
            ConditionValue.self,
            .init(codingPath: decoder.codingPath, debugDescription: "Cannot decode ConditionValue")
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let v): try container.encode(v)
        case .number(let v): try container.encode(v)
        case .boolean(let v): try container.encode(v)
        case .strings(let v): try container.encode(v)
        }
    }
}

struct AudienceCondition: Codable, Sendable {
    let attribute: String
    let op: ConditionOperator
    let value: ConditionValue

    enum CodingKeys: String, CodingKey {
        case attribute
        case op = "operator"
        case value
    }
}

struct ConfigRuleAudience: Codable, Sendable {
    let conditions: [AudienceCondition]
}

struct AllowlistEntry: Codable, Sendable {
    let userId: String
    let variation: String
}

struct VariationAllocationRange: Codable, Sendable {
    let variation: String
    let start: Int
    let end: Int
}

struct VariationAllocation: Codable, Sendable {
    let ranges: [VariationAllocationRange]
}

struct Variation: Codable, Sendable {
    let key: String
    let variables: [String: VariableValue]?
}

enum VariableType: String, Codable, Sendable {
    case string, number, boolean, json
}

struct FlagVariable: Codable, Sendable {
    let key: String
    let type: VariableType
    let defaultValue: VariableValue
}

struct ConfigRule: Codable, Sendable {
    let ruleKey: String
    let ruleType: RuleType
    let audienceMatchType: AudienceMatchType?
    let audiences: [ConfigRuleAudience]?
    let trafficPercentage: Double
    let variationAllocation: VariationAllocation
    let allowlist: [AllowlistEntry]?
    let eventKeys: [String]?
    let primaryEventKey: String?
}

struct ConfigFlag: Codable, Sendable {
    let id: String
    let key: String
    let variations: [Variation]
    let variables: [FlagVariable]?
    let allocation: VariationAllocation
    let salt: String
    let status: FlagStatus
    let running: Bool
    let rules: [ConfigRule]?
}

struct ProjectConfig: Codable, Sendable {
    let projectId: String
    let environmentKey: Environment
    let sdkKey: String
    let version: Int
    let flags: [ConfigFlag]
    let generatedAt: String
}

// MARK: - Internal Event Types

struct SignaKitEvent: Encodable {
    let eventKey: String
    let userId: String
    let timestamp: String
    let attributes: UserAttributes?
    let decisions: [String: String]?
    let value: Double?
    let metadata: [String: JSONValue]?

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(eventKey, forKey: .eventKey)
        try container.encode(userId, forKey: .userId)
        try container.encode(timestamp, forKey: .timestamp)
        if let attributes, !attributes.isEmpty {
            var attrsContainer = container.nestedContainer(keyedBy: DynamicKey.self, forKey: .attributes)
            for (key, value) in attributes {
                let dynKey = DynamicKey(stringValue: key)
                switch value {
                case .string(let s): try attrsContainer.encode(s, forKey: dynKey)
                case .number(let n): try attrsContainer.encode(n, forKey: dynKey)
                case .boolean(let b): try attrsContainer.encode(b, forKey: dynKey)
                case .strings(let arr): try attrsContainer.encode(arr, forKey: dynKey)
                }
            }
        }
        try container.encodeIfPresent(decisions, forKey: .decisions)
        try container.encodeIfPresent(value, forKey: .value)
        try container.encodeIfPresent(metadata, forKey: .metadata)
    }

    enum CodingKeys: String, CodingKey {
        case eventKey, userId, timestamp, attributes, decisions, value, metadata
    }

    struct DynamicKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }
}

struct EventsPayload: Encodable {
    let events: [SignaKitEvent]
}
