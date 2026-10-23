import AppKit
import SwiftUI
import Testing
import FeishuLiteCore
@testable import FeishuLiteState

private final class CacheHTTP: URLProtocol {
    @MainActor static var latest = 90
    @MainActor static var hold = false
    @MainActor static var pending: [() -> Void] = []
    @MainActor static func release() {
        hold = false
        let callbacks = pending
        pending = []
        callbacks.forEach { $0() }
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() { Task { @MainActor in respond() } }
    @MainActor private func respond() {
        let parts = request.url!.path.components(separatedBy: "/")
        let id = parts.count > 2 ? parts[2] : ""
        let before = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?
            .first { $0.name == "before_position" }?.value.flatMap(Int.init)
        let end = before ?? (Self.latest + 1)
        let page = (max(1, end - 30)..<max(1, end)).map { position in
            Message(id: "\(id)-\(position)", chatID: id, position: position, senderID: "other",
                    senderName: "合成", isSelf: false, createTime: 1, type: "text",
                    text: "缓存测试 \(position)", badged: true)
        }
        let data = request.url!.path.hasSuffix("/messages") ? try! BackendJSON.encoder.encode(page) : Data("{}".utf8)
        let finish = {
            self.client?.urlProtocol(self, didReceive: HTTPURLResponse(url: self.request.url!, statusCode: 200,
                                                                      httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            self.client?.urlProtocol(self, didLoad: data)
            self.client?.urlProtocolDidFinishLoading(self)
        }
        if Self.hold, before == nil, request.url!.path.hasSuffix("/messages") { Self.pending.append(finish) }
        else { finish() }
    }
}

@MainActor private final class CacheNotifications: MessageNotifications {
    func notify(message: Message, chat: Chat) {}
    func notifySessionExpired() {}
    func clearSessionExpired() {}
    func clearNotifications(chatID: String) {}
}

private struct CacheWorkspace: View {
    let state: MessagesState
    var body: some View {
        if let conversation = state.conversation {
            ConversationView(conversation: conversation, title: conversation.chatID, messages: state).id(conversation.chatID)
        }
    }
}

@MainActor @Suite(.serialized)
struct ConversationCacheTests {
    private func chat(_ id: String, unread: Int = 0, latest: Int = 90) -> Chat {
        Chat(id: id, name: id, type: .group, unread: unread, muted: false,
             lastMessagePreview: "", lastMessageTime: 1, lastPosition: latest)
    }
    private func state() -> MessagesState {
        CacheHTTP.latest = 90
        CacheHTTP.release()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CacheHTTP.self]
        let connection = BackendConnection()
        connection.client = BackendClient(endpoint: BackendEndpoint(baseURL: URL(string: "http://cache.invalid")!, token: "synthetic"),
                                          session: URLSession(configuration: config))
        let state = MessagesState(connection: connection, notifications: CacheNotifications(), preferences: MockPreferences())
        state.handle(.status(BackendStatus(state: .online, user: User(id: "one", name: "合成"))))
        state.viewingContext = { [weak state] in
            ViewingContext(activeModule: .messages, isAppActive: true, isWindowVisible: true, selectedChatID: state?.selectedChatID)
        }
        return state
    }
    private func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<300 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(condition(), "等待合成请求完成超时")
    }
    private func open(_ id: String, in state: MessagesState) async throws -> Conversation {
        state.handle(.chatUpdated(chat(id)))
        state.selectedChatID = id
        try await wait { !state.isOpeningConversation && state.conversation?.hasLoaded == true && state.conversation?.isLoading == false }
        return try #require(state.conversation)
    }
    private func layout(_ host: NSView) async throws {
        for _ in 0..<12 {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(25))
        }
    }
    private func scrollView(_ view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView, !(scroll.documentView is NSTextView) { return scroll }
        return view.subviews.compactMap { scrollView($0) }.max {
            ($0.documentView?.bounds.height ?? 0) < ($1.documentView?.bounds.height ?? 0)
        }
    }

    @Test func cacheRetainsEightByRecencyAndDraftsSurviveEviction() async throws {
        let state = state()
        let first = try await open("a", in: state)
        first.draft = "草稿 A"
        await first.loadOlder()
        var retained: [String: Conversation] = ["a": first]
        for i in 1...7 { retained["c\(i)"] = try await open("c\(i)", in: state) }
        let returned = try await open("a", in: state)
        #expect(returned === first)
        #expect(returned.rows.first?.message.position == 31)
        #expect(returned.draft == "草稿 A")
        // The cached object owns its live draft, including asynchronous send recovery while away.
        _ = try await open("c7", in: state)
        first.draft = "发送失败恢复的草稿"
        #expect(try await open("a", in: state) === first)
        #expect(state.conversation?.draft == "发送失败恢复的草稿")
        _ = try await open("c8", in: state)
        #expect(try await open("a", in: state) === first)
        let evicted = try await open("c1", in: state)
        #expect(evicted !== retained["c1"])
        for i in 9...16 { _ = try await open("c\(i)", in: state) }
        let rebuilt = try await open("a", in: state)
        #expect(rebuilt !== first)
        #expect(rebuilt.draft == "发送失败恢复的草稿")
    }

    @Test(arguments: [false, true])
    func identityChangeClearsCacheAndDrafts(logout: Bool) async throws {
        let state = state()
        let first = try await open("a", in: state)
        first.draft = "旧账号草稿"
        await first.loadOlder()
        _ = try await open("b", in: state)
        state.handle(.status(BackendStatus(state: logout ? .loggedOut : .online,
                                          user: logout ? nil : User(id: "two", name: "另一个合成账号"))))
        let returned = try await open("a", in: state)
        #expect(returned !== first)
        #expect(returned.draft.isEmpty)
        #expect(returned.rows.first?.message.position == 61)
        #expect(state.passedPosition == nil)
        state.login.end()
    }

    @Test func quickReturnWaitsForInFlightMergeAndLogoutRejectsLateCompletion() async throws {
        let state = state()
        _ = try await open("b", in: state)
        state.handle(.chatUpdated(chat("a", unread: 1)))
        CacheHTTP.hold = true
        defer { CacheHTTP.release(); state.login.end() }
        state.selectedChatID = "a"
        try await wait { CacheHTTP.pending.count == 1 }
        let a = try #require(state.conversation)
        state.selectedChatID = "b"
        state.selectedChatID = "a"
        try await Task.sleep(for: .milliseconds(50))
        #expect(state.conversation === a)
        #expect(state.isOpeningConversation)
        #expect(state.unread(in: "a") == 1)
        CacheHTTP.release()
        try await wait { !state.isOpeningConversation }
        #expect(a.latestPosition == 90)
        #expect(state.passedPosition == nil)
        state.selectedChatID = "b"
        CacheHTTP.hold = true
        state.selectedChatID = "a"
        try await wait { !CacheHTTP.pending.isEmpty }
        state.handle(.status(BackendStatus(state: .loggedOut)))
        CacheHTTP.release()
        try await Task.sleep(for: .milliseconds(50))
        #expect(state.conversation == nil)
        #expect(!state.isOpeningConversation)
        #expect(state.passedPosition == nil)
    }

    @Test(arguments: [false, true])
    func returningRestoresHistoryOrMergedBottomWithoutUsingOldEvidence(bottom: Bool) async throws {
        let state = state()
        let a = try await open("a", in: state)
        await a.loadOlder()
        state.detailScrollAnchors["a"] = bottom ? "bottom" : "a-40"
        let host = NSHostingView(rootView: AnyView(CacheWorkspace(state: state)))
        host.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        defer { CacheHTTP.release(); host.rootView = AnyView(EmptyView()); window.contentView = nil }
        try await layout(host)
        let saved = try #require(state.detailScrollAnchors["a"])
        let original = try #require(scrollView(host)).documentVisibleRect.minY
        _ = try await open("b", in: state)
        try await layout(host)
        CacheHTTP.latest = 91
        state.handle(.chatUpdated(chat("a", unread: 1, latest: 91)))
        // Hold the refresh long enough for cached layout to occur before new rows arrive.
        CacheHTTP.hold = true
        state.selectedChatID = "a"
        try await wait { !CacheHTTP.pending.isEmpty }
        try await layout(host)
        #expect(state.unread(in: "a") == 1)
        #expect(state.passedPosition == nil)
        CacheHTTP.release()
        try await wait { state.conversation?.latestPosition == 91 && state.conversation?.isLoading == false }
        try await layout(host) // less than restoration's 750ms fallback
        #expect(state.conversation === a)
        let view = try #require(scrollView(host))
        if bottom {
            #expect(view.documentVisibleRect.maxY >= view.documentView!.bounds.height - 10)
            #expect(state.unread(in: "a") == 0)
            #expect(state.detailScrollAnchors["a"] == "bottom")
        } else {
            #expect(abs(view.documentVisibleRect.minY - original) < 65)
            #expect(state.detailScrollAnchors["a"] == saved)
            #expect(state.unread(in: "a") == 1)
            #expect((state.passedPosition ?? 91) < 91)
            view.contentView.scroll(to: NSPoint(x: 0, y: view.documentView!.bounds.height - view.contentView.bounds.height))
            view.reflectScrolledClipView(view.contentView)
            try await layout(host)
            #expect(state.unread(in: "a") == 0)
        }
        #expect(state.unread(in: "b") == 0)
    }
}
