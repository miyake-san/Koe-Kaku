import Foundation

/// Central fork policy for Koe-Kaku.
///
/// Keeps upstream TypeWhisper update checks, telemetry/tracking, and commercial
/// licensing/account endpoints isolated from the fork so merges from `main`
/// into `custom` remain small and verifiable.
enum KoeKakuForkPolicy {
    static let repositoryURL = URL(string: "https://github.com/miyake-san/Koe-Kaku")!
    static let githubReleaseTagsURL = URL(string: "https://github.com/miyake-san/Koe-Kaku/releases/tag")!

    /// Upstream TypeWhisper Sparkle signing key that must never be trusted by Koe-Kaku builds.
    static let upstreamSparklePublicEDKey = "OdAMiN136Ckglxnq4FeLagPjcrZiASYGaeUWBkK6tuc="

    private static let trackingQueryItemNames: Set<String> = [
        "utm_source",
        "utm_medium",
        "utm_content",
        "utm_campaign",
        "utm_term",
    ]

    /// Upstream licensing, account, and website services are disabled by default in Koe-Kaku.
    /// Set `KOE_KAKU_ENABLE_UPSTREAM_SERVICES = YES` in `CodeSigning.local.xcconfig` only if
    /// you explicitly want to re-enable them locally.
    static func isUpstreamServicesEnabled(
        infoDictionary: [String: Any]? = Bundle.main.infoDictionary
    ) -> Bool {
        if let boolValue = infoDictionary?["KoeKakuEnableUpstreamServices"] as? Bool {
            return boolValue
        }
        guard let rawValue = infoDictionary?["KoeKakuEnableUpstreamServices"] as? String else {
            return false
        }
        switch rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes":
            return true
        default:
            return false
        }
    }

    /// Returns `true` for upstream TypeWhisper/Polar service hosts that Koe-Kaku blocks
    /// when `KoeKakuEnableUpstreamServices` is disabled. Plugin and term-pack catalogs on
    /// `typewhisper.github.io` are intentionally not included here.
    static func isBlockedUpstreamServiceHost(_ host: String?) -> Bool {
        guard let normalized = host?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !normalized.isEmpty else {
            return false
        }
        return normalized == "typewhisper.com"
            || normalized.hasSuffix(".typewhisper.com")
            || normalized == "polar.sh"
            || normalized.hasSuffix(".polar.sh")
    }

    /// Returns `true` if a Sparkle feed URL points at upstream TypeWhisper infrastructure.
    static func isUpstreamSparkleFeedURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return true }
        if host == "typewhisper.github.io" {
            return true
        }
        return host == "typewhisper.com" || host.hasSuffix(".typewhisper.com")
    }

    /// Returns a validated fork-owned Sparkle feed URL, or `nil` if unconfigured or pointing upstream.
    static func configuredSparkleFeedURL(
        infoDictionary: [String: Any]? = Bundle.main.infoDictionary
    ) -> URL? {
        guard let rawValue = infoDictionary?["SUFeedURL"] as? String else {
            return nil
        }
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("$("),
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https",
              !isUpstreamSparkleFeedURL(url) else {
            return nil
        }
        return url
    }

    /// Returns a validated fork-owned Sparkle EdDSA public key, or `nil` if unconfigured or upstream.
    static func configuredSparklePublicEDKey(
        infoDictionary: [String: Any]? = Bundle.main.infoDictionary
    ) -> String? {
        guard let rawValue = infoDictionary?["SUPublicEDKey"] as? String else {
            return nil
        }
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("$("),
              trimmed != upstreamSparklePublicEDKey else {
            return nil
        }
        return trimmed
    }

    /// Sparkle is only started when a fork-owned HTTPS feed URL and fork-owned EdDSA key
    /// are both explicitly configured via `KOE_KAKU_SPARKLE_FEED_URL` and
    /// `KOE_KAKU_SPARKLE_PUBLIC_ED_KEY`.
    static func isSparkleUpdaterEnabled(
        infoDictionary: [String: Any]? = Bundle.main.infoDictionary
    ) -> Bool {
        configuredSparkleFeedURL(infoDictionary: infoDictionary) != nil
            && configuredSparklePublicEDKey(infoDictionary: infoDictionary) != nil
    }

    static func stripTrackingQueryItems(from url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let queryItems = components.queryItems,
              !queryItems.isEmpty else {
            return url
        }
        let filtered = queryItems.filter { !trackingQueryItemNames.contains($0.name.lowercased()) }
        components.queryItems = filtered.isEmpty ? nil : filtered
        return components.url ?? url
    }

    static func sanitizeExternalURL(
        _ url: URL,
        allowUpstreamServices: Bool = isUpstreamServicesEnabled()
    ) -> URL {
        let cleaned = stripTrackingQueryItems(from: url)
        if !allowUpstreamServices, isBlockedUpstreamServiceHost(cleaned.host) {
            return repositoryURL
        }
        return cleaned
    }

    @MainActor
    static var disabledUpdateChecker: UpdateChecker {
        UpdateChecker(
            canCheckForUpdates: { false },
            checkForUpdates: {},
            resetUpdateCycleAfterSettingsChange: {}
        )
    }
}
