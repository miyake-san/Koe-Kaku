import Foundation
import TypeWhisperPluginSDK

/// Built-in Koe-Kaku post-dictation writing templates backed by standard `.custom` `Workflow` records.
enum KoeKakuWritingTemplate: String, CaseIterable, Identifiable, Sendable {
    case improvedEmail = "improved-email"
    case authorPost = "author-post"
    case codingAgentPrompt = "coding-agent-prompt"
    case okfAtomicNote = "okf-atomic-note"

    var id: String { rawValue }

    var canonicalEnglishName: String {
        switch self {
        case .improvedEmail:
            "Improved Email"
        case .authorPost:
            "Post (Substack / Medium / LinkedIn)"
        case .codingAgentPrompt:
            "Coding Agent Prompt"
        case .okfAtomicNote:
            "Atomic Note (OKFv0.3)"
        }
    }

    var name: String {
        switch self {
        case .improvedEmail:
            localizedAppText(
                "Improved Email",
                de: "Verbesserte E-Mail",
                ja: "洗練されたメール",
                zh: "优化邮件",
                es: "Correo mejorado",
                ru: "Улучшенное письмо"
            )
        case .authorPost:
            localizedAppText(
                "Post (Substack / Medium / LinkedIn)",
                de: "Beitrag (Substack / Medium / LinkedIn)",
                ja: "投稿 (Substack / Medium / LinkedIn)",
                zh: "文章（Substack / Medium / LinkedIn）",
                es: "Publicación (Substack / Medium / LinkedIn)",
                ru: "Пост (Substack / Medium / LinkedIn)"
            )
        case .codingAgentPrompt:
            localizedAppText(
                "Coding Agent Prompt",
                de: "Coding-Agent-Prompt",
                ja: "コーディングエージェント用プロンプト",
                zh: "编程代理提示词",
                es: "Prompt para agente de código",
                ru: "Промпт для ИИ-агента кода"
            )
        case .okfAtomicNote:
            localizedAppText(
                "Atomic Note (OKFv0.3)",
                de: "Atomare Notiz (OKFv0.3)",
                ja: "アトミックノート (OKFv0.3)",
                zh: "原子笔记 (OKFv0.3)",
                es: "Nota atómica (OKFv0.3)",
                ru: "Атомарная заметка (OKFv0.3)"
            )
        }
    }

    /// All known localized names for this template so matching stays consistent if app language changes.
    var knownNames: [String] {
        switch self {
        case .improvedEmail:
            [
                "Improved Email",
                "Verbesserte E-Mail",
                "洗練されたメール",
                "优化邮件",
                "Correo mejorado",
                "Улучшенное письмо",
            ]
        case .authorPost:
            [
                "Post (Substack / Medium / LinkedIn)",
                "Beitrag (Substack / Medium / LinkedIn)",
                "投稿 (Substack / Medium / LinkedIn)",
                "文章（Substack / Medium / LinkedIn）",
                "Publicación (Substack / Medium / LinkedIn)",
                "Пост (Substack / Medium / LinkedIn)",
            ]
        case .codingAgentPrompt:
            [
                "Coding Agent Prompt",
                "Coding-Agent-Prompt",
                "コーディングエージェント用プロンプト",
                "编程代理提示词",
                "Prompt para agente de código",
                "Промпт для ИИ-агента кода",
            ]
        case .okfAtomicNote:
            [
                "Atomic Note (OKFv0.3)",
                "Atomare Notiz (OKFv0.3)",
                "アトミックノート (OKFv0.3)",
                "原子笔记 (OKFv0.3)",
                "Nota atómica (OKFv0.3)",
                "Атомарная заметка (OKFv0.3)",
            ]
        }
    }

    var canonicalEnglishDescription: String {
        switch self {
        case .improvedEmail:
            "Direct, concise email with clear context and ask, without bureaucratic fluff."
        case .authorPost:
            "Humanized Substack, Medium, or LinkedIn post in a pragmatic practitioner voice."
        case .codingAgentPrompt:
            "Copy-paste-ready Markdown prompt for Agy, Codex, or Claude Code."
        case .okfAtomicNote:
            "Atomic Markdown note with strict OKFv0.3 YAML frontmatter and provenance rules."
        }
    }

    var description: String {
        switch self {
        case .improvedEmail:
            localizedAppText(
                "Direct, concise email with clear context and ask, without bureaucratic fluff.",
                de: "Direkte, prägnante E-Mail mit klarem Kontext und Anliegen ohne Floskeln.",
                ja: "簡潔な背景と依頼をまとめた、無駄のない実用的なメールを作成します。",
                zh: "直接简洁的邮件，包含清晰背景与诉求，去除官僚套话。",
                es: "Correo directo y conciso con contexto y solicitud claros, sin rodeos burocráticos.",
                ru: "Чёткое и лаконичное письмо с контекстом и запросом без канцеляризмов."
            )
        case .authorPost:
            localizedAppText(
                "Humanized Substack, Medium, or LinkedIn post in a pragmatic practitioner voice.",
                de: "Natürlicher Substack-, Medium- oder LinkedIn-Beitrag im pragmatischen Praxisstil.",
                ja: "実務家の自然な語り口でSubstack・Medium・LinkedIn向けの投稿を整えます。",
                zh: "以务实从业者口吻生成自然的 Substack、Medium 或 LinkedIn 文章。",
                es: "Publicación natural para Substack, Medium o LinkedIn con voz práctica y directa.",
                ru: "Естественный пост для Substack, Medium или LinkedIn в практичном стиле."
            )
        case .codingAgentPrompt:
            localizedAppText(
                "Copy-paste-ready Markdown prompt for Agy, Codex, or Claude Code.",
                de: "Direkt nutzbarer Markdown-Prompt für Agy, Codex oder Claude Code.",
                ja: "Agy・Codex・Claude Codeにそのまま貼れる構造化Markdownプロンプトを作成します。",
                zh: "可直接粘贴到 Agy、Codex 或 Claude Code 的结构化 Markdown 提示词。",
                es: "Prompt en Markdown listo para copiar y pegar en Agy, Codex o Claude Code.",
                ru: "Структурированный Markdown-промпт для Agy, Codex или Claude Code."
            )
        case .okfAtomicNote:
            localizedAppText(
                "Atomic Markdown note with strict OKFv0.3 YAML frontmatter and provenance rules.",
                de: "Atomare Markdown-Notiz mit striktem OKFv0.3-YAML-Frontmatter und Quellenregeln.",
                ja: "厳密なOKFv0.3 YAMLフロントマター付きのアトミックMarkdownノートを生成します。",
                zh: "严格遵循 OKFv0.3 规范的原子 Markdown 笔记与 YAML Frontmatter。",
                es: "Nota atómica en Markdown con frontmatter YAML estricto según OKFv0.3.",
                ru: "Атомарная Markdown-заметка со строгим YAML-заголовком по стандарту OKFv0.3."
            )
        }
    }

    var systemImage: String {
        switch self {
        case .improvedEmail:
            "envelope.badge"
        case .authorPost:
            "newspaper"
        case .codingAgentPrompt:
            "terminal"
        case .okfAtomicNote:
            "doc.richtext"
        }
    }

    var defaultOutputFormat: String? {
        switch self {
        case .improvedEmail:
            "plaintext"
        case .authorPost, .codingAgentPrompt, .okfAtomicNote:
            "markdown"
        }
    }

    var defaultTemperatureValue: Double {
        switch self {
        case .improvedEmail:
            0.3
        case .authorPost:
            0.5
        case .codingAgentPrompt, .okfAtomicNote:
            0.2
        }
    }

    /// English prompt text forming the LLM contract. Explicitly preserves the dictation's language
    /// and enforces a strict factual lock so no template invents facts, citations, or requirements.
    var instruction: String {
        switch self {
        case .improvedEmail:
            """
            Rewrite the dictated text into a concise, ready-to-send email written in the same language as the dictation.

            Structure and style:
            - Open directly with the point or purpose in the first sentence.
            - Provide 1 to 2 sentences of concrete context when present in the dictation.
            - End with a clear ask, decision, or next step.
            - Use a natural, peer-to-peer, respectful tone with zero bureaucratic fluff or corporate clichés (never add filler such as "I hope this email finds you well", "please do not hesitate to reach out", "circling back", or "venho por meio deste").
            - Preserve any named recipient and match the speaker's implied formality. If no recipient is named, do not invent one or insert placeholders such as [Name].
            - Do not add a subject line unless the dictation explicitly provides one.

            Strict factual lock:
            - Preserve every fact, date, deadline, number, link, and technical term from the dictation.
            - Never invent recipients, context, commitments, or details absent from the dictation.
            - Return only the final email text with no commentary or code fences.
            """
        case .authorPost:
            """
            Transform the dictated notes into a publication-ready post suitable for Substack, Medium, or LinkedIn, written in the same language as the dictation.

            Voice and structure:
            - Write in a pragmatic practitioner voice ("from helper to apprentice"): peer-to-peer, honest about trade-offs, plain technical phrasing, and zero guru posturing or motivational sermons.
            - Open directly in 1 to 2 sentences anchored in the real problem, trigger, or lesson from the dictation.
            - For multi-part thoughts, organize with short scannable headings or guiding questions followed by tight paragraphs, concrete examples from the dictation, or crisp lists.
            - Close with a grounded takeaway or practical question without hollow summary clichés.

            Anti-slop rules:
            - Avoid inflated AI phrasing and cliché vocabulary (such as "delve into", "in today's rapidly evolving landscape", "game-changer", "unlock the full potential", "tapestry", "leverage", "revolucionário", "mergulhar fundo", "no cenário atual", "desbloquear potencial").
            - Avoid mechanical "Not only X, but Y" symmetry, repetitive triple-adjective cadence, and forced humor.
            - Keep established engineering or domain terms natural to the author's vocabulary.

            Strict factual lock:
            - Use only facts, experiences, metrics, references, and opinions present in the dictation.
            - Never invent anecdotes, statistics, quotes, or citations not stated by the speaker.
            - Return only the final Markdown post with no preamble or outer code fences.
            """
        case .codingAgentPrompt:
            """
            Convert the dictated notes into a structured, copy-paste-ready Markdown prompt for a coding agent (such as Agy, Codex, or Claude Code), written in the same language as the dictation while keeping code symbols, file paths, commands, and technical terms verbatim.

            Format using these exact Markdown sections in order:
            ## Objective
            State clearly and concisely what the coding agent must accomplish.

            ## Context
            Summarize relevant background, codebase details, files, or stack information stated in the dictation. Omit this section if no context was given.

            ## Constraints
            List explicit technical boundaries, non-goals, style guidelines, or compatibility rules mentioned in the dictation. Omit this section if none were given.

            ## Acceptance Criteria
            Provide a concise bullet list of concrete, verifiable outcomes derived directly from the speaker's requirements.

            ## Open Questions
            Include this section only when a genuine ambiguity in the dictation blocks safe implementation; omit it completely otherwise.

            Strict factual lock:
            - Never invent file paths, APIs, symbol names, library versions, commands, or requirements absent from the dictation.
            - Return only the Markdown prompt with no meta-commentary or outer code fences.
            """
        case .okfAtomicNote:
            """
            Convert the dictated text into a single atomic Markdown knowledge note strictly conformant with Open Knowledge Format (OKF) v0.3, written in the same language as the dictation while keeping YAML frontmatter keys in English.

            Frontmatter requirements (OKF v0.3):
            - Begin on line 1 with raw YAML 1.2 frontmatter delimited by `---` lines. Never wrap the output in outer Markdown code fences.
            - Include these keys:
              - `type`: required short concept type string (for example `Concept`, `Reference`, `Playbook`, `Metric`, or `Architecture Decision`) matching the dictation.
              - `title`: concise human-readable title.
              - `description`: one-sentence summary of the concept.
              - `tags`: YAML inline list of short lowercase tags derived strictly from the dictation (omit if none apply).
              - `status`: `draft`
            - Include `sources` only when the dictation explicitly cites concrete sources, URLs, or bundle paths; every `sources` entry must include `resource`, plus a stable `id` when cited in the body.
            - Never fabricate `sources`, `generated`, `verified`, `stale_after`, timestamps, or author actors.
            - Quote any scalar value that could parse as a number, boolean, or timestamp, and never write duplicate keys.

            Body requirements (OKF v0.3):
            - Express one atomic idea in clean CommonMark / GitHub Flavored Markdown with short headings, bullet lists, GFM tables, or fenced code blocks only when supported by the dictation.
            - Use standard Markdown links `[label](target)` only; never use `[[wikilinks]]`.
            - When attributing a claim to an explicit `sources` entry, cite it with a Markdown footnote `[^id]` matching `sources[].id` and define `[^id]: <title or resource>` at the bottom instead of a generic citations list.

            Strict factual lock:
            - Preserve only facts, definitions, and relationships present in the dictation.
            - Return only the raw OKF v0.3 Markdown document starting with `---`.
            """
        }
    }

    func matchesWorkflowName(_ candidate: String) -> Bool {
        let normalized = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return false }
        return knownNames.contains { $0.caseInsensitiveCompare(normalized) == .orderedSame }
    }

    /// Builds a clean `WorkflowBehavior` using only the standard `"instruction"` setting key
    /// so no unknown metadata keys are forwarded to the LLM prompt.
    func makeBehavior() -> WorkflowBehavior {
        WorkflowBehavior(
            settings: ["instruction": instruction],
            temperatureModeRaw: PluginLLMTemperatureMode.custom.rawValue,
            temperatureValue: defaultTemperatureValue
        )
    }

    func makeOutput() -> WorkflowOutput {
        WorkflowOutput(format: defaultOutputFormat)
    }

    func toWritingAsset(updatedAt: Date? = nil) -> KoeKakuWritingAsset {
        KoeKakuWritingAsset(
            id: id,
            kind: .template,
            name: canonicalEnglishName,
            description: canonicalEnglishDescription,
            icon: systemImage,
            outputFormat: defaultOutputFormat,
            temperature: defaultTemperatureValue,
            updatedAt: updatedAt,
            body: instruction
        )
    }
}

/// Asset categories supported by Koe-Kaku's portable Markdown + YAML frontmatter sync contract.
enum KoeKakuWritingAssetKind: String, CaseIterable, Codable, Sendable {
    case template
    case prompt
    case skill
}

/// Portable, human-readable Markdown + YAML frontmatter representation of a template, prompt,
/// or skill file ready for two-way GitHub and Google Drive sync (Issue #4).
struct KoeKakuWritingAsset: Equatable, Identifiable, Sendable {
    var id: String
    var kind: KoeKakuWritingAssetKind
    var name: String
    var description: String
    var icon: String?
    var outputFormat: String?
    var temperature: Double?
    var updatedAt: Date?
    var body: String

    init(
        id: String,
        kind: KoeKakuWritingAssetKind,
        name: String,
        description: String = "",
        icon: String? = nil,
        outputFormat: String? = nil,
        temperature: Double? = nil,
        updatedAt: Date? = nil,
        body: String
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.description = description
        self.icon = icon
        self.outputFormat = outputFormat
        self.temperature = temperature
        self.updatedAt = updatedAt
        self.body = body
    }

    init(
        workflow: Workflow,
        kind: KoeKakuWritingAssetKind = .template,
        id: String? = nil,
        description: String = "",
        icon: String? = nil
    ) {
        let behavior = workflow.behavior
        let instruction = behavior.settings["instruction"]
            ?? behavior.settings["goal"]
            ?? behavior.settings["prompt"]
            ?? behavior.fineTuning

        self.id = id ?? workflow.id.uuidString.lowercased()
        self.kind = kind
        self.name = workflow.name
        self.description = description
        self.icon = icon ?? workflow.template.definition.systemImage
        self.outputFormat = workflow.output.format
        self.temperature = behavior.temperatureMode == .custom ? behavior.temperatureValue : nil
        self.updatedAt = workflow.updatedAt
        self.body = instruction
    }

    func makeWorkflowBehavior() -> WorkflowBehavior {
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return WorkflowBehavior(
            settings: trimmedBody.isEmpty ? [:] : ["instruction": trimmedBody],
            temperatureModeRaw: temperature != nil ? PluginLLMTemperatureMode.custom.rawValue : nil,
            temperatureValue: temperature
        )
    }

    func makeWorkflowOutput() -> WorkflowOutput {
        let trimmedFormat = outputFormat?.trimmingCharacters(in: .whitespacesAndNewlines)
        return WorkflowOutput(
            format: trimmedFormat?.isEmpty == false ? trimmedFormat : nil
        )
    }
}

/// Encodes and decodes `KoeKakuWritingAsset` files as Markdown with YAML 1.2 frontmatter.
enum KoeKakuWritingAssetCodec {
    enum CodecError: Error, Equatable {
        case missingFrontmatter
        case invalidFrontmatter(String)
        case missingRequiredField(String)
        case invalidFieldValue(String)
    }

    static func encode(_ asset: KoeKakuWritingAsset) -> String {
        var lines: [String] = ["---"]
        lines.append("id: \(formatYAMLScalar(asset.id))")
        lines.append("kind: \(formatYAMLScalar(asset.kind.rawValue))")
        lines.append("name: \(formatYAMLScalar(asset.name))")
        if !asset.description.isEmpty {
            lines.append("description: \(formatYAMLScalar(asset.description))")
        }
        if let icon = asset.icon?.trimmingCharacters(in: .whitespacesAndNewlines), !icon.isEmpty {
            lines.append("icon: \(formatYAMLScalar(icon))")
        }
        if let outputFormat = asset.outputFormat?.trimmingCharacters(in: .whitespacesAndNewlines), !outputFormat.isEmpty {
            lines.append("output_format: \(formatYAMLScalar(outputFormat))")
        }
        if let temperature = asset.temperature, temperature.isFinite {
            lines.append("temperature: \(formatTemperature(temperature))")
        }
        if let updatedAt = asset.updatedAt {
            lines.append("updated_at: \(formatYAMLScalar(formatISO8601(updatedAt)))")
        }
        lines.append("---")

        let normalizedBody = normalizeLineEndings(asset.body).trimmingCharacters(in: .newlines)
        if normalizedBody.isEmpty {
            return lines.joined(separator: "\n") + "\n"
        }
        return lines.joined(separator: "\n") + "\n\n" + normalizedBody + "\n"
    }

    static func decode(_ markdown: String) throws -> KoeKakuWritingAsset {
        let normalized = normalizeLineEndings(markdown)
        let lines = normalized.components(separatedBy: "\n")
        guard lines.first == "---" else {
            throw CodecError.missingFrontmatter
        }

        guard let closingIndex = lines.dropFirst().firstIndex(of: "---") else {
            throw CodecError.missingFrontmatter
        }

        var fields: [String: String] = [:]
        for lineIndex in 1..<closingIndex {
            let rawLine = lines[lineIndex]
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") {
                continue
            }
            guard let colonIndex = rawLine.firstIndex(of: ":") else {
                throw CodecError.invalidFrontmatter("Line \(lineIndex + 1) is not a key: value mapping")
            }
            let key = String(rawLine[..<colonIndex]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else {
                throw CodecError.invalidFrontmatter("Empty key at line \(lineIndex + 1)")
            }
            guard fields[key] == nil else {
                throw CodecError.invalidFrontmatter("Duplicate key '\(key)'")
            }
            let rawValue = String(rawLine[rawLine.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)
            fields[key] = try parseYAMLScalar(rawValue)
        }

        guard let id = fields["id"], !id.isEmpty else {
            throw CodecError.missingRequiredField("id")
        }
        guard let kindRaw = fields["kind"], !kindRaw.isEmpty else {
            throw CodecError.missingRequiredField("kind")
        }
        guard let kind = KoeKakuWritingAssetKind(rawValue: kindRaw) else {
            throw CodecError.invalidFieldValue("kind")
        }
        guard let name = fields["name"], !name.isEmpty else {
            throw CodecError.missingRequiredField("name")
        }

        let temperature: Double?
        if let rawTemp = fields["temperature"], !rawTemp.isEmpty {
            guard let parsedTemp = Double(rawTemp), parsedTemp.isFinite else {
                throw CodecError.invalidFieldValue("temperature")
            }
            temperature = parsedTemp
        } else {
            temperature = nil
        }

        let updatedAt: Date?
        if let rawDate = fields["updated_at"], !rawDate.isEmpty {
            guard let parsedDate = parseISO8601(rawDate) else {
                throw CodecError.invalidFieldValue("updated_at")
            }
            updatedAt = parsedDate
        } else {
            updatedAt = nil
        }

        var bodySlice = Array(lines[(closingIndex + 1)...])
        while bodySlice.first == "" {
            bodySlice.removeFirst()
        }
        while bodySlice.last == "" {
            bodySlice.removeLast()
        }
        let body = bodySlice.joined(separator: "\n")

        return KoeKakuWritingAsset(
            id: id,
            kind: kind,
            name: name,
            description: fields["description"] ?? "",
            icon: fields["icon"].flatMap { $0.isEmpty ? nil : $0 },
            outputFormat: fields["output_format"].flatMap { $0.isEmpty ? nil : $0 },
            temperature: temperature,
            updatedAt: updatedAt,
            body: body
        )
    }

    private static func normalizeLineEndings(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private static func formatTemperature(_ value: Double) -> String {
        let formatted = String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), value)
        var trimmed = formatted
        while trimmed.contains(".") && trimmed.hasSuffix("0") {
            trimmed.removeLast()
        }
        if trimmed.hasSuffix(".") {
            trimmed.append("0")
        }
        return trimmed
    }

    private static func formatISO8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }

    private static func parseISO8601(_ value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: value)
    }

    private static let yamlSpecialScalars: Set<Unicode.Scalar> = Set(": #\"'\n\r\t{}[]&*!|>-?%@`,".unicodeScalars)

    private static func formatYAMLScalar(_ value: String) -> String {
        let needsQuoting = value.isEmpty
            || value.first?.isWhitespace == true
            || value.last?.isWhitespace == true
            || value.unicodeScalars.contains(where: { scalar in
                yamlSpecialScalars.contains(scalar) || scalar.value < 0x20 || scalar.value == 0x7F
            })
            || isYAMLReservedOrNumeric(value)

        guard needsQuoting else {
            return value
        }

        var escaped = ""
        escaped.reserveCapacity(value.unicodeScalars.count + 2)
        escaped.append("\"")
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\\": escaped.append("\\\\")
            case "\"": escaped.append("\\\"")
            case "\n": escaped.append("\\n")
            case "\r": escaped.append("\\r")
            case "\t": escaped.append("\\t")
            default: escaped.unicodeScalars.append(scalar)
            }
        }
        escaped.append("\"")
        return escaped
    }

    private static func isYAMLReservedOrNumeric(_ value: String) -> Bool {
        let lowered = value.lowercased()
        if ["true", "false", "null", "~", "yes", "no", "on", "off"].contains(lowered) {
            return true
        }
        return Double(value) != nil
    }

    private static func parseYAMLScalar(_ raw: String) throws -> String {
        guard !raw.isEmpty else { return "" }

        if raw.hasPrefix("\"") {
            guard raw.count >= 2, raw.hasSuffix("\"") else {
                throw CodecError.invalidFrontmatter("Unterminated double-quoted string")
            }
            let scalars = raw.dropFirst().dropLast().unicodeScalars
            var result = ""
            var index = scalars.startIndex
            while index < scalars.endIndex {
                let scalar = scalars[index]
                if scalar == "\\" {
                    let next = scalars.index(after: index)
                    guard next < scalars.endIndex else {
                        throw CodecError.invalidFrontmatter("Trailing escape in double-quoted string")
                    }
                    switch scalars[next] {
                    case "\\": result.unicodeScalars.append("\\")
                    case "\"": result.unicodeScalars.append("\"")
                    case "n": result.unicodeScalars.append("\n")
                    case "r": result.unicodeScalars.append("\r")
                    case "t": result.unicodeScalars.append("\t")
                    default: result.unicodeScalars.append(scalars[next])
                    }
                    index = scalars.index(after: next)
                } else {
                    result.unicodeScalars.append(scalar)
                    index = scalars.index(after: index)
                }
            }
            return result
        }

        if raw.hasPrefix("'") {
            guard raw.count >= 2, raw.hasSuffix("'") else {
                throw CodecError.invalidFrontmatter("Unterminated single-quoted string")
            }
            let inner = raw.dropFirst().dropLast()
            return String(inner).replacingOccurrences(of: "''", with: "'")
        }

        return raw
    }
}

/// Seeding and restore lifecycle helpers for Koe-Kaku's built-in writing templates.
enum KoeKakuWritingTemplates {
    static let all: [KoeKakuWritingTemplate] = KoeKakuWritingTemplate.allCases

    /// Seeds the 4 built-in writing templates once on first app launch.
    /// Does not resurrect deleted templates on subsequent launches.
    @MainActor
    @discardableResult
    static func seedDefaultWorkflowsIfNeeded(
        into workflowService: WorkflowService,
        userDefaults: UserDefaults = .standard
    ) -> [Workflow] {
        guard !userDefaults.bool(forKey: UserDefaultsKeys.koeKakuDefaultWritingTemplatesSeeded) else {
            return []
        }

        let created = restoreMissingDefaultWorkflows(into: workflowService)
        userDefaults.set(true, forKey: UserDefaultsKeys.koeKakuDefaultWritingTemplatesSeeded)
        return created
    }

    /// Returns built-in templates that do not currently exist in `workflows` (matched case-insensitively).
    @MainActor
    static func missingDefaultTemplates(in workflows: [Workflow]) -> [KoeKakuWritingTemplate] {
        all.filter { template in
            !workflows.contains { template.matchesWorkflowName($0.name) }
        }
    }

    /// Restores any missing default templates as enabled manual `.custom` workflows without duplicating existing ones.
    @MainActor
    @discardableResult
    static func restoreMissingDefaultWorkflows(into workflowService: WorkflowService) -> [Workflow] {
        let missing = missingDefaultTemplates(in: workflowService.workflows)
        var created: [Workflow] = []
        created.reserveCapacity(missing.count)

        for template in missing {
            if let workflow = workflowService.addWorkflow(
                name: template.name,
                template: .custom,
                trigger: .manual(),
                behavior: template.makeBehavior(),
                output: template.makeOutput(),
                isEnabled: true
            ) {
                created.append(workflow)
            }
        }
        return created
    }
}
