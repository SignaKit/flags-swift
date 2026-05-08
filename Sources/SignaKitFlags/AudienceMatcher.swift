/// Audience matching logic for evaluating user attributes against audience conditions.

/// Evaluate a single condition against user attributes.
func matchesCondition(_ condition: AudienceCondition, attributes: UserAttributes?) -> Bool {
    guard let attributes else { return false }
    guard let attrValue = attributes[condition.attribute] else { return false }

    switch condition.op {
    case .equals:
        return attributeValueEquals(attrValue, condition.value)

    case .notEquals:
        return !attributeValueEquals(attrValue, condition.value)

    case .greaterThan:
        guard case .number(let n) = attrValue, case .number(let v) = condition.value else { return false }
        return n > v

    case .lessThan:
        guard case .number(let n) = attrValue, case .number(let v) = condition.value else { return false }
        return n < v

    case .greaterThanOrEquals:
        guard case .number(let n) = attrValue, case .number(let v) = condition.value else { return false }
        return n >= v

    case .lessThanOrEquals:
        guard case .number(let n) = attrValue, case .number(let v) = condition.value else { return false }
        return n <= v

    case .in:
        guard case .strings(let arr) = condition.value else { return false }
        switch attrValue {
        case .string(let s): return arr.contains(s)
        default: return false
        }

    case .notIn:
        guard case .strings(let arr) = condition.value else { return true }
        switch attrValue {
        case .string(let s): return !arr.contains(s)
        default: return true
        }

    case .contains:
        switch (attrValue, condition.value) {
        case (.string(let s), .string(let v)): return s.contains(v)
        case (.strings(let arr), .string(let v)): return arr.contains(v)
        default: return false
        }

    case .notContains:
        switch (attrValue, condition.value) {
        case (.string(let s), .string(let v)): return !s.contains(v)
        case (.strings(let arr), .string(let v)): return !arr.contains(v)
        default: return true
        }
    }
}

/// Evaluate a single audience against user attributes.
/// An audience matches only if ALL of its conditions match (AND logic within an audience).
func matchesAudience(_ audience: ConfigRuleAudience, attributes: UserAttributes?) -> Bool {
    audience.conditions.allSatisfy { matchesCondition($0, attributes: attributes) }
}

/// Evaluate multiple audiences against user attributes.
/// - `any` → OR logic: at least one audience must match
/// - `all` (default) → AND logic: every audience must match
/// - No audiences specified → matches all users
func matchesAudiences(
    _ audiences: [ConfigRuleAudience]?,
    matchType: AudienceMatchType?,
    attributes: UserAttributes?
) -> Bool {
    guard let audiences, !audiences.isEmpty else { return true }

    if matchType == .any {
        return audiences.contains { matchesAudience($0, attributes: attributes) }
    } else {
        return audiences.allSatisfy { matchesAudience($0, attributes: attributes) }
    }
}

// MARK: - Helpers

private func attributeValueEquals(_ attr: AttributeValue, _ condition: ConditionValue) -> Bool {
    switch (attr, condition) {
    case (.string(let s), .string(let v)): return s == v
    case (.number(let n), .number(let v)): return n == v
    case (.boolean(let b), .boolean(let v)): return b == v
    default: return false
    }
}
