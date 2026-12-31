import Foundation
import TypeWhisperPluginSDK

/// What the Workflow editor knows about the Folder Export plugin. The plugin ships separately
/// and may be missing or disabled, so nothing here preselects it: the editor only points users
/// to it when it is loaded.
enum KoeKakuFolderExport {
    /// The same literals as `FolderExportPlugin.markdownActionId` and `.okfActionId`. Saved
    /// Workflows store them in `targetActionPluginId`, so they must never change; the plugin's own
    /// tests pin them from the other side.
    static let markdownActionId = "folder-export-save-markdown"
    static let okfActionId = "folder-export-save-okf"

    /// In the order the editor prefers to suggest them: plain Markdown first.
    static let actionIds: [String] = [markdownActionId, okfActionId]

    /// The preferred export action among the loaded action plugins, or nil when the plugin is
    /// missing or disabled.
    static func firstAvailable(in plugins: [ActionPlugin]) -> ActionPlugin? {
        for actionId in actionIds {
            if let plugin = plugins.first(where: { $0.actionId == actionId }) {
                return plugin
            }
        }
        return nil
    }
}
