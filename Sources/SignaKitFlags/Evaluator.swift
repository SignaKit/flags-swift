/// Flag evaluation logic.
///
/// Evaluates a single flag or all flags for a given user context,
/// returning the variation key(s) the user should see.

struct EvaluationResult {
    let variationKey: String
    let enabled: Bool
    let ruleKey: String?
    let ruleType: RuleType?
    let variables: [String: VariableValue]
}

/// Find the variation for a given bucket within allocation ranges.
/// Ranges are inclusive on both start and end.
private func findVariationInRanges(_ allocation: VariationAllocation, bucket: Int) -> String? {
    for range in allocation.ranges {
        if bucket >= range.start && bucket <= range.end {
            return range.variation
        }
    }
    return nil
}

/// Resolve variable values for a variation by merging flag-level defaults
/// with any variation-specific overrides.
private func resolveVariables(flag: ConfigFlag, variationKey: String) -> [String: VariableValue] {
    guard let flagVars = flag.variables, !flagVars.isEmpty else { return [:] }

    let variation = flag.variations.first { $0.key == variationKey }
    let overrides = variation?.variables ?? [:]

    var resolved: [String: VariableValue] = [:]
    for def in flagVars {
        resolved[def.key] = overrides[def.key] ?? def.defaultValue
    }
    return resolved
}

/// Evaluate a single flag for a user.
///
/// Algorithm:
/// 1. If archived → return nil (excluded from results)
/// 2. If not running → return disabled decision (variationKey: "off")
/// 3. Evaluate rules in order:
///    a. Check allowlist — userId exact match returns that variation immediately
///    b. Check audience match (any/all logic)
///    c. Check traffic allocation (bucket < trafficPercentage * BUCKET_SPACE)
///    d. If all match → get variation from allocation ranges
/// 4. No rules matched → use default allocation
func evaluateFlag(
    _ flag: ConfigFlag,
    userId: String,
    attributes: UserAttributes?
) -> EvaluationResult? {
    // 1. Archived flags are excluded entirely
    if flag.status == .archived { return nil }

    // 2. Disabled flag — return 'off' with variables for the off variation
    if !flag.running {
        return EvaluationResult(
            variationKey: "off",
            enabled: false,
            ruleKey: nil,
            ruleType: nil,
            variables: resolveVariables(flag: flag, variationKey: "off")
        )
    }

    // 3. Evaluate rules in order (first matching rule wins)
    for rule in flag.rules ?? [] {
        // 3a. Allowlist check — exact userId match bypasses traffic allocation
        if let allowlist = rule.allowlist, !allowlist.isEmpty {
            if let entry = allowlist.first(where: { $0.userId == userId }) {
                return EvaluationResult(
                    variationKey: entry.variation,
                    enabled: entry.variation != "off",
                    ruleKey: rule.ruleKey,
                    ruleType: rule.ruleType,
                    variables: resolveVariables(flag: flag, variationKey: entry.variation)
                )
            }
        }

        // 3b. Audience check
        guard matchesAudiences(rule.audiences, matchType: rule.audienceMatchType, attributes: attributes) else {
            continue
        }

        // 3c. Traffic allocation — trafficPercentage is 0–100, map to 0–BUCKET_SPACE
        let trafficBucket = hashForTraffic(salt: flag.salt, userId: userId)
        let trafficThreshold = Int((rule.trafficPercentage / 100.0) * Double(Constants.bucketSpace))

        guard trafficBucket < trafficThreshold else { continue }

        // 3d. Variation allocation within this rule
        let variationBucket = hashForVariation(salt: flag.salt, userId: userId)
        if let variation = findVariationInRanges(rule.variationAllocation, bucket: variationBucket) {
            return EvaluationResult(
                variationKey: variation,
                enabled: variation != "off",
                ruleKey: rule.ruleKey,
                ruleType: rule.ruleType,
                variables: resolveVariables(flag: flag, variationKey: variation)
            )
        }
    }

    // 4. No rules matched — use default allocation
    let defaultBucket = hashForDefault(salt: flag.salt, userId: userId)
    if let variation = findVariationInRanges(flag.allocation, bucket: defaultBucket) {
        return EvaluationResult(
            variationKey: variation,
            enabled: variation != "off",
            ruleKey: nil,
            ruleType: nil,
            variables: resolveVariables(flag: flag, variationKey: variation)
        )
    }

    // Fallback — should not occur with a well-formed config
    return EvaluationResult(
        variationKey: "off",
        enabled: false,
        ruleKey: nil,
        ruleType: nil,
        variables: resolveVariables(flag: flag, variationKey: "off")
    )
}

/// Evaluate all flags in a config for a user.
/// Archived flags are excluded from the result.
func evaluateAllFlags(
    _ config: ProjectConfig,
    userId: String,
    attributes: UserAttributes?
) -> SignaKitDecisions {
    var decisions = SignaKitDecisions()
    for flag in config.flags {
        guard let result = evaluateFlag(flag, userId: userId, attributes: attributes) else { continue }
        decisions[flag.key] = SignaKitDecision(
            flagKey: flag.key,
            variationKey: result.variationKey,
            enabled: result.enabled,
            ruleKey: result.ruleKey,
            ruleType: result.ruleType,
            variables: result.variables
        )
    }
    return decisions
}
