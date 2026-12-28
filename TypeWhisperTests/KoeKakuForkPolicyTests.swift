import XCTest
@testable import TypeWhisper

final class KoeKakuForkPolicyTests: XCTestCase {
    func testSparkleDisabledWhenUnconfiguredOrPointingUpstream() {
        XCTAssertFalse(KoeKakuForkPolicy.isSparkleUpdaterEnabled(infoDictionary: [:]))
        XCTAssertFalse(KoeKakuForkPolicy.isSparkleUpdaterEnabled(infoDictionary: [
            "SUFeedURL": "",
            "SUPublicEDKey": "",
        ]))
        XCTAssertFalse(KoeKakuForkPolicy.isSparkleUpdaterEnabled(infoDictionary: [
            "SUFeedURL": "https://typewhisper.github.io/typewhisper-mac/appcast.xml",
            "SUPublicEDKey": "ForkOwnedPublicKeyBase64==",
        ]))
        XCTAssertFalse(KoeKakuForkPolicy.isSparkleUpdaterEnabled(infoDictionary: [
            "SUFeedURL": "https://miyake-san.github.io/Koe-Kaku/appcast.xml",
            "SUPublicEDKey": KoeKakuForkPolicy.upstreamSparklePublicEDKey,
        ]))
        XCTAssertFalse(KoeKakuForkPolicy.isSparkleUpdaterEnabled(infoDictionary: [
            "SUFeedURL": "http://miyake-san.github.io/Koe-Kaku/appcast.xml",
            "SUPublicEDKey": "ForkOwnedPublicKeyBase64==",
        ]))
    }

    func testSparkleEnabledOnlyWithForkOwnedHTTPSFeedAndKey() {
        let info: [String: Any] = [
            "SUFeedURL": "https://miyake-san.github.io/Koe-Kaku/appcast.xml",
            "SUPublicEDKey": "ForkOwnedPublicKeyBase64==",
        ]

        XCTAssertEqual(
            KoeKakuForkPolicy.configuredSparkleFeedURL(infoDictionary: info)?.absoluteString,
            "https://miyake-san.github.io/Koe-Kaku/appcast.xml"
        )
        XCTAssertEqual(
            KoeKakuForkPolicy.configuredSparklePublicEDKey(infoDictionary: info),
            "ForkOwnedPublicKeyBase64=="
        )
        XCTAssertTrue(KoeKakuForkPolicy.isSparkleUpdaterEnabled(infoDictionary: info))
    }

    func testUpstreamServicesDisabledByDefault() {
        XCTAssertFalse(KoeKakuForkPolicy.isUpstreamServicesEnabled(infoDictionary: [:]))
        XCTAssertFalse(KoeKakuForkPolicy.isUpstreamServicesEnabled(infoDictionary: [
            "KoeKakuEnableUpstreamServices": "NO",
        ]))
        XCTAssertTrue(KoeKakuForkPolicy.isUpstreamServicesEnabled(infoDictionary: [
            "KoeKakuEnableUpstreamServices": "YES",
        ]))
    }

    func testBlockedUpstreamHostsPreservePluginCatalogHost() {
        XCTAssertTrue(KoeKakuForkPolicy.isBlockedUpstreamServiceHost("typewhisper.com"))
        XCTAssertTrue(KoeKakuForkPolicy.isBlockedUpstreamServiceHost("www.typewhisper.com"))
        XCTAssertTrue(KoeKakuForkPolicy.isBlockedUpstreamServiceHost("app.typewhisper.com"))
        XCTAssertTrue(KoeKakuForkPolicy.isBlockedUpstreamServiceHost("community.typewhisper.com"))
        XCTAssertTrue(KoeKakuForkPolicy.isBlockedUpstreamServiceHost("api.polar.sh"))
        XCTAssertTrue(KoeKakuForkPolicy.isBlockedUpstreamServiceHost("buy.polar.sh"))

        // Plugin and term-pack catalogs live on typewhisper.github.io and remain allowed.
        XCTAssertFalse(KoeKakuForkPolicy.isBlockedUpstreamServiceHost("typewhisper.github.io"))
        XCTAssertFalse(KoeKakuForkPolicy.isBlockedUpstreamServiceHost("github.com"))
    }

    func testSanitizeExternalURLStripsUTMsAndRedirectsUpstreamLinks() throws {
        let tracked = try XCTUnwrap(URL(string: "https://example.com/docs?ref=1&utm_source=typewhisper_mac&utm_medium=app&utm_content=x"))
        XCTAssertEqual(
            KoeKakuForkPolicy.sanitizeExternalURL(tracked, allowUpstreamServices: false).absoluteString,
            "https://example.com/docs?ref=1"
        )

        let upstream = try XCTUnwrap(URL(string: "https://www.typewhisper.com/en/pricing/?utm_source=typewhisper_mac"))
        XCTAssertEqual(
            KoeKakuForkPolicy.sanitizeExternalURL(upstream, allowUpstreamServices: false),
            KoeKakuForkPolicy.repositoryURL
        )
    }

    func testBundledAppInfoDisablesSparkleAndUpstreamServices() {
        XCTAssertFalse(KoeKakuForkPolicy.isSparkleUpdaterEnabled())
        XCTAssertFalse(KoeKakuForkPolicy.isUpstreamServicesEnabled())
    }
}
