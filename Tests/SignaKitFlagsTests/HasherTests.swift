import Testing
@testable import SignaKitFlags

@Suite("Hasher")
struct HasherTests {

    // MARK: - Bucket range

    @Test func bucketIsInValidRange() {
        for i in 0..<100 {
            let bucket = hashToBucket(salt: "salt-\(i)", userId: "user-\(i)")
            #expect(bucket >= 0)
            #expect(bucket < Constants.bucketSpace)
        }
    }

    @Test func trafficHashIsInValidRange() {
        let bucket = hashForTraffic(salt: "my-flag-salt", userId: "user-abc")
        #expect(bucket >= 0)
        #expect(bucket < Constants.bucketSpace)
    }

    @Test func variationHashIsInValidRange() {
        let bucket = hashForVariation(salt: "my-flag-salt", userId: "user-abc")
        #expect(bucket >= 0)
        #expect(bucket < Constants.bucketSpace)
    }

    @Test func defaultHashIsInValidRange() {
        let bucket = hashForDefault(salt: "my-flag-salt", userId: "user-abc")
        #expect(bucket >= 0)
        #expect(bucket < Constants.bucketSpace)
    }

    // MARK: - Determinism

    @Test func sameInputProducesSameBucket() {
        let b1 = hashToBucket(salt: "flag-salt", userId: "user-123")
        let b2 = hashToBucket(salt: "flag-salt", userId: "user-123")
        #expect(b1 == b2)
    }

    @Test func trafficHashIsDeterministic() {
        let b1 = hashForTraffic(salt: "flag-salt", userId: "user-abc")
        let b2 = hashForTraffic(salt: "flag-salt", userId: "user-abc")
        #expect(b1 == b2)
    }

    // MARK: - Different inputs produce different buckets

    @Test func differentUserIDsProduceDifferentBuckets() {
        let b1 = hashToBucket(salt: "salt", userId: "user-1")
        let b2 = hashToBucket(salt: "salt", userId: "user-2")
        #expect(b1 != b2)
    }

    @Test func differentSaltsProduceDifferentBuckets() {
        let b1 = hashToBucket(salt: "salt-a", userId: "user-1")
        let b2 = hashToBucket(salt: "salt-b", userId: "user-1")
        #expect(b1 != b2)
    }

    // MARK: - Independent namespaces

    @Test func trafficAndVariationNamespacesAreIndependent() {
        let traffic = hashForTraffic(salt: "flag-salt", userId: "user-xyz")
        let variation = hashForVariation(salt: "flag-salt", userId: "user-xyz")
        #expect(traffic != variation)
    }

    @Test func variationAndDefaultNamespacesAreIndependent() {
        let variation = hashForVariation(salt: "flag-salt", userId: "user-xyz")
        let `default` = hashForDefault(salt: "flag-salt", userId: "user-xyz")
        #expect(variation != `default`)
    }

    @Test func trafficAndDefaultNamespacesAreIndependent() {
        let traffic = hashForTraffic(salt: "flag-salt", userId: "user-xyz")
        let `default` = hashForDefault(salt: "flag-salt", userId: "user-xyz")
        #expect(traffic != `default`)
    }

    // MARK: - Edge cases

    @Test func emptyStringsProduceValidBucket() {
        let bucket = hashToBucket(salt: "", userId: "")
        #expect(bucket >= 0)
        #expect(bucket < Constants.bucketSpace)
    }

    @Test func longStringsProduceValidBucket() {
        let bucket = hashToBucket(
            salt: String(repeating: "a", count: 1000),
            userId: String(repeating: "u", count: 1000)
        )
        #expect(bucket >= 0)
        #expect(bucket < Constants.bucketSpace)
    }

    // MARK: - Distribution sanity check

    @Test func bucketsAreDistributedAcrossFullRange() {
        var buckets = Set<Int>()
        for i in 0..<200 {
            buckets.insert(hashToBucket(salt: "test-salt", userId: "user-\(i)"))
        }
        #expect(buckets.count > 150, "200 users should yield 150+ unique buckets")
    }
}
