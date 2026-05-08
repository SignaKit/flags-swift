import Foundation

/// Injectable HTTP client — enables mocking in tests.
protocol HTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPClient {}

/// Parsed fields extracted from a SignaKit SDK key.
struct ParsedSdkKey: Sendable {
    let orgId: String
    let projectId: String
    let environment: Environment
}

/// Parse an SDK key to extract org ID, project ID, and environment.
///
/// SDK key format: `sk_{env}_{orgId}_{projectId}_{random}`
/// - env: `dev` or `prod`
/// - orgId: organization ID
/// - projectId: project ID
/// - random: random suffix
func parseSdkKey(_ sdkKey: String) throws -> ParsedSdkKey {
    let parts = sdkKey.split(separator: "_", omittingEmptySubsequences: false).map(String.init)

    guard parts.count >= 5, parts[0] == "sk" else {
        throw SignaKitError.invalidSdkKey(
            "Invalid SDK key format. Expected: sk_{env}_{orgId}_{projectId}_{random}, got: \(sdkKey)"
        )
    }

    let envShort = parts[1]
    let orgId = parts[2]
    let projectId = parts[3]

    guard !envShort.isEmpty, !orgId.isEmpty, !projectId.isEmpty else {
        throw SignaKitError.invalidSdkKey("Could not extract environment, orgId, or projectId from SDK key.")
    }

    let environment: Environment
    switch envShort {
    case "dev": environment = .development
    case "prod": environment = .production
    default:
        throw SignaKitError.invalidSdkKey("Invalid SDK key environment. Expected 'dev' or 'prod', got: \(envShort)")
    }

    return ParsedSdkKey(orgId: orgId, projectId: projectId, environment: environment)
}

enum SignaKitError: Error, Sendable {
    case invalidSdkKey(String)
    case fetchFailed(String)
    case notReady
}

/// Handles fetching and caching the config JSON from CloudFront/S3.
/// ETag-based conditional requests avoid unnecessary data transfer on polls.
actor ConfigManager {
    private var config: ProjectConfig?
    private var etag: String?
    private var pollingTask: Task<Void, Never>?

    private let orgId: String
    private let projectId: String
    private let environment: Environment
    private let httpClient: HTTPClient

    init(orgId: String, projectId: String, environment: Environment, httpClient: HTTPClient = URLSession.shared) {
        self.orgId = orgId
        self.projectId = projectId
        self.environment = environment
        self.httpClient = httpClient
    }

    var hasConfig: Bool { config != nil }
    func getConfig() -> ProjectConfig? { config }

    private func configURL() -> URL {
        let base = Constants.cdnURL.hasSuffix("/")
            ? String(Constants.cdnURL.dropLast())
            : Constants.cdnURL
        return URL(string: "\(base)/configs/\(orgId)/\(projectId)/\(environment.rawValue)/latest.json")!
    }

    /// Fetch the config from CloudFront.
    /// Uses ETag for conditional requests — a 304 returns the cached config with no parsing.
    @discardableResult
    func fetchConfig() async throws -> ProjectConfig {
        var request = URLRequest(url: configURL())
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }

        let (data, response) = try await httpClient.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SignaKitError.fetchFailed("Invalid response type")
        }

        // 304 Not Modified — return cached config unchanged
        if http.statusCode == 304, let cached = config {
            return cached
        }

        guard (200..<300).contains(http.statusCode) else {
            throw SignaKitError.fetchFailed("HTTP \(http.statusCode)")
        }

        if let newEtag = http.value(forHTTPHeaderField: "ETag") {
            self.etag = newEtag
        }

        let decoder = JSONDecoder()
        let parsed = try decoder.decode(ProjectConfig.self, from: data)
        self.config = parsed
        return parsed
    }

    /// Start polling for config updates on a fixed interval.
    /// Polling errors are silent — stale config is better than a crash.
    func startPolling(interval: TimeInterval) {
        guard pollingTask == nil else { return }
        let intervalNs = UInt64(interval * 1_000_000_000)
        pollingTask = Task.detached(priority: .background) { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: intervalNs)
                guard !Task.isCancelled, let self else { break }
                _ = try? await self.fetchConfig()
            }
        }
    }

    /// Cancel the polling task and release resources.
    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }
}
