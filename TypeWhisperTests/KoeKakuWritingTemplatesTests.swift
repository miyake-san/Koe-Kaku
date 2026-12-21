import AppKit
import TypeWhisperPluginSDK
import XCTest
@testable import TypeWhisper

@MainActor
final class KoeKakuWritingTemplatesTests: XCTestCase {
    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "KoeKakuWritingTemplatesTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    func testCatalogContainsAllFourDistinctTemplatesWithHolisticManualWorkflows() {
        let templates = KoeKakuWritingTemplates.all
        XCTAssertEqual(templates, [.improvedEmail, .authorPost, .codingAgentPrompt, .okfAtomicNote])
        XCTAssertEqual(Set(templates.map(\.id)).count, 4)
        XCTAssertEqual(Set(templates.map(\.canonicalEnglishName)).count, 4)
        XCTAssertEqual(Set(templates.map(\.name)).count, 4)

        for template in templates {
            let behavior = template.makeBehavior()
            XCTAssertEqual(Array(behavior.settings.keys), ["instruction"])
            XCTAssertEqual(behavior.temperatureMode, .custom)
            XCTAssertEqual(behavior.temperatureValue, template.defaultTemperatureValue)

            let workflow = Workflow(
                name: template.name,
                isEnabled: true,
                template: .custom,
                trigger: .manual(),
                behavior: behavior,
                output: template.makeOutput()
            )

            XCTAssertFalse(workflow.template.allowsSegmentedPostProcessing)
            XCTAssertFalse(workflow.supportsSegmentedPostProcessing)
            XCTAssertTrue(workflow.isManuallyRunnable)

            let prompt = workflow.systemPrompt()
            XCTAssertNotNil(prompt)
            XCTAssertFalse(prompt?.contains("Additional workflow settings:") ?? true)
        }
    }

    func testPromptContractsEnforceFactualLockAntiSlopAndOKFv03Rules() {
        for template in KoeKakuWritingTemplates.all {
            let instruction = template.instruction
            XCTAssertTrue(
                instruction.localizedCaseInsensitiveContains("same language as the dictation"),
                "\(template.id) must preserve dictation language"
            )
            XCTAssertTrue(
                instruction.localizedCaseInsensitiveContains("Strict factual lock"),
                "\(template.id) must include factual lock"
            )
        }

        let emailInstruction = KoeKakuWritingTemplate.improvedEmail.instruction
        XCTAssertTrue(emailInstruction.localizedCaseInsensitiveContains("clear ask"))
        XCTAssertTrue(emailInstruction.localizedCaseInsensitiveContains("zero bureaucratic fluff"))

        let postInstruction = KoeKakuWritingTemplate.authorPost.instruction
        XCTAssertTrue(postInstruction.localizedCaseInsensitiveContains("pragmatic practitioner"))
        XCTAssertTrue(postInstruction.localizedCaseInsensitiveContains("delve into"))
        XCTAssertTrue(postInstruction.localizedCaseInsensitiveContains("Anti-slop"))

        let codingInstruction = KoeKakuWritingTemplate.codingAgentPrompt.instruction
        XCTAssertTrue(codingInstruction.contains("## Objective"))
        XCTAssertTrue(codingInstruction.contains("## Context"))
        XCTAssertTrue(codingInstruction.contains("## Constraints"))
        XCTAssertTrue(codingInstruction.contains("## Acceptance Criteria"))
        XCTAssertTrue(codingInstruction.contains("## Open Questions"))

        let okfInstruction = KoeKakuWritingTemplate.okfAtomicNote.instruction
        XCTAssertTrue(okfInstruction.contains("OKF"))
        XCTAssertTrue(okfInstruction.contains("v0.3"))
        XCTAssertTrue(okfInstruction.contains("`type`"))
        XCTAssertTrue(okfInstruction.contains("`draft`"))
        XCTAssertTrue(okfInstruction.contains("[[wikilinks]]"))
        XCTAssertTrue(okfInstruction.contains("[^id]"))
        XCTAssertTrue(okfInstruction.localizedCaseInsensitiveContains("Never wrap the output in outer Markdown code fences"))
        XCTAssertTrue(okfInstruction.localizedCaseInsensitiveContains("Never fabricate `sources`"))
    }

    func testSeedDefaultWorkflowsSeedsOnceAndDoesNotResurrectDeletedTemplates() throws {
        let appSupportDirectory = try TestSupport.makeTemporaryDirectory(prefix: "KoeKakuSeedTests")
        defer { TestSupport.remove(appSupportDirectory) }
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = WorkflowService(appSupportDirectory: appSupportDirectory, userDefaults: defaults)
        XCTAssertTrue(service.workflows.isEmpty)

        let seeded = KoeKakuWritingTemplates.seedDefaultWorkflowsIfNeeded(into: service, userDefaults: defaults)
        XCTAssertEqual(seeded.count, 4)
        XCTAssertEqual(service.workflows.count, 4)
        XCTAssertTrue(service.workflows.allSatisfy { $0.isEnabled && $0.template == .custom && $0.trigger == .manual() })
        XCTAssertTrue(KoeKakuWritingTemplates.missingDefaultTemplates(in: service.workflows).isEmpty)

        // Second launch is a no-op
        let secondRun = KoeKakuWritingTemplates.seedDefaultWorkflowsIfNeeded(into: service, userDefaults: defaults)
        XCTAssertTrue(secondRun.isEmpty)
        XCTAssertEqual(service.workflows.count, 4)

        // Delete one template and simulate relaunch — must not resurrect automatically
        let deleted = try XCTUnwrap(service.workflows.first)
        service.deleteWorkflow(deleted)
        XCTAssertEqual(service.workflows.count, 3)

        let reloaded = WorkflowService(appSupportDirectory: appSupportDirectory, userDefaults: defaults)
        let afterRelaunch = KoeKakuWritingTemplates.seedDefaultWorkflowsIfNeeded(into: reloaded, userDefaults: defaults)
        XCTAssertTrue(afterRelaunch.isEmpty)
        XCTAssertEqual(reloaded.workflows.count, 3)
        XCTAssertEqual(KoeKakuWritingTemplates.missingDefaultTemplates(in: reloaded.workflows).count, 1)
    }

    func testSeedSkipsExistingCaseInsensitiveNameAndRestoreOnlyAddsMissing() throws {
        let appSupportDirectory = try TestSupport.makeTemporaryDirectory(prefix: "KoeKakuRestoreTests")
        defer { TestSupport.remove(appSupportDirectory) }
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = WorkflowService(appSupportDirectory: appSupportDirectory, userDefaults: defaults)
        service.addWorkflow(
            name: KoeKakuWritingTemplate.improvedEmail.canonicalEnglishName.lowercased(),
            template: .custom,
            trigger: .manual(),
            behavior: WorkflowBehavior(settings: ["instruction": "Custom user email instruction"])
        )

        let seeded = KoeKakuWritingTemplates.seedDefaultWorkflowsIfNeeded(into: service, userDefaults: defaults)
        XCTAssertEqual(seeded.count, 3)
        XCTAssertEqual(service.workflows.count, 4)

        // Delete two templates and restore only those two
        let okfWorkflow = try XCTUnwrap(service.workflows.first { KoeKakuWritingTemplate.okfAtomicNote.matchesWorkflowName($0.name) })
        let codingWorkflow = try XCTUnwrap(service.workflows.first { KoeKakuWritingTemplate.codingAgentPrompt.matchesWorkflowName($0.name) })
        service.deleteWorkflow(okfWorkflow)
        service.deleteWorkflow(codingWorkflow)
        XCTAssertEqual(service.workflows.count, 2)
        XCTAssertEqual(
            KoeKakuWritingTemplates.missingDefaultTemplates(in: service.workflows),
            [.codingAgentPrompt, .okfAtomicNote]
        )

        let restored = KoeKakuWritingTemplates.restoreMissingDefaultWorkflows(into: service)
        XCTAssertEqual(restored.count, 2)
        XCTAssertEqual(service.workflows.count, 4)
        XCTAssertTrue(KoeKakuWritingTemplates.missingDefaultTemplates(in: service.workflows).isEmpty)

        // Restoring again is a no-op
        XCTAssertTrue(KoeKakuWritingTemplates.restoreMissingDefaultWorkflows(into: service).isEmpty)
    }

    func testDuplicateWorkflowCopiesBehaviorGeneratesUniqueNamesInsertsAfterOriginalAndStripsHotkeys() throws {
        let appSupportDirectory = try TestSupport.makeTemporaryDirectory(prefix: "KoeKakuDuplicateTests")
        defer { TestSupport.remove(appSupportDirectory) }
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = WorkflowService(appSupportDirectory: appSupportDirectory, userDefaults: defaults)
        let hotkey = UnifiedHotkey(keyCode: 15, modifierFlags: NSEvent.ModifierFlags.command.rawValue, isFn: false)

        let hotkeyOnly = try XCTUnwrap(service.addWorkflow(
            name: "Quick Email",
            template: .custom,
            trigger: .hotkeys([hotkey], behavior: .processSelectedText),
            behavior: KoeKakuWritingTemplate.improvedEmail.makeBehavior(),
            output: WorkflowOutput(format: "plaintext", targetActionPluginId: "com.example.folder")
        ))
        let tail = try XCTUnwrap(service.addWorkflow(
            name: "Tail Workflow",
            template: .summary,
            trigger: .manual()
        ))

        let firstCopy = try XCTUnwrap(service.duplicateWorkflow(hotkeyOnly))
        XCTAssertEqual(firstCopy.name, "Quick Email Copy")
        XCTAssertEqual(firstCopy.template, .custom)
        XCTAssertEqual(firstCopy.behavior, hotkeyOnly.behavior)
        XCTAssertEqual(firstCopy.output, hotkeyOnly.output)
        XCTAssertEqual(firstCopy.trigger, .manual())
        XCTAssertEqual(service.workflows.map(\.id), [hotkeyOnly.id, firstCopy.id, tail.id])

        let secondCopy = try XCTUnwrap(service.duplicateWorkflow(hotkeyOnly))
        XCTAssertEqual(secondCopy.name, "Quick Email Copy 2")
        XCTAssertEqual(service.workflows.map(\.id), [hotkeyOnly.id, secondCopy.id, firstCopy.id, tail.id])

        // App + hotkey trigger preserves app trigger and strips hotkeys
        let appAndHotkey = try XCTUnwrap(service.addWorkflow(
            name: "Notes Post",
            template: .custom,
            trigger: WorkflowTrigger(
                kind: .app,
                appBundleIdentifiers: ["com.apple.Notes"],
                websitePatterns: ["substack.com"],
                hotkeys: [hotkey]
            ),
            behavior: KoeKakuWritingTemplate.authorPost.makeBehavior()
        ))
        let appCopy = try XCTUnwrap(service.duplicateWorkflow(appAndHotkey))
        XCTAssertEqual(appCopy.trigger?.kind, .app)
        XCTAssertEqual(appCopy.trigger?.appBundleIdentifiers, ["com.apple.Notes"])
        XCTAssertEqual(appCopy.trigger?.websitePatterns, ["substack.com"])
        XCTAssertEqual(appCopy.trigger?.hotkeys, [])

        // Website + hotkey trigger preserves website trigger and strips hotkeys
        let websiteAndHotkey = try XCTUnwrap(service.addWorkflow(
            name: "Web Prompt",
            template: .custom,
            trigger: WorkflowTrigger(
                kind: .website,
                websitePatterns: ["github.com"],
                hotkeys: [hotkey]
            ),
            behavior: KoeKakuWritingTemplate.codingAgentPrompt.makeBehavior()
        ))
        let webCopy = try XCTUnwrap(service.duplicateWorkflow(websiteAndHotkey))
        XCTAssertEqual(webCopy.trigger?.kind, .website)
        XCTAssertEqual(webCopy.trigger?.websitePatterns, ["github.com"])
        XCTAssertEqual(webCopy.trigger?.hotkeys, [])

        // Global trigger preserves exclusions
        let globalWorkflow = try XCTUnwrap(service.addWorkflow(
            name: "Always Clean",
            template: .cleanedText,
            trigger: .global(excludingApps: ["com.apple.Terminal"], websites: ["example.com"])
        ))
        let globalCopy = try XCTUnwrap(service.duplicateWorkflow(globalWorkflow))
        XCTAssertEqual(
            globalCopy.trigger,
            .global(excludingApps: ["com.apple.Terminal"], websites: ["example.com"])
        )

        // Reload from disk to verify persistence and sort order
        let reloaded = WorkflowService(appSupportDirectory: appSupportDirectory, userDefaults: defaults)
        XCTAssertEqual(reloaded.workflows.map(\.name), service.workflows.map(\.name))
        XCTAssertEqual(reloaded.workflows.map(\.sortOrder), Array(0..<reloaded.workflows.count))
    }

    func testWorkflowDraftApplyWritingTemplatePopulatesCustomWorkflowFields() {
        var draft = WorkflowDraft(template: .dictation)
        draft.applyWritingTemplate(.okfAtomicNote)

        XCTAssertEqual(draft.template, .custom)
        XCTAssertEqual(draft.name, KoeKakuWritingTemplate.okfAtomicNote.name)
        XCTAssertEqual(draft.customInstruction, KoeKakuWritingTemplate.okfAtomicNote.instruction)
        XCTAssertEqual(draft.outputFormat, "markdown")
        XCTAssertEqual(draft.triggerMode, .manual)
        XCTAssertEqual(draft.matchingWritingTemplate, .okfAtomicNote)

        let behavior = draft.resolvedBehavior()
        XCTAssertEqual(behavior.settings["instruction"], KoeKakuWritingTemplate.okfAtomicNote.instruction)
        XCTAssertEqual(behavior.temperatureMode, .custom)
        XCTAssertEqual(behavior.temperatureValue, KoeKakuWritingTemplate.okfAtomicNote.defaultTemperatureValue)
        XCTAssertEqual(draft.resolvedOutput().format, "markdown")
        XCTAssertEqual(draft.resolvedTrigger(), .manual())

        // Switching from a Koe-Kaku preset back to blank Custom Workflow clears preset state
        draft.selectTemplate(.custom)
        XCTAssertEqual(draft.template, .custom)
        XCTAssertEqual(draft.name, WorkflowTemplate.custom.definition.name)
        XCTAssertNil(draft.matchingWritingTemplate)
        XCTAssertEqual(draft.customInstruction, "")
        XCTAssertEqual(draft.outputFormat, "")
        let customBehavior = draft.resolvedBehavior()
        XCTAssertNil(customBehavior.temperatureModeRaw)
        XCTAssertNil(customBehavior.temperatureValue)
        XCTAssertEqual(customBehavior.temperatureMode, .inheritProviderSetting)
        XCTAssertNil(draft.resolvedOutput().format)

        // Switching from a Koe-Kaku preset to another standard template does not leak outputFormat or temperature
        draft.applyWritingTemplate(.improvedEmail)
        draft.selectTemplate(.json)
        XCTAssertEqual(draft.template, .json)
        XCTAssertEqual(draft.name, WorkflowTemplate.json.definition.name)
        XCTAssertEqual(draft.customInstruction, "")
        XCTAssertEqual(draft.outputFormat, "")
        let jsonBehavior = draft.resolvedBehavior()
        XCTAssertNil(jsonBehavior.temperatureModeRaw)
        XCTAssertNil(jsonBehavior.temperatureValue)
        XCTAssertEqual(jsonBehavior.temperatureMode, .inheritProviderSetting)
        XCTAssertNil(draft.resolvedOutput().format)

        draft.applyWritingTemplate(.authorPost)
        draft.selectTemplate(.cleanedText)
        XCTAssertEqual(draft.template, .cleanedText)
        XCTAssertEqual(draft.outputFormat, "")
        let cleanedBehavior = draft.resolvedBehavior()
        XCTAssertNil(cleanedBehavior.temperatureModeRaw)
        XCTAssertNil(cleanedBehavior.temperatureValue)
        XCTAssertEqual(cleanedBehavior.temperatureMode, .inheritProviderSetting)
        XCTAssertNil(draft.resolvedOutput().format)
    }

    func testWritingAssetCodecRoundTripsTemplatePromptAndSkillKinds() throws {
        let timestamp = Date(timeIntervalSince1970: 1_780_000_000)

        for kind in KoeKakuWritingAssetKind.allCases {
            let original = KoeKakuWritingAsset(
                id: "koe-kaku-\(kind.rawValue)-01",
                kind: kind,
                name: "Sample: \"\(kind.rawValue)\" #1",
                description: "Handles colons: quotes \"like this\" and #tags.",
                icon: "doc.richtext",
                outputFormat: "markdown",
                temperature: 0.25,
                updatedAt: timestamp,
                body: """
                # Heading

                Line one with `code` and a [link](https://example.com).

                - Bullet A
                - Bullet B
                """
            )

            let encoded = KoeKakuWritingAssetCodec.encode(original)
            XCTAssertTrue(encoded.hasPrefix("---\n"))
            XCTAssertTrue(encoded.contains("kind: \(kind.rawValue)\n"))

            let decoded = try KoeKakuWritingAssetCodec.decode(encoded)
            XCTAssertEqual(decoded, original)

            // Verify CRLF tolerance for cross-platform Git/Drive sync
            let crlfEncoded = encoded.replacingOccurrences(of: "\n", with: "\r\n")
            XCTAssertEqual(try KoeKakuWritingAssetCodec.decode(crlfEncoded), original)
        }
    }

    func testWritingAssetCodecRoundTripsCRLFScalarsAndRejectsNonFiniteTemperature() throws {
        let assetWithUnspacedCRLF = KoeKakuWritingAsset(
            id: "crlf-unspaced",
            kind: .prompt,
            name: "Line1\r\nLine2",
            description: "Safe\r\nkind: skill",
            body: "Body text"
        )
        let encodedUnspaced = KoeKakuWritingAssetCodec.encode(assetWithUnspacedCRLF)
        XCTAssertEqual(try KoeKakuWritingAssetCodec.decode(encodedUnspaced), assetWithUnspacedCRLF)

        let assetWithSpacedCRLF = KoeKakuWritingAsset(
            id: "crlf-spaced",
            kind: .template,
            name: "Line 1\r\nLine 2",
            description: "First line\r\nSecond line\twith tab",
            body: "Body text"
        )
        let encodedSpaced = KoeKakuWritingAssetCodec.encode(assetWithSpacedCRLF)
        XCTAssertEqual(try KoeKakuWritingAssetCodec.decode(encodedSpaced), assetWithSpacedCRLF)

        for nonFinite in ["nan", "inf", "-inf"] {
            XCTAssertThrowsError(try KoeKakuWritingAssetCodec.decode("""
            ---
            id: non-finite-temp
            kind: template
            name: Test
            temperature: \(nonFinite)
            ---
            Body
            """)) { error in
                XCTAssertEqual(error as? KoeKakuWritingAssetCodec.CodecError, .invalidFieldValue("temperature"))
            }
        }

        // Built-in toWritingAsset uses locale-independent English name & description
        let presetAsset = KoeKakuWritingTemplate.okfAtomicNote.toWritingAsset()
        XCTAssertEqual(presetAsset.name, KoeKakuWritingTemplate.okfAtomicNote.canonicalEnglishName)
        XCTAssertEqual(presetAsset.description, KoeKakuWritingTemplate.okfAtomicNote.canonicalEnglishDescription)
    }

    func testWritingAssetCodecConvertsBuiltInWorkflowAndRejectsMalformedInput() throws {
        let timestamp = Date(timeIntervalSince1970: 1_781_234_567)
        let workflow = Workflow(
            name: KoeKakuWritingTemplate.codingAgentPrompt.canonicalEnglishName,
            template: .custom,
            trigger: .manual(),
            behavior: KoeKakuWritingTemplate.codingAgentPrompt.makeBehavior(),
            output: KoeKakuWritingTemplate.codingAgentPrompt.makeOutput(),
            createdAt: timestamp,
            updatedAt: timestamp
        )

        let asset = KoeKakuWritingAsset(
            workflow: workflow,
            kind: .template,
            id: KoeKakuWritingTemplate.codingAgentPrompt.id,
            description: "Coding agent prompt template",
            icon: KoeKakuWritingTemplate.codingAgentPrompt.systemImage
        )
        let encoded = KoeKakuWritingAssetCodec.encode(asset)
        let decoded = try KoeKakuWritingAssetCodec.decode(encoded)

        XCTAssertEqual(decoded.makeWorkflowBehavior(), workflow.behavior)
        XCTAssertEqual(decoded.makeWorkflowOutput(), workflow.output)

        XCTAssertThrowsError(try KoeKakuWritingAssetCodec.decode("No frontmatter here")) { error in
            XCTAssertEqual(error as? KoeKakuWritingAssetCodec.CodecError, .missingFrontmatter)
        }
        XCTAssertThrowsError(try KoeKakuWritingAssetCodec.decode("""
        ---
        id: test
        kind: unknown
        name: Test
        ---
        Body
        """)) { error in
            XCTAssertEqual(error as? KoeKakuWritingAssetCodec.CodecError, .invalidFieldValue("kind"))
        }
        XCTAssertThrowsError(try KoeKakuWritingAssetCodec.decode("""
        ---
        id: test
        id: duplicate
        kind: prompt
        name: Test
        ---
        Body
        """)) { error in
            guard case .invalidFrontmatter = error as? KoeKakuWritingAssetCodec.CodecError else {
                return XCTFail("Expected invalidFrontmatter, got \(error)")
            }
        }
    }
}
