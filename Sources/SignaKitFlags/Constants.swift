import Foundation

enum Constants {
    static let cdnURL = "https://d30l2rkped5b4m.cloudfront.net"
    static let eventsURL = "https://60amq9ozsf.execute-api.us-east-2.amazonaws.com/v1/flag-events"
    static let defaultPollingInterval: TimeInterval = 30
    static let bucketSpace = 10_000
    static let maxEventKeyLength = 100
    static let maxUserIDLength = 256
    static let maxMetadataSizeBytes = 5_000
    static let maxAttributesCount = 50
    static let maxAttributeKeyLength = 100
    static let maxAttributeValueLength = 1_000
}
