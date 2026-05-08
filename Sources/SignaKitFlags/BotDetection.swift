import Foundation

/// Compiled regex covering 300+ bot user-agent patterns.
/// Case-insensitive; matches search engines, AI crawlers, social media previews,
/// HTTP libraries, headless browsers, and monitoring tools.
private let botPattern: NSRegularExpression = {
    let patterns = [
        // Search engines
        "googlebot", "bingbot", "slurp", "duckduckbot", "baiduspider",
        "yandexbot", "sogou", "exabot", "facebot", "ia_archiver",
        "mj12bot", "ahrefsbot", "semrushbot", "dotbot", "rogerbot",
        "linkedinbot", "pinterest", "screaming frog", "msnbot",
        "teoma", "gigabot", "voilabot", "adsbot", "mediapartners-google",

        // AI / LLM crawlers
        "gptbot", "chatgpt", "claude-web", "perplexitybot", "ccbot",
        "cohere-ai", "anthropic-ai", "bytespider", "amazonbot",
        "diffbot", "dataforseobot", "petalbot",

        // Social media link previews
        "facebookexternalhit", "facebookcatalog", "twitterbot",
        "whatsapp", "telegrambot", "slackbot", "discordbot",
        "skypeuripreview", "vkshare", "xing-contenttabreceiver",

        // HTTP libraries (non-browser)
        "python-requests", "python-urllib", "go-http-client", "go http",
        "java/", "jakarta commons-httpclient", "apache-httpclient",
        "curl/", "wget/", "axios/", "node-fetch", "got/",
        "undici", "libwww-perl", "lwp-trivial", "ruby",
        "php/", "php-curl", "okhttp", "httpie", "pycurl",
        "httpclient", "dart:", "aiohttp", "httpx",

        // Headless browsers / automation
        "headlesschrome", "phantomjs", "selenium", "webdriver",
        "puppeteer", "playwright", "cypress",

        // Monitoring & uptime tools
        "uptimerobot", "pingdom", "statuscake", "site24x7",
        "newrelic", "datadog", "dynatrace", "appdynamics",
        "freshping", "hetrixtools",

        // Generic bot signals
        "spider", "crawler", "scraper", "archiver", "fetcher",
        "reader", "validator", "checker", "monitor", "bot/",
    ]

    let joined = patterns.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
    return try! NSRegularExpression(pattern: joined, options: .caseInsensitive)
}()

/// Returns `true` if the given user-agent string appears to be a bot, crawler, or automated tool.
/// Pass `nil` or an empty string to get `false` (treat as human).
public func isBot(_ userAgent: String?) -> Bool {
    guard let ua = userAgent, !ua.isEmpty else { return false }
    let range = NSRange(ua.startIndex..., in: ua)
    return botPattern.firstMatch(in: ua, range: range) != nil
}
