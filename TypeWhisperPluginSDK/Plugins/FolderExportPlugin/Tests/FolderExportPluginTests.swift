import Foundation
import TypeWhisperPluginSDK
import TypeWhisperPluginSDKTesting
import XCTest
@testable import FolderExportPlugin

final class FolderExportPluginTests: XCTestCase {
    /// 2026-12-19T13:20:00Z, for the OKF `generated.at` value, which is always UTC.
    private static let fixedNow = Date(timeIntervalSince1970: 1_797_686_400)

    /// File names use the user's local date, so tests build dates in local time: at noon the
    /// calendar day is the same in every time zone.
    private static func localNoon(year: Int, month: Int, day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func context(
        app: String? = "Notes",
        bundle: String? = "com.apple.Notes",
        language: String? = "en",
        timestamp: Date = FolderExportPluginTests.localNoon(year: 2026, month: 12, day: 19)
    ) -> FolderExportNoteContext {
        FolderExportNoteContext(appName: app, bundleIdentifier: bundle, language: language, timestamp: timestamp)
    }

    // MARK: - Title

    func testTitleIsFirstLevelOneHeading() {
        XCTAssertEqual(FolderExportTitle.extract(from: "# Weekly sync\n\nBody"), "Weekly sync")
        XCTAssertEqual(FolderExportTitle.extract(from: "Intro line\n\n# Later title\nBody"), "Later title")
        XCTAssertEqual(FolderExportTitle.extract(from: "   # Indented up to three spaces"), "Indented up to three spaces")
        XCTAssertEqual(FolderExportTitle.extract(from: "# Closed heading ##"), "Closed heading")
    }

    func testTitleIgnoresOtherHeadingsAndCodeFences() {
        XCTAssertNil(FolderExportTitle.extract(from: "No heading at all"))
        XCTAssertNil(FolderExportTitle.extract(from: "## Level two\nBody"))
        XCTAssertNil(FolderExportTitle.extract(from: "#NoSpace\nBody"))
        XCTAssertNil(FolderExportTitle.extract(from: "Title\n=====\nSetext is ignored"))
        XCTAssertNil(FolderExportTitle.extract(from: "    # four spaces is code"))
        XCTAssertNil(FolderExportTitle.extract(from: "#\nBody"))
        XCTAssertNil(FolderExportTitle.extract(from: "```sh\n# comment, not a title\n```\nBody"))
        XCTAssertNil(FolderExportTitle.extract(from: "~~~\n# also code\n~~~"))
        XCTAssertEqual(FolderExportTitle.extract(from: "```\n# code\n```\n# Real title"), "Real title")
    }

    // MARK: - Slug

    func testSlugRules() {
        XCTAssertEqual(FolderExportSlug.make("Weekly Sync: Q4 Plan!"), "weekly-sync-q4-plan")
        XCTAssertEqual(FolderExportSlug.make("Café Crème à la Zoë"), "cafe-creme-a-la-zoe")
        XCTAssertEqual(FolderExportSlug.make("  --Hello---World--  "), "hello-world")
        XCTAssertEqual(FolderExportSlug.make("日本語のメモ 2026"), "日本語のメモ-2026")
        XCTAssertEqual(FolderExportSlug.make("Привет, мир"), "привет-мир")
        XCTAssertEqual(FolderExportSlug.make("🎉🎉"), "")
        XCTAssertEqual(FolderExportSlug.make(""), "")
        XCTAssertEqual(FolderExportSlug.make("../../etc/passwd"), "etc-passwd")
    }

    func testSlugKeepsKanaAndCyrillicMarks() {
        // A blanket diacritic fold would turn が into か and й into и.
        XCTAssertEqual(FolderExportSlug.make("がぎぐ"), "がぎぐ")
        XCTAssertEqual(FolderExportSlug.make("Йод"), "йод")
        XCTAssertEqual(FolderExportSlug.make("e\u{0301}cole"), "ecole") // decomposed input
    }

    func testSlugIsCappedInDecomposedBytes() {
        let long = String(repeating: "a", count: 500)
        XCTAssertEqual(FolderExportSlug.make(long).utf8.count, FolderExportSlug.maxBytes)

        let cjk = String(repeating: "語", count: 200)
        let slug = FolderExportSlug.make(cjk)
        XCTAssertLessThanOrEqual(slug.decomposedStringWithCanonicalMapping.utf8.count, FolderExportSlug.maxBytes)
        XCTAssertFalse(slug.isEmpty)

        // A cap that lands right after a separator leaves no trailing dash.
        let words = Array(repeating: "abcdefghi", count: 20).joined(separator: " ")
        XCTAssertFalse(FolderExportSlug.make(words).hasSuffix("-"))
    }

    // MARK: - Template

    func testTemplateResolvesTokensCaseInsensitivelyInOnePass() {
        let context = context()
        let resolved = FolderExportTemplate.resolve(
            "{{DATE}}_{{time}}_{{App}}_{{LANG}}_{{BUNDLE_ID}}_{{unknown}}_{{TITLE}}",
            context: context,
            title: "Fix {{DATE}}"
        )
        // `{{App}}` has mixed case and stays; `{{TITLE}}` keeps the placeholder inside its value.
        XCTAssertTrue(resolved.hasPrefix("2026-12-19_"))
        XCTAssertTrue(resolved.contains("_{{App}}_"))
        XCTAssertTrue(resolved.contains("_en_com.apple.Notes_{{unknown}}_Fix {{DATE}}"))
    }

    func testTemplateDatesUseCalendarYearNotWeekYear() {
        // 2026-12-31 belongs to ISO week-year 2027; `YYYY` would print 2027.
        let date = Self.localNoon(year: 2026, month: 12, day: 31)
        let resolved = FolderExportTemplate.resolve("{{DATE}}", context: context(timestamp: date))
        XCTAssertEqual(resolved, "2026-12-31")
    }

    func testNamingUsesH1ThenFallbackTitle() {
        let withH1 = FolderExportTemplate.naming(
            text: "# Café plan\n\nText",
            context: context(),
            filenameTemplate: "{{DATE}}-{{SLUG}}",
            fallbackTitleTemplate: "{{APP}} {{TIME}}"
        )
        XCTAssertEqual(withH1.title, "Café plan")
        XCTAssertEqual(withH1.fileBase, "2026-12-19-cafe-plan")

        let withoutH1 = FolderExportTemplate.naming(
            text: "Just words",
            context: context(timestamp: Self.localNoon(year: 1970, month: 1, day: 1)),
            filenameTemplate: "{{DATE}}-{{SLUG}}",
            fallbackTitleTemplate: "{{APP}} {{TIME}}"
        )
        XCTAssertTrue(withoutH1.title.hasPrefix("Notes "))
        XCTAssertTrue(withoutH1.fileBase.hasPrefix("1970-01-01-notes-"))
    }

    func testNamingFallsBackWhenTitleHasNoLettersOrTemplatesAreEmpty() {
        let emojiTitle = FolderExportTemplate.naming(
            text: "# 🎉🎉",
            context: context(),
            filenameTemplate: "{{SLUG}}",
            fallbackTitleTemplate: "Dictation {{DATE}}"
        )
        XCTAssertEqual(emojiTitle.fileBase, "dictation-2026-12-19")

        let emptyTemplates = FolderExportTemplate.naming(
            text: "# Hello",
            context: context(),
            filenameTemplate: "  ",
            fallbackTitleTemplate: ""
        )
        XCTAssertEqual(emptyTemplates.fileBase, "2026-12-19-hello")
    }

    // MARK: - Filename safety

    func testComponentIsASingleSafePathComponent() {
        XCTAssertEqual(FolderExportFilename.component("../x"), "x")
        XCTAssertEqual(FolderExportFilename.component("a/b\\c"), "abc")
        XCTAssertEqual(FolderExportFilename.component(".hidden"), "hidden")
        XCTAssertEqual(FolderExportFilename.component("..."), "note")
        XCTAssertEqual(FolderExportFilename.component("[a]: b?*\"<>|"), "a b")
        XCTAssertEqual(FolderExportFilename.component("report.MD"), "report")
        XCTAssertEqual(FolderExportFilename.component("trailing dots..."), "trailing dots")
        XCTAssertEqual(FolderExportFilename.component("line\nbreak\u{0007}"), "linebreak")
        XCTAssertEqual(FolderExportFilename.component(""), "note")
        XCTAssertEqual(FolderExportFilename.component("   "), "note")
    }

    func testComponentNeverProducesReservedOKFNames() {
        XCTAssertEqual(FolderExportFilename.component("index"), "index-note")
        XCTAssertEqual(FolderExportFilename.component("LOG"), "LOG-note")
        XCTAssertEqual(FolderExportFilename.component("Index.md"), "Index-note")
        XCTAssertEqual(FolderExportFilename.component("index page"), "index page")
    }

    func testComponentStaysWithinFileSystemByteLimit() {
        for sample in [String(repeating: "a", count: 600), String(repeating: "é", count: 600), String(repeating: "語", count: 600)] {
            let component = FolderExportFilename.component(sample)
            let bytes = component.decomposedStringWithCanonicalMapping.utf8.count
            XCTAssertLessThanOrEqual(bytes, FolderExportFilename.maxBytes)
            // `.md` plus a counter still fits in 255 bytes.
            XCTAssertLessThanOrEqual(bytes + " 1000.md".utf8.count, 255)
        }
    }

    // MARK: - Documents

    func testMarkdownKeepsTextWithOneTrailingNewline() {
        XCTAssertEqual(FolderExportDocument.markdown("Hello\n\n\n"), "Hello\n")
        XCTAssertEqual(FolderExportDocument.markdown("  # T\n\nBody  "), "# T\n\nBody\n")
    }

    func testOKFDocumentHasRequiredAndProvenanceKeys() throws {
        let note = FolderExportDocument.okf(
            body: "# Plan\n\nText",
            title: "Plan",
            type: "Note",
            language: "en",
            appName: "Notes",
            url: "https://example.com/a?b=1#c",
            producerVersion: "0.1.0",
            now: Self.fixedNow
        )
        let parsed = try Self.parseFrontmatter(note)
        XCTAssertEqual(parsed.scalars["type"], "Note")
        XCTAssertEqual(parsed.scalars["title"], "Plan")
        XCTAssertEqual(parsed.scalars["generated.by"], "koe-kaku-folder-export/0.1.0")
        XCTAssertEqual(parsed.scalars["generated.at"], "2026-12-19T13:20:00Z")
        XCTAssertEqual(parsed.scalars["sources[0].resource"], "https://example.com/a?b=1#c")
        XCTAssertEqual(parsed.scalars["x-koe-kaku-language"], "en")
        XCTAssertNil(parsed.scalars["verified"])
        XCTAssertEqual(parsed.body, "# Plan\n\nText\n")
    }

    func testOKFSourcesFallBackToAppAndAreOmittedWithoutEither() throws {
        let appOnly = try Self.parseFrontmatter(FolderExportDocument.okf(
            body: "x", title: "T", type: "Note", language: nil, appName: "Mail", url: nil,
            producerVersion: "0.1.0", now: Self.fixedNow
        ))
        XCTAssertEqual(appOnly.scalars["sources[0].resource"], "dictation in Mail")
        XCTAssertNil(appOnly.scalars["x-koe-kaku-language"])

        let neither = FolderExportDocument.okf(
            body: "x", title: "T", type: "Note", language: nil, appName: " ", url: "",
            producerVersion: "0.1.0", now: Self.fixedNow
        )
        XCTAssertFalse(neither.contains("sources:"))
    }

    func testOKFTypeDefaultsToNote() throws {
        let note = FolderExportDocument.okf(
            body: "x", title: "T", type: "  ", language: nil, appName: nil, url: nil,
            producerVersion: "0.1.0", now: Self.fixedNow
        )
        XCTAssertEqual(try Self.parseFrontmatter(note).scalars["type"], "Note")
    }

    func testOKFScalarsStayValidForAwkwardTitles() throws {
        let titles = [
            "Plan: Q4 \"final\" # not a comment",
            "line one\nline two",
            "tab\there",
            "ends with colon:",
            "- looks like a list",
            "{braces} [brackets] & *star",
            "null", "true", "123",
            "unicode \u{2028} separator \u{0085} and \u{007F}",
            "emoji 🎉 日本語 Ωmega",
        ]
        for title in titles {
            let note = FolderExportDocument.okf(
                body: "x", title: title, type: "Note", language: nil, appName: nil, url: nil,
                producerVersion: "0.1.0", now: Self.fixedNow
            )
            let parsed = try Self.parseFrontmatter(note)
            let expected = title
                .map { ["\u{2028}", "\u{0085}", "\u{007F}"].contains(String($0)) ? " " : String($0) }
                .joined()
            XCTAssertEqual(parsed.scalars["title"], expected, "title: \(title.debugDescription)")
            // Every frontmatter line is `key: "json"`, `key:`, or an indented `- resource:` / sub-key line.
            XCTAssertFalse(note.contains("\u{2028}"))
        }
    }

    // MARK: - Writer

    func testWriterCreatesFirstFileThenNumbersCollisions() throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }

        let first = try FolderExportWriter.createExclusively(base: "note", contents: Data("one".utf8), in: folder)
        let second = try FolderExportWriter.createExclusively(base: "note", contents: Data("two".utf8), in: folder)
        let third = try FolderExportWriter.createExclusively(base: "note", contents: Data("three".utf8), in: folder)

        XCTAssertEqual(first.lastPathComponent, "note.md")
        XCTAssertEqual(second.lastPathComponent, "note 2.md")
        XCTAssertEqual(third.lastPathComponent, "note 3.md")
        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "one")
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "two")
        XCTAssertEqual(try String(contentsOf: third, encoding: .utf8), "three")
    }

    func testWriterNeverModifiesAnExistingFile() throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }

        let existing = folder.appendingPathComponent("note.md")
        let original = Data("---\ntype: Concept\nx-custom: keep me\n---\n\nHand written\n".utf8)
        try original.write(to: existing)

        let created = try FolderExportWriter.createExclusively(base: "note", contents: Data("new".utf8), in: folder)

        XCTAssertEqual(created.lastPathComponent, "note 2.md")
        XCTAssertEqual(try Data(contentsOf: existing), original)
    }

    func testWriterSkipsAFileThatAppearsBetweenChoosingTheNameAndMovingIt() throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }

        // Another process creates `note.md` right before our move; the real exclusive rename
        // must see it and the writer must retry with the next suffix.
        let racer = folder.appendingPathComponent("note.md")
        let raced = OSAtomicFlag()
        let racing: FolderExportWriter.Strategy = { temp, final, data in
            if raced.setOnce() { try? Data("other process".utf8).write(to: racer) }
            return FolderExportWriter.renameExclusive(temp, final, data)
        }

        let created = try FolderExportWriter.createExclusively(
            base: "note", contents: Data("mine".utf8), in: folder, strategies: [racing]
        )

        XCTAssertEqual(created.lastPathComponent, "note 2.md")
        XCTAssertEqual(try String(contentsOf: racer, encoding: .utf8), "other process")
        XCTAssertEqual(try String(contentsOf: created, encoding: .utf8), "mine")
    }

    func testWriterLeavesNoTemporaryFileBehind() throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }

        _ = try FolderExportWriter.createExclusively(base: "a", contents: Data("x".utf8), in: folder)
        _ = try FolderExportWriter.createExclusively(base: "a", contents: Data("y".utf8), in: folder)
        XCTAssertEqual(try Self.visibleAndHiddenNames(in: folder), ["a 2.md", "a.md"])

        let failing: FolderExportWriter.Strategy = { _, _, _ in EACCES }
        XCTAssertThrowsError(try FolderExportWriter.createExclusively(
            base: "b", contents: Data("z".utf8), in: folder, strategies: [failing]
        )) { error in
            XCTAssertEqual(error as? FolderExportError, .writeFailed(code: EACCES))
        }
        XCTAssertEqual(try Self.visibleAndHiddenNames(in: folder), ["a 2.md", "a.md"])
    }

    func testWriterFallsBackWhenTheFileSystemLacksAPrimitive() throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }

        let unsupportedRename: FolderExportWriter.Strategy = { _, _, _ in ENOTSUP }
        let viaLink = try FolderExportWriter.createExclusively(
            base: "link", contents: Data("l".utf8), in: folder,
            strategies: [unsupportedRename, FolderExportWriter.hardLink]
        )
        XCTAssertEqual(try String(contentsOf: viaLink, encoding: .utf8), "l")

        let unsupportedLink: FolderExportWriter.Strategy = { _, _, _ in EPERM }
        let direct = try FolderExportWriter.createExclusively(
            base: "direct", contents: Data("d".utf8), in: folder,
            strategies: [unsupportedRename, unsupportedLink, FolderExportWriter.writeDirect]
        )
        XCTAssertEqual(try String(contentsOf: direct, encoding: .utf8), "d")

        // The last resort is exclusive too.
        let again = try FolderExportWriter.createExclusively(
            base: "direct", contents: Data("d2".utf8), in: folder,
            strategies: [unsupportedRename, unsupportedLink, FolderExportWriter.writeDirect]
        )
        XCTAssertEqual(again.lastPathComponent, "direct 2.md")
        XCTAssertEqual(try String(contentsOf: direct, encoding: .utf8), "d")
        XCTAssertEqual(try Self.visibleAndHiddenNames(in: folder), ["direct 2.md", "direct.md", "link.md"])
    }

    func testWriterRejectsMissingFolderFileAndUnsafeNames() throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }

        let missing = folder.appendingPathComponent("gone", isDirectory: true)
        XCTAssertThrowsError(try FolderExportWriter.createExclusively(base: "n", contents: Data(), in: missing)) {
            XCTAssertEqual($0 as? FolderExportError, .folderMissing)
        }

        let file = folder.appendingPathComponent("file.txt")
        try Data("x".utf8).write(to: file)
        XCTAssertThrowsError(try FolderExportWriter.createExclusively(base: "n", contents: Data(), in: file)) {
            XCTAssertEqual($0 as? FolderExportError, .notADirectory)
        }

        for unsafe in ["", "../escape", "a/b", ".hidden"] {
            XCTAssertThrowsError(try FolderExportWriter.createExclusively(base: unsafe, contents: Data(), in: folder)) {
                XCTAssertEqual($0 as? FolderExportError, .unsafeFilename, "base: \(unsafe)")
            }
        }
        XCTAssertEqual(try Self.visibleAndHiddenNames(in: folder), ["file.txt"])
    }

    func testWriterStopsAfterTooManyCollisions() throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }

        for name in ["n.md", "n 2.md", "n 3.md"] {
            try Data("x".utf8).write(to: folder.appendingPathComponent(name))
        }
        XCTAssertThrowsError(try FolderExportWriter.createExclusively(
            base: "n", contents: Data("y".utf8), in: folder, maxAttempts: 3
        )) {
            XCTAssertEqual($0 as? FolderExportError, .tooManyCollisions)
        }
        XCTAssertEqual(try Self.visibleAndHiddenNames(in: folder), ["n 2.md", "n 3.md", "n.md"])
    }

    func testWriterDoesNotFollowASymlinkedTargetName() throws {
        let folder = try Self.makeTemporaryDirectory()
        let outside = try Self.makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: outside)
        }

        // A dangling or real symlink named like our target must count as taken, not be written through.
        let victim = outside.appendingPathComponent("victim.md")
        try Data("precious".utf8).write(to: victim)
        try FileManager.default.createSymbolicLink(
            at: folder.appendingPathComponent("note.md"), withDestinationURL: victim
        )

        let created = try FolderExportWriter.createExclusively(base: "note", contents: Data("new".utf8), in: folder)

        XCTAssertEqual(created.lastPathComponent, "note 2.md")
        XCTAssertEqual(try String(contentsOf: victim, encoding: .utf8), "precious")
    }

    // MARK: - Manifest

    func testManifestDeclaresIdAndHostBoundary() throws {
        let manifest = try JSONDecoder().decode(
            PluginManifest.self,
            from: Data(contentsOf: Self.pluginRoot.appendingPathComponent("manifest.json"))
        )
        XCTAssertEqual(manifest.id, FolderExportPlugin.pluginId)
        XCTAssertEqual(manifest.name, FolderExportPlugin.pluginName)
        XCTAssertEqual(manifest.version, "0.1.0")
        // `AdditionalActionPluginsProviding` shipped with MCP Client, which declares 1.7.0.
        XCTAssertEqual(manifest.minHostVersion, "1.7.0")
        XCTAssertEqual(manifest.sdkCompatibilityVersion, "v1")
    }

    // MARK: - Plugin

    private func makePlugin(
        folder: URL?,
        defaults extra: [String: Any] = [:],
        timestamp: Date = FolderExportPluginTests.localNoon(year: 2026, month: 12, day: 19)
    ) throws -> FolderExportPlugin {
        var defaults = extra
        if let folder { defaults["folderPath"] = folder.path }
        let plugin = FolderExportPlugin()
        plugin.activate(host: try PluginTestHostServices(defaults: defaults))
        plugin.setClock { timestamp }
        return plugin
    }

    private func okfAction(of plugin: FolderExportPlugin) throws -> any ActionPlugin {
        try XCTUnwrap(plugin.additionalActionPlugins.first { $0.actionId == FolderExportPlugin.okfActionId })
    }

    func testBothActionsAreExposedWithStableDistinctIds() throws {
        let plugin = try makePlugin(folder: nil)

        XCTAssertEqual(plugin.actionId, "folder-export-save-markdown")
        XCTAssertEqual(plugin.additionalActionPlugins.map(\.actionId), ["folder-export-save-okf"])
        XCTAssertNotEqual(plugin.actionName, try okfAction(of: plugin).actionName)
        XCTAssertFalse(plugin.actionName.isEmpty)
    }

    func testMarkdownActionWritesTheRawText() async throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let plugin = try makePlugin(folder: folder)

        let result = try await plugin.execute(
            input: "# Weekly sync\n\nDecided to ship.\n\n",
            context: ActionContext(appName: "Notes", language: "en")
        )

        XCTAssertTrue(result.success)
        XCTAssertNil(result.url, "the host would copy a URL over the user's clipboard")
        XCTAssertEqual(result.message.contains("2026-12-19-weekly-sync.md"), true)
        let written = try String(contentsOf: folder.appendingPathComponent("2026-12-19-weekly-sync.md"), encoding: .utf8)
        XCTAssertEqual(written, "# Weekly sync\n\nDecided to ship.\n")
    }

    func testOKFActionWritesFrontmatterAndBody() async throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let plugin = try makePlugin(folder: folder, defaults: ["okfType": "Email"])

        let result = try await okfAction(of: plugin).execute(
            input: "# Reply to Ana\n\nThanks, see you Monday.",
            context: ActionContext(appName: "Mail", url: "https://example.com/thread/1", language: "en")
        )

        XCTAssertTrue(result.success)
        XCTAssertNil(result.url)
        let file = folder.appendingPathComponent("2026-12-19-reply-to-ana.md")
        let parsed = try Self.parseFrontmatter(String(contentsOf: file, encoding: .utf8))
        XCTAssertEqual(parsed.scalars["type"], "Email")
        XCTAssertEqual(parsed.scalars["title"], "Reply to Ana")
        XCTAssertEqual(parsed.scalars["generated.by"], "koe-kaku-folder-export/\(FolderExportPlugin.version)")
        XCTAssertEqual(parsed.scalars["sources[0].resource"], "https://example.com/thread/1")
        XCTAssertEqual(parsed.scalars["x-koe-kaku-language"], "en")
        XCTAssertEqual(parsed.body, "# Reply to Ana\n\nThanks, see you Monday.\n")
    }

    func testGeneratedByVersionMatchesTheManifest() throws {
        let manifest = try JSONDecoder().decode(
            PluginManifest.self,
            from: Data(contentsOf: Self.pluginRoot.appendingPathComponent("manifest.json"))
        )
        XCTAssertEqual(FolderExportPlugin.version, manifest.version)
    }

    func testFallbackTitleAndCustomTemplatesNameTheFile() async throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let plugin = try makePlugin(folder: folder, defaults: [
            "filenameTemplate": "{{DATE}} {{APP}} {{SLUG}}.md",
            "fallbackTitleTemplate": "Dictation from {{APP}}",
        ])

        let result = try await plugin.execute(
            input: "No heading here.",
            context: ActionContext(appName: "Slack")
        )

        XCTAssertTrue(result.success)
        XCTAssertEqual(try Self.visibleAndHiddenNames(in: folder), ["2026-12-19 Slack dictation-from-slack.md"])
    }

    func testTwoExecutionsNeverOverwriteEachOther() async throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let plugin = try makePlugin(folder: folder)

        let first = try await plugin.execute(input: "# Same\n\nfirst", context: ActionContext())
        let second = try await plugin.execute(input: "# Same\n\nsecond", context: ActionContext())

        XCTAssertTrue(first.success && second.success)
        XCTAssertEqual(try Self.visibleAndHiddenNames(in: folder), ["2026-12-19-same 2.md", "2026-12-19-same.md"])
        XCTAssertEqual(
            try String(contentsOf: folder.appendingPathComponent("2026-12-19-same.md"), encoding: .utf8),
            "# Same\n\nfirst\n"
        )
    }

    func testConcurrentExecutionsAllLand() async throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let plugin = try makePlugin(folder: folder)

        let results = await withTaskGroup(of: Bool.self) { group in
            for index in 0..<12 {
                group.addTask {
                    let result = try? await plugin.execute(input: "# Burst\n\n\(index)", context: ActionContext())
                    return result?.success == true
                }
            }
            return await group.reduce(into: [Bool]()) { $0.append($1) }
        }

        XCTAssertEqual(results.filter { $0 }.count, 12)
        XCTAssertEqual(try Self.visibleAndHiddenNames(in: folder).count, 12)
    }

    func testFailuresReturnAMessageInsteadOfThrowing() async throws {
        let unconfigured = try makePlugin(folder: nil)
        let notConfigured = try await unconfigured.execute(input: "Hello", context: ActionContext())
        XCTAssertFalse(notConfigured.success)
        XCTAssertFalse(notConfigured.message.isEmpty)
        XCTAssertFalse(unconfigured.isConfigured)

        let folder = try Self.makeTemporaryDirectory()
        let plugin = try makePlugin(folder: folder)
        try FileManager.default.removeItem(at: folder)
        let gone = try await plugin.execute(input: "Hello", context: ActionContext())
        XCTAssertFalse(gone.success)
        XCTAssertFalse(gone.message.isEmpty)

        let existingFolder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: existingFolder) }
        let emptyPlugin = try makePlugin(folder: existingFolder)
        for blank in ["", "  \n\t "] {
            let result = try await emptyPlugin.execute(input: blank, context: ActionContext())
            XCTAssertFalse(result.success)
        }
        XCTAssertEqual(try Self.visibleAndHiddenNames(in: existingFolder), [], "an empty input must not create a file")
    }

    func testSelectFolderPersistsThroughTheHost() async throws {
        let folder = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let host = try PluginTestHostServices(defaults: [:])
        let plugin = FolderExportPlugin()
        plugin.activate(host: host)
        XCTAssertFalse(plugin.isConfigured)

        try plugin.selectFolder(at: folder)
        plugin.setFilenameTemplate("{{SLUG}}")
        plugin.setFallbackTitleTemplate("Memo")
        plugin.setOKFType("Post")

        XCTAssertTrue(plugin.isConfigured)
        XCTAssertEqual(host.userDefault(forKey: "folderPath") as? String, folder.path)

        // A fresh activation reads the same settings back.
        let reloaded = FolderExportPlugin()
        reloaded.activate(host: host)
        XCTAssertEqual(reloaded.settings, FolderExportPlugin.Settings(
            folderPath: folder.path, filenameTemplate: "{{SLUG}}", fallbackTitleTemplate: "Memo", okfType: "Post"
        ))
        let result = try await reloaded.execute(input: "No heading", context: ActionContext())
        XCTAssertTrue(result.success)
        XCTAssertEqual(try Self.visibleAndHiddenNames(in: folder), ["memo.md"])
    }

    // MARK: - Settings copy and localization

    func testWorkflowInstructionAsksForTheHeadingThatNamesTheFile() {
        let instruction = FolderExportWorkflowInstruction.text
        XCTAssertTrue(instruction.contains("# Title"))
        // The shape the instruction asks for is what the plugin reads as the title.
        XCTAssertEqual(FolderExportTitle.extract(from: "# Reply to Ana\n\nThanks."), "Reply to Ana")
    }

    func testStringCatalogCoversTheStringsTheUserSees() throws {
        let data = try Data(contentsOf: Self.pluginRoot.appendingPathComponent("Localizable.xcstrings"))
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])

        let keys = [
            "Save to Folder",
            "Save as OKF Note",
            "No export folder configured",
            "There is no text to save.",
            "Saved %@",
            "The note could not be saved (%@).",
            FolderExportWorkflowInstruction.text,
        ]
        for key in keys {
            let localizations = try XCTUnwrap(
                strings[key]?["localizations"] as? [String: Any],
                "missing catalog entry: \(key)"
            )
            for language in ["de", "es", "ja", "ru", "zh-Hans"] {
                XCTAssertNotNil(localizations[language], "\(language) missing for: \(key)")
            }
        }
    }

    // MARK: - Helpers

    private struct ParsedNote {
        /// `key`, `parent.key`, or `list[0].key` to the decoded string value.
        var scalars: [String: String]
        var body: String
    }

    /// Reads the frontmatter this plugin writes. Every value is a JSON string, which is how
    /// the writer quotes them; a line that does not fit the expected shapes fails the test.
    private static func parseFrontmatter(_ note: String, file: StaticString = #filePath, line: UInt = #line) throws -> ParsedNote {
        let lines = note.components(separatedBy: "\n")
        XCTAssertEqual(lines.first, "---", file: file, line: line)
        guard let end = lines.dropFirst().firstIndex(of: "---") else {
            XCTFail("frontmatter is not closed", file: file, line: line)
            return ParsedNote(scalars: [:], body: note)
        }

        var scalars: [String: String] = [:]
        var parent: String?
        var listIndex = -1
        for raw in lines[1..<end] {
            XCTAssertFalse(raw.isEmpty, "blank line inside frontmatter", file: file, line: line)
            if !raw.hasPrefix(" ") {
                let (key, value) = try splitKeyValue(raw, file: file, line: line)
                if value.isEmpty { parent = key; listIndex = -1 } else { parent = nil; scalars[key] = try decode(value, file: file, line: line) }
            } else if raw.hasPrefix("  - ") {
                listIndex += 1
                let (key, value) = try splitKeyValue(String(raw.dropFirst(4)), file: file, line: line)
                scalars["\(parent ?? "?")[\(listIndex)].\(key)"] = try decode(value, file: file, line: line)
            } else {
                let (key, value) = try splitKeyValue(String(raw.dropFirst(2)), file: file, line: line)
                scalars["\(parent ?? "?").\(key)"] = try decode(value, file: file, line: line)
            }
        }
        let body = lines[(end + 1)...].joined(separator: "\n").drop(while: { $0 == "\n" })
        return ParsedNote(scalars: scalars, body: String(body))
    }

    private static func splitKeyValue(_ line: String, file: StaticString, line sourceLine: UInt) throws -> (String, String) {
        guard let colon = line.firstIndex(of: ":") else {
            XCTFail("not a key line: \(line)", file: file, line: sourceLine)
            return ("", "")
        }
        let key = String(line[..<colon])
        let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return (key, value)
    }

    private static func decode(_ value: String, file: StaticString, line: UInt) throws -> String {
        let decoded = try JSONSerialization.jsonObject(with: Data(value.utf8), options: [.fragmentsAllowed])
        guard let string = decoded as? String else {
            XCTFail("value is not a quoted string: \(value)", file: file, line: line)
            return ""
        }
        return string
    }

    private static func visibleAndHiddenNames(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    private static func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FolderExport-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static var pluginRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}

/// Runs its first caller's side effect once, without sleeping or relying on timing.
private final class OSAtomicFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var isSet = false

    func setOnce() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !isSet else { return false }
        isSet = true
        return true
    }
}
