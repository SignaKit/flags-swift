import Testing
@testable import SignaKitFlags

@Suite("Evaluator")
struct EvaluatorTests {

    // MARK: - Archived flag

    @Test func archivedFlagReturnsNil() {
        let result = evaluateFlag(archivedFlag, userId: "user-1", attributes: nil)
        #expect(result == nil, "Archived flags must return nil")
    }

    // MARK: - Disabled flag (running: false)

    @Test func disabledFlagReturnsOff() {
        let result = evaluateFlag(disabledFlag, userId: "user-1", attributes: nil)
        #expect(result != nil)
        #expect(result?.variationKey == "off")
        #expect(result?.enabled == false)
        #expect(result?.ruleKey == nil)
        #expect(result?.ruleType == nil)
    }

    // MARK: - Default allocation (no rules)

    @Test func defaultAllocationWithNoRules() {
        // darkModeFlag has 100% default allocation to "on"
        let result = evaluateFlag(darkModeFlag, userId: "user-1", attributes: nil)
        #expect(result?.variationKey == "on")
        #expect(result?.enabled == true)
        #expect(result?.ruleKey == nil)
    }

    // MARK: - Allowlist

    @Test func allowlistedUserGetsSpecifiedVariation() {
        let result = evaluateFlag(newCheckoutFlowFlag, userId: "allowlisted-user", attributes: nil)
        #expect(result?.variationKey == "on")
        #expect(result?.ruleKey == "beta-rollout")
        #expect(result?.enabled == true)
    }

    // MARK: - Audience targeting

    @Test func userMatchingAudienceIsEvaluatedInRule() {
        // 50% traffic means ~500 of 1000 premium users should land in the rule
        var ruleResult: EvaluationResult?
        for i in 0..<1000 {
            let result = evaluateFlag(premiumFeaturesFlag, userId: "user-\(i)", attributes: ["plan": .string("premium")])
            if result?.ruleKey != nil { ruleResult = result; break }
        }
        guard let r = ruleResult else {
            Issue.record("Could not find a user in the premium-ab-test rule after 1000 attempts")
            return
        }
        #expect(r.ruleKey == "premium-ab-test")
        #expect(r.ruleType == .abTest)
    }

    @Test func userNotMatchingAudienceFallsToDefault() {
        let result = evaluateFlag(premiumFeaturesFlag, userId: "user-free", attributes: ["plan": .string("free")])
        #expect(result?.ruleKey == nil, "Free user should fall to default allocation")
        #expect(result?.variationKey == "control") // default is 100% control
    }

    // MARK: - Targeted rollout (100% traffic, no audience)

    @Test func targetedRuleMatchesAllUsers() {
        let result = evaluateFlag(newCheckoutFlowFlag, userId: "any-user", attributes: nil)
        #expect(result?.variationKey == "on")
        #expect(result?.ruleType == .targeted)
    }

    // MARK: - Traffic allocation

    @Test func zeroPercentTrafficNeverMatchesRule() {
        let flag = ConfigFlag(
            id: "zero-traffic",
            key: "zero-traffic",
            variations: [
                Variation(key: "off", variables: nil),
                Variation(key: "on", variables: nil),
            ],
            variables: nil,
            allocation: VariationAllocation(ranges: [
                VariationAllocationRange(variation: "off", start: 0, end: 9999),
            ]),
            salt: "zero-traffic-salt",
            status: .active,
            running: true,
            rules: [
                ConfigRule(
                    ruleKey: "rule-1",
                    ruleType: .abTest,
                    audienceMatchType: nil,
                    audiences: nil,
                    trafficPercentage: 0,
                    variationAllocation: VariationAllocation(ranges: [
                        VariationAllocationRange(variation: "on", start: 0, end: 9999),
                    ]),
                    allowlist: nil,
                    eventKeys: nil,
                    primaryEventKey: nil
                ),
            ]
        )
        for i in 0..<20 {
            let result = evaluateFlag(flag, userId: "user-\(i)", attributes: nil)
            #expect(result?.ruleKey == nil, "0% traffic rule should never match")
        }
    }

    @Test func hundredPercentTrafficAlwaysMatchesRule() {
        let results = (0..<20).map { evaluateFlag(newCheckoutFlowFlag, userId: "user-\($0)", attributes: nil) }
        #expect(results.allSatisfy { $0?.ruleKey == "beta-rollout" })
    }

    // MARK: - Determinism

    @Test func sameUserAlwaysGetsSameVariation() {
        let variations = (0..<10).compactMap {
            evaluateFlag(premiumFeaturesFlag, userId: "consistent-user", attributes: ["plan": .string("premium")], $0)?.variationKey
        }
        #expect(variations.count == 10)
        #expect(variations.allSatisfy { $0 == variations[0] }, "Same user must always get same variation")
    }

    // MARK: - Variable resolution

    @Test func variablesAlwaysPresentRegardlessOfVariation() {
        let result = evaluateFlag(testVariablesFlag, userId: "user-1", attributes: nil)
        #expect(result?.variables["title"] != nil)
        #expect(result?.variables["count"] != nil)
        #expect(result?.variables["enabled"] != nil)
    }

    @Test func treatmentVariableOverridesDefault() {
        var treatmentResult: EvaluationResult?
        for i in 0..<1000 {
            let result = evaluateFlag(testVariablesFlag, userId: "user-\(i)", attributes: nil)
            if result?.variationKey == "treatment" { treatmentResult = result; break }
        }
        guard let r = treatmentResult else {
            Issue.record("Could not find a user in treatment after 1000 attempts")
            return
        }
        #expect(r.variables["title"] == .string("New Title"))
        #expect(r.variables["count"] == .number(42))
        #expect(r.variables["enabled"] == .boolean(true))
    }

    @Test func controlVariationUsesDefaultValues() {
        var controlResult: EvaluationResult?
        for i in 0..<1000 {
            let result = evaluateFlag(testVariablesFlag, userId: "user-\(i)", attributes: nil)
            if result?.variationKey == "control" { controlResult = result; break }
        }
        guard let r = controlResult else {
            Issue.record("Could not find a user in control after 1000 attempts")
            return
        }
        #expect(r.variables["title"] == .string("Default Title"))
        #expect(r.variables["count"] == .number(0))
        #expect(r.variables["enabled"] == .boolean(false))
    }

    // MARK: - evaluateAllFlags

    @Test func evaluateAllFlagsExcludesArchivedFlag() {
        let decisions = evaluateAllFlags(testConfig, userId: "user-1", attributes: nil)
        #expect(decisions["archived-flag"] == nil, "Archived flags must not appear in evaluateAllFlags")
    }

    @Test func evaluateAllFlagsIncludesDisabledFlagAsOff() {
        let decisions = evaluateAllFlags(testConfig, userId: "user-1", attributes: nil)
        #expect(decisions["disabled-flag"] != nil)
        #expect(decisions["disabled-flag"]?.variationKey == "off")
        #expect(decisions["disabled-flag"]?.enabled == false)
    }

    @Test func evaluateAllFlagsReturnsAllActiveFlags() {
        let decisions = evaluateAllFlags(testConfig, userId: "user-1", attributes: nil)
        #expect(decisions["premium-features"] != nil)
        #expect(decisions["new-checkout-flow"] != nil)
        #expect(decisions["dark-mode"] != nil)
        #expect(decisions["disabled-flag"] != nil)
        #expect(decisions["test-variables"] != nil)
        #expect(decisions["archived-flag"] == nil)
    }
}

// Variadic overload so the "iteration" argument can be used for uniqueness
private func evaluateFlag(
    _ flag: ConfigFlag,
    userId: String,
    attributes: UserAttributes?,
    _ iteration: Int = 0
) -> EvaluationResult? {
    SignaKitFlags.evaluateFlag(flag, userId: userId, attributes: attributes)
}
