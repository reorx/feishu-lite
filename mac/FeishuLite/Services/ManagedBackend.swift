import Foundation
import FeishuLiteCore
import Darwin

/// Each signed App selects one immutable source revision, with its own uv tool environment.
struct ManagedBackend {
    let revision: String
    let directory: URL
    var executable: URL { directory.appending(path: "bin/feishu-lite-backend") }
    private var receipt: URL { directory.appending(path: "ready") }

    init(revision: String, root: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "FeishuLite/Backends")) throws {
        guard revision.range(of: "^[a-f0-9]{40}$", options: .regularExpression) != nil else {
            throw PreparationError.invalidRevision
        }
        self.revision = revision
        directory = root.appending(path: revision)
    }

    var isReady: Bool {
        (try? String(contentsOf: receipt, encoding: .utf8)) == revision
            && FileManager.default.isExecutableFile(atPath: executable.path)
    }

    func markReady() throws {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw PreparationError.missingExecutable
        }
        try Data(revision.utf8).write(to: receipt, options: .atomic)
    }

    enum PreparationError: LocalizedError {
        case invalidRevision, missingUV, missingExecutable, installFailed(Int32), lockFailed
        var errorDescription: String? {
            switch self {
            case .invalidRevision: "App 缺少有效的后端版本，请重新下载安装包。"
            case .missingUV: "请先安装 uv 和 Git，然后重新检测。"
            case .missingExecutable: "安装后未找到后端程序，请重试。"
            case let .installFailed(code): "后端准备失败（退出码 \(code)），请检查网络后重试。"
            case .lockFailed: "无法锁定后端安装目录，请检查目录权限。"
            }
        }
    }
}

@MainActor
final class BackendPreparation {
    typealias Runner = @MainActor (String, [String], [String: String]) async throws -> Void
    private let run: Runner?
    private var installer: Process?

    init(run: Runner? = nil) { self.run = run }

    func cancelInstaller() {
        if let installer, installer.isRunning { installer.terminate() }
    }

    func prepare(_ installation: ManagedBackend, uv: String?) async throws {
        if installation.isReady { return }
        guard let uv else { throw ManagedBackend.PreparationError.missingUV }
        try FileManager.default.createDirectory(at: installation.directory, withIntermediateDirectories: true)
        // Multiple instances may prepare the same revision; never read an incomplete install.
        let descriptor = open(installation.directory.appending(path: "install.lock").path, O_CREAT | O_RDWR, 0o600)
        guard descriptor >= 0 else { throw ManagedBackend.PreparationError.lockFailed }
        defer { flock(descriptor, LOCK_UN); close(descriptor) }
        while flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
            guard errno == EWOULDBLOCK else { throw ManagedBackend.PreparationError.lockFailed }
            try await Task.sleep(for: .milliseconds(200))
        }
        try Task.checkCancellation()
        if installation.isReady { return }
        let arguments = ["--no-config", "tool", "install", "--force", "--python", "3.12", "--",
                         "git+https://github.com/reorx/feishu-lite.git@\(installation.revision)#subdirectory=backend"]
        let overrides = [
            "UV_TOOL_DIR": installation.directory.appending(path: "tools").path,
            "UV_TOOL_BIN_DIR": installation.directory.appending(path: "bin").path,
        ]
        if let run {
            try await run(uv, arguments, overrides)
        } else {
            try await runInstaller(uv, arguments, overrides)
        }
        try Task.checkCancellation()
        try installation.markReady()
    }

    private func runInstaller(_ uv: String, _ arguments: [String], _ overrides: [String: String]) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: uv)
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment.merge(overrides) { _, new in new }
        environment["VIRTUAL_ENV"] = nil
        environment["PYTHONPATH"] = nil
        // Finder's PATH must also find Homebrew Git and uv's Python helpers.
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = environment
        let log = try BackendSupervisor.openLogFile(mock: false)
        defer { try? log.close() }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = log
        process.standardError = log
        try process.run()
        installer = process
        defer { if installer === process { installer = nil } }
        let exit = Task.detached {
            process.waitUntilExit()
        }
        await withTaskCancellationHandler {
            await exit.value
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else {
            throw ManagedBackend.PreparationError.installFailed(process.terminationStatus)
        }
    }
}
