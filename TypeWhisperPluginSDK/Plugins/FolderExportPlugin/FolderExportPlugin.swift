import Foundation
import SwiftUI
import TypeWhisperPluginSDK
import os

// MARK: - Plugin Entry Point

/// Saves a result as a new file in a folder the user chose. One bundle, two Workflow action
/// targets: "Save to Folder" (raw Markdown) and "Save as OKF Note" (OKF v0.3). The action ids
/// are stored in saved workflows, so they must not change.
@objc(FolderExportPlugin)
final class FolderExportPlugin: NSObject, ActionPlugin, AdditionalActionPluginsProviding, @unchecked Sendable {
    static let pluginId = "com.koekaku.folder-export"
    static let pluginName = "Folder Export"
    static let producerName = "koe-kaku-folder-export"
    static let markdownActionId = "folder-export-save-markdown"
    static let okfActionId = "folder-export-save-okf"

    /// The manifest's version, so `generated.by` cannot drift from the released plugin.
    static let version: String = {
        guard let url = pluginModuleBundle.url(forResource: "manifest", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = json["version"] as? String else { return "0.0.0" }
        return version
    }()

    enum Format: Sendable {
        case markdown
        case okf
    }

    /// Settings cached from the host's plugin-scoped UserDefaults.
    struct Settings: Sendable, Equatable {
        var folderPath = ""
        var filenameTemplate = FolderExportTemplate.defaultFilenameTemplate
        var fallbackTitleTemplate = FolderExportTemplate.defaultFallbackTitleTemplate
        var okfType = FolderExportDocument.defaultOKFType
        /// Copies the text to the clipboard after a note was saved. Off unless the user opts in.
        var copyResultToClipboard = false

        /// Where the actions can write. The plugin ships one destination, built from the settings
        /// above, so saved settings and the folder bookmark keep working. Both actions take their
        /// folder and naming rules from a destination, so more named destinations can be added
        /// later without changing how an export runs.
        var destinations: [FolderExportDestination] {
            [FolderExportDestination(
                id: FolderExportDestination.defaultId,
                folderPath: folderPath,
                filenameTemplate: filenameTemplate,
                fallbackTitleTemplate: fallbackTitleTemplate,
                okfType: okfType
            )]
        }
    }

    private struct State {
        var host: HostServices?
        var settings = Settings()
        #if APPSTORE
        /// Security-scoped URL resolved from the folder bookmark. The sandbox only grants
        /// access to folders the user picked, so the path alone is not enough.
        var folderURL: URL?
        #endif
        var now: @Sendable () -> Date = { Date() }
        var pasteboardWriter: @Sendable (String) async -> Void = FolderExportPlugin.writeToGeneralPasteboard
    }

    /// The default clipboard writer. AppKit's pasteboard belongs to the main actor.
    @Sendable private static func writeToGeneralPasteboard(_ text: String) async {
        await MainActor.run {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    private static let logger = Logger(subsystem: "com.koekaku.folder-export", category: "FolderExport")
    private let state = OSAllocatedUnfairLock<State>(initialState: State())

    var actionName: String { String(localized: "Save to Folder", bundle: pluginModuleBundle) }
    var actionId: String { Self.markdownActionId }
    var actionIcon: String { "folder" }

    required override init() {
        super.init()
    }

    func activate(host: HostServices) {
        state.withLock { $0.host = host }
        loadSettings()
    }

    func deactivate() {
        state.withLock { $0.host = nil }
    }

    var additionalActionPlugins: [any ActionPlugin] {
        [FolderExportOKFAction(owner: self)]
    }

    @MainActor
    var settingsView: AnyView? {
        AnyView(FolderExportSettingsView(plugin: self))
    }

    var host: HostServices? { state.withLock { $0.host } }

    var settings: Settings { state.withLock { $0.settings } }

    /// Replaces the clock; tests only.
    func setClock(_ now: @escaping @Sendable () -> Date) {
        state.withLock { $0.now = now }
    }

    /// Replaces the clipboard writer; tests only.
    func setPasteboardWriter(_ writer: @escaping @Sendable (String) async -> Void) {
        state.withLock { $0.pasteboardWriter = writer }
    }

    var isConfigured: Bool {
        #if APPSTORE
        state.withLock { $0.folderURL != nil }
        #else
        !settings.folderPath.isEmpty
        #endif
    }

    // MARK: - Settings Persistence

    /// Reads UserDefaults only; no disk access beyond that on the launch path.
    private func loadSettings() {
        guard let host else { return }
        var loaded = Settings()
        loaded.folderPath = host.userDefault(forKey: "folderPath") as? String ?? ""
        loaded.filenameTemplate = host.userDefault(forKey: "filenameTemplate") as? String ?? loaded.filenameTemplate
        loaded.fallbackTitleTemplate = host.userDefault(forKey: "fallbackTitleTemplate") as? String ?? loaded.fallbackTitleTemplate
        loaded.okfType = host.userDefault(forKey: "okfType") as? String ?? loaded.okfType
        loaded.copyResultToClipboard = host.userDefault(forKey: "copyResultToClipboard") as? Bool ?? false
        let result = loaded
        state.withLock { $0.settings = result }

        #if APPSTORE
        resolveFolderBookmark()
        #endif
    }

    func setFilenameTemplate(_ value: String) {
        state.withLock { $0.settings.filenameTemplate = value }
        host?.setUserDefault(value, forKey: "filenameTemplate")
    }

    func setFallbackTitleTemplate(_ value: String) {
        state.withLock { $0.settings.fallbackTitleTemplate = value }
        host?.setUserDefault(value, forKey: "fallbackTitleTemplate")
    }

    func setOKFType(_ value: String) {
        state.withLock { $0.settings.okfType = value }
        host?.setUserDefault(value, forKey: "okfType")
    }

    func setCopyResultToClipboard(_ value: Bool) {
        state.withLock { $0.settings.copyResultToClipboard = value }
        host?.setUserDefault(value, forKey: "copyResultToClipboard")
    }

    /// Remembers the folder the user picked. The App Store edition stores a security-scoped
    /// bookmark; direct builds keep the plain path (the app's code signature decides
    /// whether macOS asks again for protected folders).
    func selectFolder(at url: URL) throws {
        #if APPSTORE
        let bookmark = try url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        state.withLock { $0.folderURL = url }
        host?.setUserDefault(bookmark, forKey: "folderBookmark")
        #endif
        state.withLock { $0.settings.folderPath = url.path }
        host?.setUserDefault(url.path, forKey: "folderPath")
        host?.notifyCapabilitiesChanged()
    }

    #if APPSTORE
    private func resolveFolderBookmark() {
        state.withLock { $0.folderURL = nil }
        guard let bookmark = host?.userDefault(forKey: "folderBookmark") as? Data else { return }

        var isStale = false
        let url: URL
        do {
            url = try URL(
                resolvingBookmarkData: bookmark,
                options: [.withSecurityScope, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
        } catch {
            Self.logger.error("Failed to resolve the folder bookmark: \(error.localizedDescription, privacy: .public)")
            return
        }

        if isStale {
            // The folder was moved or renamed. Recreate the bookmark while the resolved URL
            // is still accessible.
            let didStartAccessing = url.startAccessingSecurityScopedResource()
            defer { if didStartAccessing { url.stopAccessingSecurityScopedResource() } }
            do {
                let refreshed = try url.bookmarkData(
                    options: .withSecurityScope,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                host?.setUserDefault(refreshed, forKey: "folderBookmark")
            } catch {
                Self.logger.error("Failed to refresh the stale folder bookmark: \(error.localizedDescription, privacy: .public)")
                return
            }
        }

        state.withLock { $0.folderURL = url }
        if settings.folderPath != url.path {
            state.withLock { $0.settings.folderPath = url.path }
            host?.setUserDefault(url.path, forKey: "folderPath")
        }
    }
    #endif

    // MARK: - Execute

    func execute(input: String, context: ActionContext) async throws -> ActionResult {
        await perform(.markdown, input: input, context: context)
    }

    /// Shared by both actions. Failures come back as `success: false` with a message the host
    /// shows; nothing is thrown, and no `url` is returned because the host would copy it to
    /// the clipboard over the dictated text.
    func perform(_ format: Format, input: String, context: ActionContext) async -> ActionResult {
        guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ActionResult(success: false, message: String(localized: "There is no text to save.", bundle: pluginModuleBundle))
        }
        let (settings, now, pasteboardWriter) = state.withLock { ($0.settings, $0.now(), $0.pasteboardWriter) }
        guard let destination = settings.destinations.first, let folder = resolvedFolder(for: destination) else {
            return ActionResult(success: false, message: String(localized: "No export folder configured", bundle: pluginModuleBundle))
        }
        let release = beginFolderAccess()
        defer { release() }

        let noteContext = FolderExportNoteContext(
            appName: context.appName,
            bundleIdentifier: context.bundleIdentifier,
            language: context.language,
            timestamp: now
        )
        let naming = FolderExportTemplate.naming(
            text: input,
            context: noteContext,
            filenameTemplate: destination.filenameTemplate,
            fallbackTitleTemplate: destination.fallbackTitleTemplate
        )
        let document: String
        switch format {
        case .markdown:
            document = FolderExportDocument.markdown(input)
        case .okf:
            document = FolderExportDocument.okf(
                body: input,
                title: naming.title,
                type: destination.okfType,
                language: context.language,
                appName: context.appName,
                url: context.url,
                producerVersion: Self.version,
                now: now
            )
        }

        // File IO stays off the caller's actor (a synced folder can block), and outside any lock.
        let data = Data(document.utf8)
        let base = naming.fileBase
        do {
            let created = try await Task.detached(priority: .userInitiated) {
                try FolderExportWriter.createExclusively(base: base, contents: data, in: folder)
            }.value
            // Only after the file exists, so a failed save never replaces the clipboard. The
            // text is the action's input, not the file: an OKF note's frontmatter is not
            // something to paste. No `url` is set, because the host copies a URL as a link.
            // The write itself is not cancellable, so a dictation cancelled meanwhile still
            // has its file; it must not replace what the user copied after cancelling.
            if settings.copyResultToClipboard, !Task.isCancelled {
                await pasteboardWriter(input)
            }
            return ActionResult(
                success: true,
                message: String(format: String(localized: "Saved %@", bundle: pluginModuleBundle), created.lastPathComponent)
            )
        } catch {
            Self.logger.error("Export failed: \(error.localizedDescription, privacy: .public)")
            return ActionResult(success: false, message: error.localizedDescription)
        }
    }

    private func resolvedFolder(for destination: FolderExportDestination) -> URL? {
        #if APPSTORE
        state.withLock { $0.folderURL }
        #else
        destination.folderPath.isEmpty ? nil : URL(fileURLWithPath: destination.folderPath, isDirectory: true)
        #endif
    }

    /// Opens the security scope of the folder bookmark in the App Store edition. Call the
    /// returned closure when the file access is done.
    private func beginFolderAccess() -> () -> Void {
        #if APPSTORE
        guard let folderURL = state.withLock({ $0.folderURL }), folderURL.startAccessingSecurityScopedResource() else {
            return {}
        }
        return { folderURL.stopAccessingSecurityScopedResource() }
        #else
        return {}
        #endif
    }
}

/// The second Workflow action target of the plugin: the same folder and file name rules,
/// written as an OKF v0.3 note.
private final class FolderExportOKFAction: NSObject, ActionPlugin, @unchecked Sendable {
    static let pluginId = FolderExportPlugin.pluginId
    static let pluginName = FolderExportPlugin.pluginName

    private weak var owner: FolderExportPlugin?

    var actionName: String { String(localized: "Save as OKF Note", bundle: pluginModuleBundle) }
    var actionId: String { FolderExportPlugin.okfActionId }
    var actionIcon: String { "doc.text" }

    required override init() {
        owner = nil
        super.init()
    }

    init(owner: FolderExportPlugin) {
        self.owner = owner
        super.init()
    }

    func activate(host: HostServices) {}
    func deactivate() {}

    func execute(input: String, context: ActionContext) async throws -> ActionResult {
        guard let owner else {
            return ActionResult(success: false, message: String(localized: "No export folder configured", bundle: pluginModuleBundle))
        }
        return await owner.perform(.okf, input: input, context: context)
    }
}

// MARK: - Errors

enum FolderExportError: LocalizedError, Equatable {
    case folderMissing
    case notADirectory
    case unsafeFilename
    case tooManyCollisions
    case writeFailed(code: Int32)

    var errorDescription: String? {
        switch self {
        case .folderMissing:
            String(localized: "The export folder no longer exists. Choose a folder again.", bundle: pluginModuleBundle)
        case .notADirectory:
            String(localized: "The export location is not a folder. Choose a folder again.", bundle: pluginModuleBundle)
        case .unsafeFilename:
            String(localized: "The file name is not safe to write.", bundle: pluginModuleBundle)
        case .tooManyCollisions:
            String(localized: "Too many notes with the same name already exist in the folder.", bundle: pluginModuleBundle)
        case .writeFailed(let code):
            String(
                format: String(localized: "The note could not be saved (%@).", bundle: pluginModuleBundle),
                String(cString: strerror(code))
            )
        }
    }
}

// MARK: - Destination

/// A folder plus the naming rules used to write into it.
struct FolderExportDestination: Sendable, Equatable {
    static let defaultId = "default"

    var id: String
    var folderPath: String
    var filenameTemplate: String
    var fallbackTitleTemplate: String
    var okfType: String
}

// MARK: - Frontmatter

enum FolderExportFrontmatter {
    struct Block {
        /// The lines between the two `---` fences.
        let fields: [Substring]
        /// Everything after the closing fence.
        let body: String
    }

    /// Splits a leading `---` block off the text (LF or CRLF). A block counts only when it is
    /// closed and holds at least one `key:` line, so a Markdown rule at the top of a text is not
    /// mistaken for frontmatter.
    static func parse(_ text: String) -> Block? {
        let trimmed = text.drop(while: { $0.isWhitespace || $0 == "\u{FEFF}" })
        let lines = trimmed.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline })
        guard let first = lines.first, first.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        guard let end = lines.indices.dropFirst().first(where: {
            let line = lines[$0].trimmingCharacters(in: .whitespaces)
            return line == "---" || line == "..."
        }) else { return nil }

        let fields = Array(lines[1..<end])
        guard fields.contains(where: { $0.range(of: #"^[A-Za-z_][A-Za-z0-9_.-]*[ \t]*:"#, options: .regularExpression) != nil }) else {
            return nil
        }
        return Block(fields: fields, body: lines[(end + 1)...].joined(separator: "\n"))
    }

    /// The top-level `title:` value, without quotes. Nil when absent, empty, or a block scalar.
    static func title(in fields: [Substring]) -> String? {
        guard let line = fields.first(where: { $0.hasPrefix("title:") }) else { return nil }
        var value = line.dropFirst("title:".count).trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty, !value.hasPrefix("|"), !value.hasPrefix(">") else { return nil }

        if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
            // The plugin writes JSON strings, which are valid double-quoted YAML scalars.
            if let data = value.data(using: .utf8),
               let decoded = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? String {
                value = decoded
            } else {
                value = String(value.dropFirst().dropLast())
            }
        } else if value.count >= 2, value.hasPrefix("'"), value.hasSuffix("'") {
            value = String(value.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        } else if let comment = value.range(of: #"\s+#.*$"#, options: .regularExpression) {
            value = String(value[..<comment.lowerBound])
        }
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

// MARK: - Title

enum FolderExportTitle {
    /// The first level-1 ATX heading (`# Title`) of the text, ignoring fenced code blocks.
    /// Returns nil when there is none or it is empty.
    static func extract(from text: String) -> String? {
        firstHeading(in: text, levels: 1...1)
    }

    /// The first six words of the text that hold a letter or digit, so list markers and rules
    /// do not use up the count. Capped in characters for scripts written without spaces.
    static func firstWords(in text: String, count: Int = 6, maxCharacters: Int = 60) -> String? {
        let words = text
            .split(whereSeparator: { $0.isWhitespace })
            .filter { $0.contains(where: { $0.isLetter || $0.isNumber }) }
            .prefix(count)
        guard !words.isEmpty else { return nil }
        return String(words.joined(separator: " ").prefix(maxCharacters))
    }

    /// The first ATX heading whose level is in `levels`, ignoring fenced code blocks.
    static func firstHeading(in text: String, levels: ClosedRange<Int>) -> String? {
        var fence: Character?
        var fenceLength = 0
        for rawLine in text.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }) {
            let line = Substring(rawLine)
            let indent = line.prefix(while: { $0 == " " }).count
            let body = line.dropFirst(indent)

            if let marker = body.first, marker == "`" || marker == "~" {
                let run = body.prefix(while: { $0 == marker }).count
                if run >= 3, indent <= 3 {
                    if let open = fence {
                        // A closing fence uses the same character, is at least as long, and has no info string.
                        if open == marker, run >= fenceLength,
                           body.dropFirst(run).allSatisfy({ $0 == " " || $0 == "\t" }) {
                            fence = nil
                        }
                    } else {
                        fence = marker
                        fenceLength = run
                    }
                    continue
                }
            }
            if fence != nil { continue }
            guard indent <= 3, body.hasPrefix("#") else { continue }

            let hashes = body.prefix(while: { $0 == "#" }).count
            guard hashes <= 6, levels.contains(hashes) else { continue }
            let rest = body.dropFirst(hashes)
            // `#Title` without a space is not a heading; a bare `#` is an empty one.
            guard rest.isEmpty || rest.first == " " || rest.first == "\t" else { continue }

            var title = rest.trimmingCharacters(in: .whitespaces)
            // Optional closing sequence: `# Title ##`.
            if let closing = title.range(of: #"(^|\s)#+\s*$"#, options: .regularExpression) {
                title = String(title[..<closing.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
            return title.isEmpty ? nil : title
        }
        return nil
    }
}

// MARK: - Outer code fence

/// Models sometimes wrap a whole answer in a ```` ```markdown ```` fence although they were told
/// not to. The file keeps the text as it came, but the fence must not name it: without this, the
/// info string `markdown` became the first word of the slug.
enum FolderExportFence {
    /// Info strings of a fence that wraps a Markdown document. Any other language (`python`, `json`)
    /// marks real code, so that block keeps being read as code.
    private static let wrapperInfoStrings: Set<String> = ["", "markdown", "md"]

    /// The text without a fence that wraps all of it, for naming only. An opening fence that is
    /// never closed (a truncated answer) is dropped as well. A ```` ```markdown ```` fence that
    /// closes before the end is the wrapper followed by a remark, which is kept. A bare fence that
    /// closes before the end is an ordinary code block with prose after it, so the text stays as
    /// it is. A leading byte order mark is ignored when looking for the fence.
    static func unwrappingOuter(_ text: String) -> String {
        let readable = text.first == "\u{FEFF}" ? String(text.dropFirst()) : text
        var lines = readable.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline })
            .map(Substring.init)
        guard let first = lines.firstIndex(where: { !isBlank($0) }),
              let opening = fence(in: lines[first]),
              wrapperInfoStrings.contains(opening.info.lowercased()) else { return text }

        func closes(_ line: Substring) -> Bool {
            guard let closing = fence(in: line), closing.info.isEmpty else { return false }
            return closing.marker == opening.marker && closing.length >= opening.length
        }

        var end = lines.endIndex
        var trailing: [Substring] = []
        if let last = lines.lastIndex(where: { !isBlank($0) }), last > first, closes(lines[last]) {
            end = last
        } else if let early = lines[(first + 1)...].firstIndex(where: closes) {
            // The fence closes before the end. Labelled `markdown`, it is the wrapper followed by
            // a remark ("Hope this helps"), and the remark stays in the text. Bare, it is just a
            // code block with prose after it.
            guard !opening.info.isEmpty else { return text }
            end = early
            trailing = Array(lines[(early + 1)...])
        }
        lines = Array(lines[(first + 1)..<end]) + trailing
        return lines.joined(separator: "\n")
    }

    private static func isBlank(_ line: Substring) -> Bool {
        line.allSatisfy { $0 == " " || $0 == "\t" }
    }

    /// A fence line: up to three spaces of indent, then three or more backticks or tildes. The
    /// info string of a backtick fence cannot hold a backtick.
    private static func fence(in line: Substring) -> (marker: Character, length: Int, info: String)? {
        let indent = line.prefix(while: { $0 == " " }).count
        let body = line.dropFirst(indent)
        guard indent <= 3, let marker = body.first, marker == "`" || marker == "~" else { return nil }
        let length = body.prefix(while: { $0 == marker }).count
        guard length >= 3 else { return nil }
        let info = body.dropFirst(length).trimmingCharacters(in: .whitespaces)
        if marker == "`", info.contains("`") { return nil }
        return (marker, length, info)
    }
}

// MARK: - Slug and file names

enum FolderExportSlug {
    /// Most bytes (in the decomposed form macOS hands to the file system) of a slug.
    static let maxBytes = 120

    /// The slug for a text, with no extra model call. The first of these that leaves a letter or
    /// digit names it: the frontmatter `title:`, the first level-1 heading, the first heading of
    /// any level, the first six words, the fallback title. Otherwise `note`. Headings and words
    /// are read after the frontmatter, so a YAML comment is never taken for a heading.
    static func resolve(from text: String, fallbackTitle: String = "") -> String {
        let readable = FolderExportFence.unwrappingOuter(text)
        let frontmatter = FolderExportFrontmatter.parse(readable)
        let content = frontmatter?.body ?? readable
        let candidates: [String?] = [
            frontmatter.flatMap { FolderExportFrontmatter.title(in: $0.fields) },
            FolderExportTitle.firstHeading(in: content, levels: 1...1),
            FolderExportTitle.firstHeading(in: content, levels: 2...6),
            FolderExportTitle.firstWords(in: content),
            fallbackTitle,
        ]
        for case let candidate? in candidates {
            let slug = make(candidate)
            if !slug.isEmpty { return slug }
        }
        return FolderExportFilename.fallback
    }

    /// Lowercase, Latin accents folded away, letters and digits of any script kept (CJK
    /// survives), everything else collapsed to `-`. Empty when nothing is left.
    static func make(_ text: String) -> String {
        var result = ""
        var pendingSeparator = false
        for character in text.precomposedStringWithCanonicalMapping {
            let folded = foldLatin(character).lowercased()
            guard let first = folded.unicodeScalars.first,
                  first.properties.isAlphabetic || first.properties.numericType != nil else {
                pendingSeparator = !result.isEmpty
                continue
            }
            if pendingSeparator {
                result.append("-")
                pendingSeparator = false
            }
            result.append(folded)
        }
        return capBytes(result, to: maxBytes).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    /// Drops accents from Latin letters only. A blanket diacritic fold would also turn the
    /// kana `が` into `か` and `й` into `и`, which changes the word.
    private static func foldLatin(_ character: Character) -> String {
        let decomposed = String(character).decomposedStringWithCanonicalMapping.unicodeScalars
        guard let base = decomposed.first, isLatin(base) else { return String(character) }
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: decomposed.filter { $0.properties.generalCategory != .nonspacingMark })
        return String(scalars)
    }

    private static func isLatin(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x41...0x5A, 0x61...0x7A, 0xC0...0x24F, 0x1E00...0x1EFF: true
        default: false
        }
    }

    static func capBytes(_ text: String, to limit: Int) -> String {
        var result = ""
        var bytes = 0
        for character in text {
            bytes += String(character).decomposedStringWithCanonicalMapping.utf8.count
            guard bytes <= limit else { break }
            result.append(character)
        }
        return result
    }
}

enum FolderExportFilename {
    /// File names hold at most 255 bytes, counted in the decomposed form; 240 leaves room
    /// for `.md` and a collision counter.
    static let maxBytes = 240
    static let fallback = "note"

    private static let illegal = CharacterSet(charactersIn: "/\\:*?\"<>|[]").union(.controlCharacters)
    /// OKF reserves these base names at every level of a bundle (spec §3.1).
    private static let reserved: Set<String> = ["index", "log"]

    /// Reduces a template result to one safe path component without extension: no separators
    /// or other illegal characters, no leading dots (hidden files are not part of a bundle),
    /// a capped length, and never `index` or `log`.
    static func component(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.lowercased().hasSuffix(".md") { name = String(name.dropLast(3)) }
        name = name.components(separatedBy: illegal).joined()
        name = String(name.drop(while: { $0 == "." || $0.isWhitespace }))
        name = FolderExportSlug.capBytes(name, to: maxBytes)
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasSuffix(".") { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return fallback }
        if reserved.contains(name.lowercased()) { return "\(name)-note" }
        return name
    }
}

// MARK: - Template

struct FolderExportNoteContext: Equatable {
    var appName: String?
    var bundleIdentifier: String?
    var language: String?
    var timestamp: Date
}

enum FolderExportTemplate {
    static let defaultFilenameTemplate = "{{DATE}}-{{SLUG}}"
    static let defaultFallbackTitleTemplate = "{{APP}} {{TIME}}"

    /// One pass over the template, so a value that contains a placeholder (a title such as
    /// `Fix {{DATE}}`) stays as it is. `{{DATE}}` and `{{date}}` work; other spellings and
    /// unknown names stay as they are.
    static func resolve(_ template: String, context: FolderExportNoteContext, title: String = "", slug: String = "") -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.calendar = Calendar(identifier: .gregorian)
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let timeFormatter = DateFormatter()
        timeFormatter.calendar = Calendar(identifier: .gregorian)
        timeFormatter.locale = Locale(identifier: "en_US_POSIX")
        timeFormatter.dateFormat = "HH-mm-ss"

        let values: [String: String] = [
            "APP": context.appName ?? "Unknown",
            "BUNDLE_ID": context.bundleIdentifier ?? "",
            "DATE": dateFormatter.string(from: context.timestamp),
            "LANG": context.language ?? "unknown",
            "LANGUAGE": context.language ?? "unknown",
            "SLUG": slug,
            "TIME": timeFormatter.string(from: context.timestamp),
            "TITLE": title,
        ]
        let placeholder = try! Regex(#"\{\{([A-Za-z_]+)\}\}"#)
        return template.replacing(placeholder) { match in
            let whole = String(template[match.range])
            guard let name = match.output[1].substring.map(String.init),
                  name == name.uppercased() || name == name.lowercased(),
                  let value = values[name.uppercased()] else { return whole }
            return value
        }
    }

    struct Naming: Equatable {
        /// Shown as `title` in OKF frontmatter: the first H1, else the resolved fallback title.
        let title: String
        /// File name without extension; always a single safe path component.
        let fileBase: String
    }

    /// Title and file name of a note. The title is the frontmatter `title:`, else the first H1 of
    /// the text, else the fallback title template; `{{TITLE}}` is that title. `{{SLUG}}` follows
    /// `FolderExportSlug.resolve`, which reads the text itself and uses the fallback title last.
    static func naming(
        text: String,
        context: FolderExportNoteContext,
        filenameTemplate: String,
        fallbackTitleTemplate: String
    ) -> Naming {
        let filename = filenameTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultFilenameTemplate
            : filenameTemplate
        let fallbackTemplate = fallbackTitleTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultFallbackTitleTemplate
            : fallbackTitleTemplate

        let fallbackTitle = resolve(fallbackTemplate, context: context)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let readable = FolderExportFence.unwrappingOuter(text)
        let frontmatter = FolderExportFrontmatter.parse(readable)
        let title = frontmatter.flatMap { FolderExportFrontmatter.title(in: $0.fields) }
            ?? FolderExportTitle.extract(from: frontmatter?.body ?? readable)
            ?? (fallbackTitle.isEmpty ? "Note" : fallbackTitle)
        let slug = FolderExportSlug.resolve(from: text, fallbackTitle: fallbackTitle)

        let base = resolve(filename, context: context, title: title, slug: slug)
        return Naming(title: title, fileBase: FolderExportFilename.component(base))
    }
}

// MARK: - Documents

enum FolderExportDocument {
    /// Raw Markdown: the text as it came, with exactly one trailing newline.
    static func markdown(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    static let defaultOKFType = "Note"

    /// An OKF v0.3 note. Only `type` is required by the spec; `title` is recommended, and
    /// `generated.by` is required once `generated` is present. `sources[].resource` is
    /// required, so the list is left out when there is neither a URL nor an app. Never
    /// writes `verified`: nobody checked this text.
    ///
    /// A text that already starts with a frontmatter block, such as the OKF writing templates
    /// produce, is written as it is: a second block would break the note.
    static func okf(
        body: String,
        title: String,
        type: String,
        language: String?,
        appName: String?,
        url: String?,
        producerVersion: String,
        now: Date
    ) -> String {
        if FolderExportFrontmatter.parse(body) != nil { return markdown(body) }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(identifier: "UTC")

        let resolvedType = type.trimmingCharacters(in: .whitespacesAndNewlines)
        var lines = ["---"]
        lines.append("type: \(yamlScalar(resolvedType.isEmpty ? defaultOKFType : resolvedType))")
        lines.append("title: \(yamlScalar(title))")
        lines.append("generated:")
        lines.append("  by: \(yamlScalar("\(FolderExportPlugin.producerName)/\(producerVersion)"))")
        lines.append("  at: \(yamlScalar(formatter.string(from: now)))")
        if let resource = sourceResource(appName: appName, url: url) {
            lines.append("sources:")
            lines.append("  - resource: \(yamlScalar(resource))")
        }
        if let language, !language.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.append("x-koe-kaku-language: \(yamlScalar(language))")
        }
        lines.append("---")
        return lines.joined(separator: "\n") + "\n\n" + markdown(body)
    }

    private static func sourceResource(appName: String?, url: String?) -> String? {
        if let url = url?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty { return url }
        if let app = appName?.trimmingCharacters(in: .whitespacesAndNewlines), !app.isEmpty {
            return "dictation in \(app)"
        }
        return nil
    }

    /// A JSON string is a valid double-quoted YAML scalar. Line separators and C1 controls
    /// that JSON leaves raw are not allowed in YAML, so they become spaces first.
    static func yamlScalar(_ value: String) -> String {
        let cleaned = String(String.UnicodeScalarView(value.unicodeScalars.map { scalar -> Unicode.Scalar in
            switch scalar.value {
            case 0x7F...0x9F, 0x2028, 0x2029: " "
            default: scalar
            }
        }))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard let data = try? encoder.encode(cleaned),
              let encoded = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return encoded
    }
}

// MARK: - Writer

/// Creates new files and never replaces one. The text goes to a hidden temporary file in the
/// target folder first, then moves to its final name with an exclusive rename, so a sync
/// client never sees a half-written note and a file that appears between "name is free" and
/// "move" is skipped, not overwritten.
enum FolderExportWriter {
    /// Moves or writes `tempPath` to `finalPath` without replacing an existing file.
    /// Returns 0 on success, otherwise the `errno`.
    typealias Strategy = @Sendable (_ tempPath: String, _ finalPath: String, _ data: Data) -> Int32

    static let maxCollisionAttempts = 1000

    static func createExclusively(
        base: String,
        contents: Data,
        in folder: URL,
        fileManager: FileManager = .default,
        strategies: [Strategy] = FolderExportWriter.defaultStrategies,
        maxAttempts: Int = FolderExportWriter.maxCollisionAttempts
    ) throws -> URL {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: folder.path, isDirectory: &isDirectory) else {
            throw FolderExportError.folderMissing
        }
        guard isDirectory.boolValue else { throw FolderExportError.notADirectory }
        guard !base.isEmpty, !base.contains("/"), !base.hasPrefix(".") else {
            throw FolderExportError.unsafeFilename
        }

        let tempPath = folder.appendingPathComponent(".koe-kaku-export-\(UUID().uuidString).tmp").path
        let code = writeNew(at: tempPath, data: contents, mode: 0o644)
        guard code == 0 else { throw FolderExportError.writeFailed(code: code) }
        defer { unlink(tempPath) }

        let expectedParent = folder.standardizedFileURL.path
        for attempt in 1...max(1, maxAttempts) {
            let name = attempt == 1 ? "\(base).md" : "\(base) \(attempt).md"
            let target = folder.appendingPathComponent(name)
            guard target.deletingLastPathComponent().standardizedFileURL.path == expectedParent else {
                throw FolderExportError.unsafeFilename
            }

            var result: Int32 = ENOTSUP
            for strategy in strategies {
                result = strategy(tempPath, target.path, contents)
                // Fall through to the next primitive only when the file system cannot do this one.
                guard result == ENOTSUP || result == EINVAL || result == EPERM else { break }
            }
            switch result {
            case 0: return target
            case EEXIST: continue
            default: throw FolderExportError.writeFailed(code: result)
            }
        }
        throw FolderExportError.tooManyCollisions
    }

    static let defaultStrategies: [Strategy] = [renameExclusive, hardLink, writeDirect]

    /// `renamex_np(..., RENAME_EXCL)`: atomic, fails with `EEXIST` if the target exists.
    static let renameExclusive: Strategy = { temp, final, _ in
        renamex_np(temp, final, UInt32(RENAME_EXCL)) == 0 ? 0 : errno
    }

    /// `link()` also fails with `EEXIST`; the temporary name is removed by the caller.
    static let hardLink: Strategy = { temp, final, _ in
        link(temp, final) == 0 ? 0 : errno
    }

    /// Last resort for file systems with neither primitive: exclusive create, then write.
    static let writeDirect: Strategy = { _, final, data in
        let code = writeNew(at: final, data: data, mode: 0o644)
        if code != 0 && code != EEXIST { unlink(final) }
        return code
    }

    /// `open(O_CREAT | O_EXCL)` and a full write. Returns 0 or the `errno`.
    private static func writeNew(at path: String, data: Data, mode: mode_t) -> Int32 {
        let descriptor = open(path, O_WRONLY | O_CREAT | O_EXCL, mode)
        guard descriptor >= 0 else { return errno }
        var failure: Int32 = 0
        data.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let written = write(descriptor, buffer.baseAddress! + offset, buffer.count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    failure = errno
                    return
                }
                offset += written
            }
        }
        if failure == 0, fsync(descriptor) != 0 { failure = errno }
        if close(descriptor) != 0, failure == 0 { failure = errno }
        if failure != 0 { unlink(path) }
        return failure
    }
}

// MARK: - Settings View

/// The text of the copyable Workflow Instruction: it makes the LLM start with the `# Title`
/// line that names the file and fills `title` in an OKF note.
enum FolderExportWorkflowInstruction {
    static var text: String {
        String(
            localized: "You are an assistant that turns spoken dictation into a clean Markdown note. Start with a level-1 heading (# Title) holding a short title of at most eight words, then write the note below it. Structure the text with paragraphs and bullet points where it helps, fix grammar and remove filler words while keeping the meaning. Output only the note, no explanations.",
            bundle: pluginModuleBundle
        )
    }

    /// For saving a dictation as it is. A Custom Workflow always runs its instruction through the
    /// language model, so this is the closest to a no-rewrite export the host offers today.
    static var passThroughText: String {
        String(
            localized: "Return the text unchanged. Do not add, remove or reword anything.",
            bundle: pluginModuleBundle
        )
    }
}

private struct FolderExportSettingsView: View {
    let plugin: FolderExportPlugin
    @State private var folderPath = ""
    @State private var isConfigured = false
    @State private var filenameTemplate = FolderExportTemplate.defaultFilenameTemplate
    @State private var fallbackTitleTemplate = FolderExportTemplate.defaultFallbackTitleTemplate
    @State private var okfType = FolderExportDocument.defaultOKFType
    @State private var copyResultToClipboard = false
    @State private var selectionError: String?
    private let bundle = pluginModuleBundle

    /// What a note would be called with the current templates, for a note that starts with a
    /// heading and for one that does not.
    private func previewFilename(text: String) -> String {
        let context = FolderExportNoteContext(
            appName: "Notes",
            bundleIdentifier: "com.apple.Notes",
            language: "en",
            timestamp: Date()
        )
        let naming = FolderExportTemplate.naming(
            text: text,
            context: context,
            filenameTemplate: filenameTemplate,
            fallbackTitleTemplate: fallbackTitleTemplate
        )
        return naming.fileBase
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Export Folder", bundle: bundle)
                    .font(.headline)

                HStack(spacing: 8) {
                    Text(folderPath.isEmpty ? String(localized: "No folder selected", bundle: bundle) : folderPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    Button(String(localized: "Browse...", bundle: bundle)) {
                        selectFolder()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Text("Notes are saved as new files. Existing files are never changed or replaced.", bundle: bundle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)

                if !folderPath.isEmpty && !isConfigured {
                    Text("Folder Export can no longer access this folder. Choose it again with Browse.", bundle: bundle)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                if let selectionError {
                    Text(selectionError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("File Name", bundle: bundle)
                    .font(.headline)

                HStack {
                    Text("Filename:", bundle: bundle)
                        .frame(width: 100, alignment: .trailing)
                    TextField(FolderExportTemplate.defaultFilenameTemplate, text: $filenameTemplate)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .onChange(of: filenameTemplate) { _, newValue in
                            plugin.setFilenameTemplate(newValue)
                        }
                        .accessibilityLabel(Text("Filename:", bundle: bundle))
                }

                HStack {
                    Text("Fallback title:", bundle: bundle)
                        .frame(width: 100, alignment: .trailing)
                    TextField(FolderExportTemplate.defaultFallbackTitleTemplate, text: $fallbackTitleTemplate)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .onChange(of: fallbackTitleTemplate) { _, newValue in
                            plugin.setFallbackTitleTemplate(newValue)
                        }
                        .accessibilityLabel(Text("Fallback title:", bundle: bundle))
                }

                Text("Preview: \(previewFilename(text: "# Weekly sync\n\nNotes")).md", bundle: bundle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 108)

                Text("Without a heading: \(previewFilename(text: "Notes")).md", bundle: bundle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 108)

                Text("Placeholders: {{DATE}}, {{TIME}}, {{APP}}, {{LANG}}, {{TITLE}}, {{SLUG}}", bundle: bundle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)

                Text("The title is the frontmatter title or the first level-1 heading (# Title) of the text; without one, the fallback title is used. {{SLUG}} comes from the frontmatter title, else the first heading, else the first words of the text, in lowercase letters, digits and dashes. A name that already exists gets a number.", bundle: bundle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Toggle(isOn: $copyResultToClipboard) {
                    Text("Also copy the result to the clipboard", bundle: bundle)
                }
                .onChange(of: copyResultToClipboard) { _, newValue in
                    plugin.setCopyResultToClipboard(newValue)
                }

                Text("After a note is saved, its text is also copied to the clipboard. If saving fails, the clipboard is not changed.", bundle: bundle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("OKF Notes", bundle: bundle)
                    .font(.headline)

                HStack {
                    Text("Type:", bundle: bundle)
                        .frame(width: 100, alignment: .trailing)
                    TextField(FolderExportDocument.defaultOKFType, text: $okfType)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: okfType) { _, newValue in
                            plugin.setOKFType(newValue)
                        }
                        .accessibilityLabel(Text("Type:", bundle: bundle))
                }

                Text("The OKF type that Save as OKF Note writes, for example Note, Email, Post or Prompt.", bundle: bundle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text("Workflow Instruction", bundle: bundle)
                    .font(.headline)

                Text("Create a Custom Workflow, paste this into Instruction, and set Action Target to \"Save to Folder\" or \"Save as OKF Note\".", bundle: bundle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                let prompt = FolderExportWorkflowInstruction.text
                Text(prompt)
                    .font(.system(.caption, design: .monospaced))
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(6)

                Button(String(localized: "Copy Instruction", bundle: bundle)) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(prompt, forType: .string)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Text("To save a dictation without rewriting it, use this Instruction instead. The file is named after the frontmatter title or the # Title line of the text if it has one, and after its first words otherwise.", bundle: bundle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                let passThrough = FolderExportWorkflowInstruction.passThroughText
                Text(passThrough)
                    .font(.system(.caption, design: .monospaced))
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(6)

                Button(String(localized: "Copy Instruction", bundle: bundle)) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(passThrough, forType: .string)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding()
        .onAppear {
            let settings = plugin.settings
            folderPath = settings.folderPath
            isConfigured = plugin.isConfigured
            filenameTemplate = settings.filenameTemplate
            fallbackTitleTemplate = settings.fallbackTitleTemplate
            okfType = settings.okfType
            copyResultToClipboard = settings.copyResultToClipboard
        }
    }

    private func selectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose the folder for exported notes", bundle: bundle)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try plugin.selectFolder(at: url)
            selectionError = nil
            folderPath = url.path
            isConfigured = plugin.isConfigured
        } catch {
            selectionError = String(
                format: String(localized: "Could not remember this folder: %@", bundle: bundle),
                error.localizedDescription
            )
        }
    }
}

private let pluginModuleBundle: Bundle = {
#if SWIFT_PACKAGE
    Bundle.module
#else
    Bundle(for: FolderExportPlugin.self)
#endif
}()
