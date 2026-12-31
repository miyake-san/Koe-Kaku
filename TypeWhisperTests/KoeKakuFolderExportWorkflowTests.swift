import AppKit
import TypeWhisperPluginSDK
import XCTest
@testable import TypeWhisper

/// The integration of the writing templates (#1) with the Folder Export action (#2) in Workflows.
/// Nothing here changes how a Workflow runs: a template workflow is a `.custom` workflow, the
/// export is an ordinary Action Target, and these tests pin that the two stay wired together.
@MainActor
final class KoeKakuFolderExportWorkflowTests: XCTestCase {
    private final class StubActionPlugin: NSObject, ActionPlugin, @unchecked Sendable {
        static let pluginId = "com.koekaku.tests.stub-action"
        static let pluginName = "Stub Action"

        let actionName: String
        let actionId: String
        let actionIcon = "folder"

        required override init() {
            actionName = "Stub"
            actionId = "stub"
            super.init()
        }

        init(name: String, id: String) {
            actionName = name
            actionId = id
            super.init()
        }

        func activate(host: HostServices) {}
        func deactivate() {}

        func execute(input: String, context: ActionContext) async throws -> ActionResult {
            ActionResult(success: true, message: input)
        }
    }

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "KoeKakuFolderExportWorkflowTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    // MARK: - Helper

    func testActionIdsAreTheLiteralsTheExportPluginStoresInWorkflows() {
        // `FolderExportPluginTests.testActionIdsMatchTheLiteralsTheHostStoresInWorkflows` pins the
        // same strings on the plugin side. A saved Workflow keeps them in `targetActionPluginId`.
        XCTAssertEqual(KoeKakuFolderExport.markdownActionId, "folder-export-save-markdown")
        XCTAssertEqual(KoeKakuFolderExport.okfActionId, "folder-export-save-okf")
        XCTAssertEqual(KoeKakuFolderExport.actionIds, ["folder-export-save-markdown", "folder-export-save-okf"])
    }

    func testFirstAvailablePrefersPlainMarkdownThenOKFAndIsNilWithoutThePlugin() {
        let markdown = StubActionPlugin(name: "Save to Folder", id: KoeKakuFolderExport.markdownActionId)
        let okf = StubActionPlugin(name: "Save as OKF Note", id: KoeKakuFolderExport.okfActionId)
        let other = StubActionPlugin(name: "Other", id: "com.example.other")

        XCTAssertTrue(KoeKakuFolderExport.firstAvailable(in: [other, okf, markdown]) === markdown)
        XCTAssertTrue(KoeKakuFolderExport.firstAvailable(in: [other, okf]) === okf)
        XCTAssertNil(KoeKakuFolderExport.firstAvailable(in: [other]))
        XCTAssertNil(KoeKakuFolderExport.firstAvailable(in: []))
    }

    // MARK: - Draft wiring

    func testStarterCardsNeverPreselectTheExportTarget() {
        for preset in KoeKakuWritingTemplates.all {
            var draft = WorkflowDraft(template: .dictation)
            draft.applyWritingTemplate(preset)

            XCTAssertNil(draft.targetActionPluginId, "\(preset.rawValue) preselects a target")
            XCTAssertNil(draft.resolvedOutput().targetActionPluginId, "\(preset.rawValue) saves a target")
        }
    }

    func testSeededTemplateWorkflowsHaveNoActionTarget() throws {
        let appSupportDirectory = try TestSupport.makeTemporaryDirectory(prefix: "KoeKakuFolderExportSeed")
        defer { TestSupport.remove(appSupportDirectory) }
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = WorkflowService(appSupportDirectory: appSupportDirectory, userDefaults: defaults)
        let seeded = KoeKakuWritingTemplates.seedDefaultWorkflowsIfNeeded(into: service, userDefaults: defaults)

        XCTAssertFalse(seeded.isEmpty)
        // A seeded target would show "Unavailable Action Target" for everyone without the plugin.
        XCTAssertTrue(service.workflows.allSatisfy { $0.output.targetActionPluginId == nil })
    }

    func testExportTargetChosenAfterATemplateCardSurvivesApplyingAnotherCard() {
        var draft = WorkflowDraft(template: .custom)
        draft.applyWritingTemplate(.okfAtomicNote)
        draft.targetActionPluginId = KoeKakuFolderExport.markdownActionId

        XCTAssertEqual(draft.resolvedOutput().targetActionPluginId, KoeKakuFolderExport.markdownActionId)
        XCTAssertEqual(draft.matchingWritingTemplate, .okfAtomicNote)

        draft.applyWritingTemplate(.improvedEmail)

        XCTAssertEqual(draft.matchingWritingTemplate, .improvedEmail)
        XCTAssertEqual(
            draft.resolvedOutput().targetActionPluginId,
            KoeKakuFolderExport.markdownActionId,
            "applying a template card must not reset the Action Target"
        )
    }

    func testExportTargetIsKeptWhenThePluginIsNotLoaded() {
        // The draft never consults the loaded plugins, so a workflow saved while the plugin was
        // disabled keeps its target and shows the existing "Unavailable Action Target" state.
        let workflow = Workflow(
            name: "Atomic Note",
            template: .custom,
            trigger: .manual(),
            output: WorkflowOutput(targetActionPluginId: KoeKakuFolderExport.okfActionId)
        )

        var draft = WorkflowDraft(workflow)
        XCTAssertEqual(draft.targetActionPluginId, KoeKakuFolderExport.okfActionId)
        XCTAssertEqual(draft.resolvedOutput().targetActionPluginId, KoeKakuFolderExport.okfActionId)

        draft.applyWritingTemplate(.codingAgentPrompt)
        XCTAssertEqual(draft.resolvedOutput().targetActionPluginId, KoeKakuFolderExport.okfActionId)
    }

    // MARK: - Triggers

    private struct TriggerCase {
        let label: String
        let configure: (inout WorkflowDraft) -> Void
        let expectedKind: WorkflowTriggerKind
        let expectedBehavior: WorkflowHotkeyBehavior?
    }

    private var triggerCases: [TriggerCase] {
        let hotkey = UnifiedHotkey(keyCode: 17, modifierFlags: 0, isFn: false)
        return [
            TriggerCase(label: "app", configure: {
                $0.triggerMode = .automatic
                $0.isAppTriggerEnabled = true
                $0.appBundleIdentifiers = ["com.apple.Notes"]
            }, expectedKind: .app, expectedBehavior: nil),
            TriggerCase(label: "website", configure: {
                $0.triggerMode = .automatic
                $0.isWebsiteTriggerEnabled = true
                $0.websitePatterns = ["github.com"]
            }, expectedKind: .website, expectedBehavior: nil),
            TriggerCase(label: "hotkey start dictation", configure: {
                $0.triggerMode = .automatic
                $0.isHotkeyTriggerEnabled = true
                $0.hotkeys = [hotkey]
                $0.hotkeyBehavior = .startDictation
            }, expectedKind: .hotkey, expectedBehavior: .startDictation),
            TriggerCase(label: "hotkey process selected text", configure: {
                $0.triggerMode = .automatic
                $0.isHotkeyTriggerEnabled = true
                $0.hotkeys = [hotkey]
                $0.hotkeyBehavior = .processSelectedText
            }, expectedKind: .hotkey, expectedBehavior: .processSelectedText),
        ]
    }

    func testTemplateWorkflowKeepsItsExportTargetAndTriggerAfterReload() throws {
        for triggerCase in triggerCases {
            let appSupportDirectory = try TestSupport.makeTemporaryDirectory(prefix: "KoeKakuFolderExportTrigger")
            defer { TestSupport.remove(appSupportDirectory) }

            var draft = WorkflowDraft(template: .custom)
            draft.applyWritingTemplate(.okfAtomicNote)
            draft.targetActionPluginId = KoeKakuFolderExport.markdownActionId
            triggerCase.configure(&draft)
            let trigger = try XCTUnwrap(draft.resolvedTrigger(), triggerCase.label)

            let service = WorkflowService(appSupportDirectory: appSupportDirectory)
            let created = try XCTUnwrap(service.addWorkflow(
                name: draft.resolvedName,
                template: draft.template,
                trigger: trigger,
                behavior: draft.resolvedBehavior(),
                output: draft.resolvedOutput()
            ), triggerCase.label)

            let reloaded = WorkflowService(appSupportDirectory: appSupportDirectory)
            let workflow = try XCTUnwrap(reloaded.workflow(id: created.id), triggerCase.label)

            XCTAssertEqual(workflow.template, .custom, triggerCase.label)
            XCTAssertEqual(workflow.output.targetActionPluginId, KoeKakuFolderExport.markdownActionId, triggerCase.label)
            XCTAssertEqual(workflow.output.format, "markdown", triggerCase.label)
            XCTAssertEqual(workflow.trigger?.kind, triggerCase.expectedKind, triggerCase.label)
            XCTAssertEqual(workflow.trigger, trigger, triggerCase.label)
            if let expectedBehavior = triggerCase.expectedBehavior {
                XCTAssertEqual(workflow.trigger?.hotkeyBehavior, expectedBehavior, triggerCase.label)
            }
            XCTAssertEqual(
                workflow.behavior.settings["instruction"],
                KoeKakuWritingTemplate.okfAtomicNote.instruction,
                "\(triggerCase.label): the template prompt is copied into the workflow"
            )
            XCTAssertTrue(workflow.isManuallyRunnable, triggerCase.label)
        }
    }

    func testAppAndWebsiteTriggersSelectTheTemplateWorkflowThatExports() throws {
        let appSupportDirectory = try TestSupport.makeTemporaryDirectory(prefix: "KoeKakuFolderExportMatch")
        defer { TestSupport.remove(appSupportDirectory) }
        let service = WorkflowService(appSupportDirectory: appSupportDirectory)

        func addTemplateWorkflow(_ preset: KoeKakuWritingTemplate, trigger: WorkflowTrigger) throws -> Workflow {
            var draft = WorkflowDraft(template: .custom)
            draft.applyWritingTemplate(preset)
            draft.targetActionPluginId = KoeKakuFolderExport.okfActionId
            return try XCTUnwrap(service.addWorkflow(
                name: draft.resolvedName,
                template: draft.template,
                trigger: trigger,
                behavior: draft.resolvedBehavior(),
                output: draft.resolvedOutput()
            ))
        }

        let notes = try addTemplateWorkflow(.okfAtomicNote, trigger: .app("com.apple.Notes"))
        let site = try addTemplateWorkflow(.authorPost, trigger: .website("substack.com"))

        let reloaded = WorkflowService(appSupportDirectory: appSupportDirectory)

        let appMatch = try XCTUnwrap(reloaded.matchWorkflow(bundleIdentifier: "com.apple.Notes"))
        XCTAssertEqual(appMatch.workflow.id, notes.id)
        XCTAssertEqual(appMatch.workflow.output.targetActionPluginId, KoeKakuFolderExport.okfActionId)

        let websiteMatch = try XCTUnwrap(reloaded.matchWorkflow(
            bundleIdentifier: "com.apple.Safari",
            url: "https://substack.com/home"
        ))
        XCTAssertEqual(websiteMatch.workflow.id, site.id)
        XCTAssertEqual(websiteMatch.workflow.output.targetActionPluginId, KoeKakuFolderExport.okfActionId)

        XCTAssertNil(reloaded.matchWorkflow(bundleIdentifier: "com.example.unrelated"))
    }
}
