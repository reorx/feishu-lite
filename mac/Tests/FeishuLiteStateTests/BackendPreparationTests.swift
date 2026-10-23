import Foundation
import Testing
@testable import FeishuLiteState

@MainActor
struct BackendPreparationTests {
    let revision = String(repeating: "a", count: 40)

    @Test func preparesPinnedBackendWithoutTouchingGlobalTools() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let installation = try ManagedBackend(revision: revision, root: root)
        var calls = 0
        let prepare = BackendPreparation { uv, arguments, environment in
            calls += 1
            #expect(uv == "/fake/uv")
            #expect(arguments.contains("git+https://github.com/reorx/feishu-lite.git@\(revision)#subdirectory=backend"))
            #expect(environment["UV_TOOL_DIR"] == installation.directory.appending(path: "tools").path)
            #expect(environment["UV_TOOL_BIN_DIR"] == installation.directory.appending(path: "bin").path)
            try FileManager.default.createDirectory(at: installation.executable.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("#!/bin/sh\nexit 0\n".utf8).write(to: installation.executable)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: installation.executable.path)
        }
        try await prepare.prepare(installation, uv: "/fake/uv")
        #expect(installation.isReady)
        try await prepare.prepare(installation, uv: nil)
        #expect(calls == 1) // Already prepared: works offline, even without uv.
        let next = try ManagedBackend(revision: String(repeating: "b", count: 40), root: root)
        #expect(!next.isReady)
        #expect(next.executable != installation.executable)
    }

    @Test func failedInstallationIsNotReadyAndCanRetry() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let installation = try ManagedBackend(revision: revision, root: root)
        var attempts = 0
        let prepare = BackendPreparation { _, _, _ in
            attempts += 1
            throw CocoaError(.fileWriteUnknown)
        }
        for _ in 0..<2 {
            await #expect(throws: (any Error).self) { try await prepare.prepare(installation, uv: "/fake/uv") }
            #expect(!installation.isReady)
        }
        #expect(attempts == 2)
    }

    @Test func invalidRevisionAndMissingUVFailClosed() async throws {
        for invalid in ["master", "", "../../escape", String(repeating: "z", count: 40)] {
            #expect(throws: (any Error).self) { try ManagedBackend(revision: invalid) }
        }
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let installation = try ManagedBackend(revision: revision, root: root)
        let prepare = BackendPreparation { _, _, _ in Issue.record("Must not launch installer") }
        await #expect(throws: (any Error).self) { try await prepare.prepare(installation, uv: nil) }
        #expect(!installation.isReady)
    }

    @Test func cancellationDoesNotMarkInstallationComplete() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let installation = try ManagedBackend(revision: revision, root: root)
        let prepare = BackendPreparation { _, _, _ in throw CancellationError() }
        await #expect(throws: CancellationError.self) { try await prepare.prepare(installation, uv: "/fake/uv") }
        #expect(!installation.isReady)
    }
    @Test func successfulExitWithoutExecutableIsStillFailure() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let installation = try ManagedBackend(revision: revision, root: root)
        let prepare = BackendPreparation { _, _, _ in }
        await #expect(throws: (any Error).self) { try await prepare.prepare(installation, uv: "/fake/uv") }
        #expect(!installation.isReady)
    }

    @Test func concurrentPreparationsInstallOnce() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let installation = try ManagedBackend(revision: revision, root: root)
        var calls = 0
        let runner: BackendPreparation.Runner = { _, _, _ in
            calls += 1
            try await Task.sleep(for: .milliseconds(300))
            try FileManager.default.createDirectory(at: installation.executable.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("#!/bin/sh\nexit 0\n".utf8).write(to: installation.executable)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: installation.executable.path)
        }
        let first = BackendPreparation(run: runner)
        let second = BackendPreparation(run: runner)
        async let a: Void = first.prepare(installation, uv: "/fake/uv")
        async let b: Void = second.prepare(installation, uv: "/fake/uv")
        _ = try await (a, b)
        #expect(calls == 1)
        #expect(installation.isReady)
    }

}
