import Foundation
import Testing
@testable import SignaKitFlags

@Suite("ConfigManager")
struct ConfigManagerTests {

    // MARK: - parseSdkKey

    @Test func parseDevelopmentKey() throws {
        let parsed = try parseSdkKey("sk_dev_myorg_myproject_abc123")
        #expect(parsed.orgId == "myorg")
        #expect(parsed.projectId == "myproject")
        #expect(parsed.environment == .development)
    }

    @Test func parseProductionKey() throws {
        let parsed = try parseSdkKey("sk_prod_myorg_myproject_xyz789")
        #expect(parsed.orgId == "myorg")
        #expect(parsed.projectId == "myproject")
        #expect(parsed.environment == .production)
    }

    @Test func invalidPrefixThrows() {
        #expect(throws: SignaKitError.self) { try parseSdkKey("bad_dev_org_proj_abc") }
    }

    @Test func invalidEnvironmentThrows() {
        #expect(throws: SignaKitError.self) { try parseSdkKey("sk_staging_org_proj_abc") }
    }

    @Test func tooFewPartsThrows() {
        #expect(throws: (any Error).self) { try parseSdkKey("sk_dev_org") }
        #expect(throws: (any Error).self) { try parseSdkKey("") }
        #expect(throws: (any Error).self) { try parseSdkKey("notakey") }
    }

    // MARK: - fetchConfig (200)

    @Test func fetchConfigReturns200AndParsesJSON() async throws {
        let configData = try encodedTestConfig()
        let manager = ConfigManager(
            orgId: "testorg",
            projectId: "testproj",
            environment: .development,
            httpClient: MockHTTPClient { request in
                mockResponse(url: request.url!, data: configData)
            }
        )
        let config = try await manager.fetchConfig()
        #expect(config.projectId == "testproj")
        #expect(config.flags.count == testConfig.flags.count)
    }

    // MARK: - ETag caching (304)

    @Test func fetchConfigStoresETagAndSends304OnNextPoll() async throws {
        let configData = try encodedTestConfig()
        nonisolated(unsafe) var requestCount = 0
        nonisolated(unsafe) var receivedEtag: String?

        let mock = MockHTTPClient { request in
            requestCount += 1
            receivedEtag = request.value(forHTTPHeaderField: "If-None-Match")
            if requestCount == 1 {
                return mockResponse(url: request.url!, data: configData, etag: "\"etag-v1\"")
            } else {
                return mockResponse(url: request.url!, data: Data(), statusCode: 304)
            }
        }

        let manager = ConfigManager(
            orgId: "testorg", projectId: "testproj", environment: .development, httpClient: mock
        )

        let config1 = try await manager.fetchConfig()
        #expect(receivedEtag == nil, "First request should have no If-None-Match")

        let config2 = try await manager.fetchConfig()
        #expect(receivedEtag == "\"etag-v1\"", "Second request should send stored ETag")
        #expect(config2.projectId == config1.projectId, "304 should return cached config")
        #expect(requestCount == 2)
    }

    // MARK: - HTTP errors

    @Test func fetchConfigThrowsOn403() async throws {
        let manager = ConfigManager(
            orgId: "testorg", projectId: "testproj", environment: .development,
            httpClient: MockHTTPClient { request in mockResponse(url: request.url!, data: Data(), statusCode: 403) }
        )
        await #expect(throws: SignaKitError.self) {
            _ = try await manager.fetchConfig()
        }
    }

    @Test func fetchConfigThrowsOnNetworkError() async {
        let manager = ConfigManager(
            orgId: "testorg", projectId: "testproj", environment: .development,
            httpClient: MockHTTPClient { _ in throw URLError(.notConnectedToInternet) }
        )
        await #expect(throws: (any Error).self) {
            _ = try await manager.fetchConfig()
        }
    }

    // MARK: - CDN URL construction

    @Test func configURLContainsCorrectPath() async throws {
        nonisolated(unsafe) var capturedURL: URL?
        let configData = try encodedTestConfig()

        let manager = ConfigManager(
            orgId: "myorg", projectId: "myproj", environment: .production,
            httpClient: MockHTTPClient { request in
                capturedURL = request.url
                return mockResponse(url: request.url!, data: configData)
            }
        )

        _ = try await manager.fetchConfig()
        let path = capturedURL?.absoluteString ?? ""
        #expect(path.contains("/configs/myorg/myproj/production/latest.json"))
        #expect(path.hasPrefix(Constants.cdnURL))
    }

    // MARK: - getConfig

    @Test func getConfigReturnsNilBeforeFetch() async {
        let manager = ConfigManager(
            orgId: "o", projectId: "p", environment: .development,
            httpClient: MockHTTPClient { _ in throw URLError(.timedOut) }
        )
        let config = await manager.getConfig()
        #expect(config == nil)
    }

    @Test func getConfigReturnsCachedConfigAfterFetch() async throws {
        let configData = try encodedTestConfig()
        let manager = ConfigManager(
            orgId: "testorg", projectId: "testproj", environment: .development,
            httpClient: MockHTTPClient { request in mockResponse(url: request.url!, data: configData) }
        )
        _ = try await manager.fetchConfig()
        let config = await manager.getConfig()
        #expect(config != nil)
        #expect(config?.projectId == "testproj")
    }

    // MARK: - Polling

    @Test func stopPollingCancelsBackgroundTask() async throws {
        nonisolated(unsafe) var fetchCount = 0
        let configData = try encodedTestConfig()

        let manager = ConfigManager(
            orgId: "testorg", projectId: "testproj", environment: .development,
            httpClient: MockHTTPClient { request in
                fetchCount += 1
                return mockResponse(url: request.url!, data: configData)
            }
        )

        _ = try await manager.fetchConfig()
        await manager.startPolling(interval: 0.05)
        await manager.stopPolling()

        let countAfterStop = fetchCount
        try await Task.sleep(nanoseconds: 200_000_000) // 200ms
        #expect(fetchCount - countAfterStop <= 1, "Polling should stop after cancel")
    }
}
