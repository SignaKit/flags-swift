/// Deterministic hashing for consistent user bucketing.
///
/// Uses MurmurHash3 (32-bit) for fast, uniform hash distribution.
/// Matches the JavaScript SDK implementation exactly — same salt + userId
/// always produces the same bucket across all SDK platforms.

/// MurmurHash3 32-bit implementation.
/// Based on the original algorithm by Austin Appleby.
/// Matches the Node SDK byte-processing behavior: each character is treated
/// as a single byte (the low byte of its Unicode scalar value), consistent
/// with JavaScript's charCodeAt() & 0xFF.
private func murmur3_32(key: String, seed: UInt32 = 0) -> UInt32 {
    let c1: UInt32 = 0xcc9e2d51
    let c2: UInt32 = 0x1b873593

    let bytes = key.unicodeScalars.map { UInt8($0.value & 0xFF) }
    let len = bytes.count
    let blocks = len / 4

    var hash = seed

    for i in 0..<blocks {
        var k: UInt32 = UInt32(bytes[i * 4])
            | (UInt32(bytes[i * 4 + 1]) << 8)
            | (UInt32(bytes[i * 4 + 2]) << 16)
            | (UInt32(bytes[i * 4 + 3]) << 24)

        k &*= c1
        k = (k << 15) | (k >> 17)
        k &*= c2

        hash ^= k
        hash = (hash << 13) | (hash >> 19)
        hash = hash &* 5 &+ 0xe6546b64
    }

    var k: UInt32 = 0
    let tail = len & 3
    let tailStart = blocks * 4

    if tail >= 3 { k ^= UInt32(bytes[tailStart + 2]) << 16 }
    if tail >= 2 { k ^= UInt32(bytes[tailStart + 1]) << 8 }
    if tail >= 1 {
        k ^= UInt32(bytes[tailStart])
        k &*= c1
        k = (k << 15) | (k >> 17)
        k &*= c2
        hash ^= k
    }

    hash ^= UInt32(len)
    hash ^= hash >> 16
    hash &*= 0x85ebca6b
    hash ^= hash >> 13
    hash &*= 0xc2b2ae35
    hash ^= hash >> 16

    return hash
}

/// Hash a salt + userId combination to a bucket in [0, BUCKET_SPACE).
func hashToBucket(salt: String, userId: String) -> Int {
    let key = "\(salt):\(userId)"
    let hash = murmur3_32(key: key)
    return Int(hash) % Constants.bucketSpace
}

/// Hash for traffic allocation — determines if the user is in traffic for a rule.
/// Uses a `:traffic` namespace so it's independent from variation bucketing.
func hashForTraffic(salt: String, userId: String) -> Int {
    hashToBucket(salt: "\(salt):traffic", userId: userId)
}

/// Hash for variation allocation — determines which variation the user sees within a rule.
/// Uses a `:variation` namespace so it's independent from traffic bucketing.
func hashForVariation(salt: String, userId: String) -> Int {
    hashToBucket(salt: "\(salt):variation", userId: userId)
}

/// Hash for default allocation — used when no rules match.
/// Uses a `:default` namespace so it's independent from rule bucketing.
func hashForDefault(salt: String, userId: String) -> Int {
    hashToBucket(salt: "\(salt):default", userId: userId)
}
