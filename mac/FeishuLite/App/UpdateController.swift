import AppKit
import Sparkle
import Combine

/// App 层拥有 Sparkle；Core 保持与 UI、更新框架无关。
@MainActor
final class UpdateController: NSObject, ObservableObject, SPUUpdaterDelegate {
    private(set) var controller: SPUStandardUpdaterController!

    @Published private(set) var canCheckForUpdates = false

    init(disabled: Bool = false) {
        super.init()
        controller = SPUStandardUpdaterController(
            startingUpdater: !disabled,
            updaterDelegate: self,
            userDriverDelegate: nil
        )
        if !disabled {
            controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheckForUpdates)
        }
    }

    func checkForUpdates() { controller.checkForUpdates(nil) }

    #if DEBUG
    // 即使用户偏好曾在正式版启用自动检查，Debug 也只接受手动检查。
    // 不改 Sparkle 的持久偏好，避免影响同 bundle ID 的正式版。
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        guard updateCheck == .updates else {
            throw NSError(
                domain: "com.reorx.FeishuLite.updater", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Debug 构建仅支持手动检查更新"]
            )
        }
    }
    #endif
}
