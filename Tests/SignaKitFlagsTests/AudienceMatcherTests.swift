import Testing
@testable import SignaKitFlags

@Suite("AudienceMatcher")
struct AudienceMatcherTests {

    // MARK: - equals

    @Test func equalsString() {
        let c = cond("plan", .equals, .string("premium"))
        #expect(matchesCondition(c, attributes: ["plan": .string("premium")]))
        #expect(!matchesCondition(c, attributes: ["plan": .string("free")]))
    }

    @Test func equalsNumber() {
        let c = cond("age", .equals, .number(30))
        #expect(matchesCondition(c, attributes: ["age": .number(30)]))
        #expect(!matchesCondition(c, attributes: ["age": .number(25)]))
    }

    @Test func equalsBoolean() {
        let c = cond("verified", .equals, .boolean(true))
        #expect(matchesCondition(c, attributes: ["verified": .boolean(true)]))
        #expect(!matchesCondition(c, attributes: ["verified": .boolean(false)]))
    }

    @Test func equalsCrossTypeReturnsFalse() {
        let c = cond("val", .equals, .string("30"))
        #expect(!matchesCondition(c, attributes: ["val": .number(30)]))
    }

    // MARK: - not_equals

    @Test func notEqualsString() {
        let c = cond("plan", .notEquals, .string("premium"))
        #expect(matchesCondition(c, attributes: ["plan": .string("free")]))
        #expect(!matchesCondition(c, attributes: ["plan": .string("premium")]))
    }

    // MARK: - greater_than

    @Test func greaterThan() {
        let c = cond("age", .greaterThan, .number(18))
        #expect(matchesCondition(c, attributes: ["age": .number(19)]))
        #expect(!matchesCondition(c, attributes: ["age": .number(18)]))
        #expect(!matchesCondition(c, attributes: ["age": .number(17)]))
    }

    @Test func greaterThanWithStringAttributeReturnsFalse() {
        let c = cond("age", .greaterThan, .number(18))
        #expect(!matchesCondition(c, attributes: ["age": .string("25")]))
    }

    // MARK: - less_than

    @Test func lessThan() {
        let c = cond("age", .lessThan, .number(65))
        #expect(matchesCondition(c, attributes: ["age": .number(64)]))
        #expect(!matchesCondition(c, attributes: ["age": .number(65)]))
        #expect(!matchesCondition(c, attributes: ["age": .number(66)]))
    }

    // MARK: - greater_than_or_equals

    @Test func greaterThanOrEquals() {
        let c = cond("age", .greaterThanOrEquals, .number(18))
        #expect(matchesCondition(c, attributes: ["age": .number(18)]))
        #expect(matchesCondition(c, attributes: ["age": .number(19)]))
        #expect(!matchesCondition(c, attributes: ["age": .number(17)]))
    }

    // MARK: - less_than_or_equals

    @Test func lessThanOrEquals() {
        let c = cond("score", .lessThanOrEquals, .number(100))
        #expect(matchesCondition(c, attributes: ["score": .number(100)]))
        #expect(matchesCondition(c, attributes: ["score": .number(99)]))
        #expect(!matchesCondition(c, attributes: ["score": .number(101)]))
    }

    // MARK: - in

    @Test func inOperator() {
        let c = cond("country", .in, .strings(["US", "CA", "GB"]))
        #expect(matchesCondition(c, attributes: ["country": .string("US")]))
        #expect(matchesCondition(c, attributes: ["country": .string("CA")]))
        #expect(!matchesCondition(c, attributes: ["country": .string("DE")]))
    }

    @Test func inWithNumberAttributeReturnsFalse() {
        let c = cond("val", .in, .strings(["1", "2"]))
        #expect(!matchesCondition(c, attributes: ["val": .number(1)]))
    }

    // MARK: - not_in

    @Test func notInOperator() {
        let c = cond("country", .notIn, .strings(["CN", "RU"]))
        #expect(matchesCondition(c, attributes: ["country": .string("US")]))
        #expect(!matchesCondition(c, attributes: ["country": .string("CN")]))
    }

    // MARK: - contains

    @Test func containsString() {
        let c = cond("email", .contains, .string("@company.com"))
        #expect(matchesCondition(c, attributes: ["email": .string("alice@company.com")]))
        #expect(!matchesCondition(c, attributes: ["email": .string("alice@other.com")]))
    }

    @Test func containsStringArray() {
        let c = cond("tags", .contains, .string("beta"))
        #expect(matchesCondition(c, attributes: ["tags": .strings(["alpha", "beta"])]))
        #expect(!matchesCondition(c, attributes: ["tags": .strings(["alpha", "gamma"])]))
    }

    // MARK: - not_contains

    @Test func notContainsString() {
        let c = cond("email", .notContains, .string("@competitor.com"))
        #expect(matchesCondition(c, attributes: ["email": .string("alice@company.com")]))
        #expect(!matchesCondition(c, attributes: ["email": .string("alice@competitor.com")]))
    }

    @Test func notContainsStringArray() {
        let c = cond("tags", .notContains, .string("blocked"))
        #expect(matchesCondition(c, attributes: ["tags": .strings(["alpha", "beta"])]))
        #expect(!matchesCondition(c, attributes: ["tags": .strings(["alpha", "blocked"])]))
    }

    // MARK: - Missing attribute

    @Test func missingAttributeReturnsFalse() {
        let c = cond("plan", .equals, .string("premium"))
        #expect(!matchesCondition(c, attributes: [:]))
        #expect(!matchesCondition(c, attributes: nil))
    }

    // MARK: - matchesAudience (AND logic within an audience)

    @Test func audienceAllConditionsMustMatch() {
        let audience = ConfigRuleAudience(conditions: [
            cond("plan", .equals, .string("premium")),
            cond("age", .greaterThanOrEquals, .number(18)),
        ])
        #expect(matchesAudience(audience, attributes: ["plan": .string("premium"), "age": .number(25)]))
        #expect(!matchesAudience(audience, attributes: ["plan": .string("premium"), "age": .number(16)]))
        #expect(!matchesAudience(audience, attributes: ["plan": .string("free"), "age": .number(25)]))
    }

    // MARK: - matchesAudiences (any/all logic)

    @Test func noAudiencesMatchesAllUsers() {
        #expect(matchesAudiences(nil, matchType: nil, attributes: [:]))
        #expect(matchesAudiences([], matchType: .any, attributes: [:]))
    }

    @Test func anyLogicMatchesWhenOneAudienceMatches() {
        let audiences = [
            ConfigRuleAudience(conditions: [cond("plan", .equals, .string("premium"))]),
            ConfigRuleAudience(conditions: [cond("beta", .equals, .boolean(true))]),
        ]
        #expect(matchesAudiences(audiences, matchType: .any, attributes: ["plan": .string("premium")]))
        #expect(matchesAudiences(audiences, matchType: .any, attributes: ["beta": .boolean(true)]))
        #expect(!matchesAudiences(audiences, matchType: .any, attributes: ["plan": .string("free")]))
    }

    @Test func allLogicRequiresEveryAudienceToMatch() {
        let audiences = [
            ConfigRuleAudience(conditions: [cond("plan", .equals, .string("premium"))]),
            ConfigRuleAudience(conditions: [cond("beta", .equals, .boolean(true))]),
        ]
        #expect(matchesAudiences(audiences, matchType: .all, attributes: [
            "plan": .string("premium"), "beta": .boolean(true),
        ]))
        #expect(!matchesAudiences(audiences, matchType: .all, attributes: ["plan": .string("premium")]))
    }

    @Test func nilMatchTypeDefaultsToAll() {
        let audiences = [
            ConfigRuleAudience(conditions: [cond("plan", .equals, .string("premium"))]),
            ConfigRuleAudience(conditions: [cond("beta", .equals, .boolean(true))]),
        ]
        #expect(!matchesAudiences(audiences, matchType: nil, attributes: ["plan": .string("premium")]))
        #expect(matchesAudiences(audiences, matchType: nil, attributes: [
            "plan": .string("premium"), "beta": .boolean(true),
        ]))
    }
}

// MARK: - Helper

private func cond(_ attribute: String, _ op: ConditionOperator, _ value: ConditionValue) -> AudienceCondition {
    AudienceCondition(attribute: attribute, op: op, value: value)
}
