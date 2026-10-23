import FeishuLiteCore
import SwiftUI

struct ConversationView: View {
    let conversation: Conversation
    let title: String
    let messages: MessagesState

    var body: some View {
        VStack(spacing: 0) {
            MessageListView(conversation: conversation, messages: messages)
            Divider()
            ComposerView(conversation: conversation)
        }
        .navigationTitle(title)
    }
}

private struct MessageListView: View {
    let conversation: Conversation
    let messages: MessagesState

    var body: some View {
        // 首页加载完再渲染列表：内容在列表出现之后才到的话，初始位置会停在最上面而不是最新消息
        if messages.isOpeningConversation {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if conversation.hasLoaded, !conversation.rows.isEmpty {
            MessageScrollView(conversation: conversation, messages: messages)
        } else {
            EmptyStateView(conversation: conversation, messages: messages)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct MessageScrollView: View {
    let conversation: Conversation
    let messages: MessagesState

    private static let bottomID = "bottom"
    private static let historyID = "history"
    @State private var isAtBottom = true
    @State private var isRestoringScroll = true
    @State private var historyIsVisible = false
    @State private var visibleImageIDs: Set<String> = []
    @State private var currentFrames: [String: CGRect] = [:]
    @State private var viewportHeight: CGFloat = 0
    @State private var restorationRequested = false
    @State private var restorationAnchor = Self.bottomID

    var body: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
                ScrollView {
                    // 预览关闭后再缩放窗口，LazyVStack 的可变高度消息布局可能无法收敛。
                    // 对已加载的消息确定布局，避免估算尺寸和原生文本失效反复互相触发。
                    VStack(spacing: 0) {
                        HistoryHeader(conversation: conversation)
                            .trackScrollRow(Self.historyID, space: "message-list")
                        let bubbleWidth = MessageBubbleView.maxWidth(forListWidth: viewport.size.width - 32)
                        ForEach(conversation.rows) { row in
                            MessageRowView(row: row, conversation: conversation, isImageVisible: visibleImageIDs.contains(row.id),
                                           maxBubbleWidth: bubbleWidth)
                                .id(row.id)
                                .trackScrollRow(row.id, space: "message-list")
                        }
                        Color.clear
                            .frame(height: 8)
                            .id(Self.bottomID)
                            .trackScrollRow(Self.bottomID, space: "message-list")
                    }
                    .padding(.horizontal, 16)
                }
                .defaultScrollAnchor(.bottom)
                .coordinateSpace(name: "message-list")
                .onPreferenceChange(VisibleScrollRows.self) { frames in
                    currentFrames = frames
                    viewportHeight = viewport.size.height
                    // 普通栈确定所有行的尺寸，但图片仍只在进入 viewport 时下载。
                    let imageIDs = Set(conversation.rows.lazy.filter { $0.message.isViewableImage }.map(\.id))
                    let visibleImages = Set(frames.compactMap { id, frame in
                        imageIDs.contains(id) && frame.maxY > 0 && frame.minY < viewport.size.height ? id : nil
                    })
                    if visibleImageIDs != visibleImages { visibleImageIDs = visibleImages }
                    // 恢复期间也保留真实可见性；短内容恢复后可能不再发布新的几何值。
                    let historyVisible = frames[Self.historyID].map {
                        $0.maxY > 0 && $0.minY < viewport.size.height
                    } ?? false
                    if historyIsVisible != historyVisible { historyIsVisible = historyVisible }
                    finishRestoration(frames, height: viewport.size.height)
                    updateViewport(frames, height: viewport.size.height)
                }
                .overlay(alignment: .bottom) {
                    let unread = messages.unread(in: conversation.chatID)
                    if !isRestoringScroll, unread > 0,
                       let latest = conversation.latestPosition,
                       (messages.passedPosition ?? Int.min) < latest {
                        Button("↓ \(UnreadCounts.label(for: unread) ?? "0") 条新消息") {
                            proxy.scrollTo(Self.bottomID, anchor: .bottom)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .tint(Color.accentColor)
                        .foregroundStyle(.white)
                        .controlSize(.regular)
                        .shadow(color: .black.opacity(0.18), radius: 5, x: 0, y: 2)
                        .focusable(false)
                        .accessibilityLabel("\(unread) 条新消息，滚到最新消息")
                        .padding(.bottom, 12)
                    }
                }
                .task(id: historyIsVisible && !isRestoringScroll) {
                    if historyIsVisible, !isRestoringScroll, !conversation.needsOlderContinuation {
                        await conversation.loadOlder()
                    }
                }
                .task {
                    let saved = messages.detailScrollAnchors[conversation.chatID] ?? Self.bottomID
                    let anchor = conversation.rows.contains { $0.id == saved } ? saved : Self.bottomID
                    restorationAnchor = anchor
                    isAtBottom = anchor == Self.bottomID
                    await Task.yield()
                    proxy.scrollTo(anchor, anchor: isAtBottom ? .bottom : .top)
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    restorationRequested = true
                    finishRestoration(currentFrames, height: viewport.size.height)
                    updateViewport(currentFrames, height: viewport.size.height)
                }
                .onChange(of: viewport.size.height) { _, height in
                    viewportHeight = height
                }
                .task(id: isRestoringScroll && restorationRequested) {
                    guard isRestoringScroll, restorationRequested else { return }
                    // Anchor alignment may never arrive after an interrupted scroll or resize.
                    // The task is cancelled on normal completion/disappearance; never reuse
                    // the transient frames captured when restoration was first requested.
                    try? await Task.sleep(for: .milliseconds(750))
                    guard !Task.isCancelled else { return }
                    finishRestoration(currentFrames, height: viewportHeight, timedOut: true)
                    updateViewport(currentFrames, height: viewportHeight)
                }
                .onDisappear {
                    messages.clearViewport(conversation)
                    isRestoringScroll = true
                    restorationRequested = false
                    currentFrames = [:]
                }
                .onChange(of: conversation.latestMessageID) {
                    // 正在翻历史时不打断；停在底部时跟着新消息走
                    if isAtBottom, !isRestoringScroll {
                        proxy.scrollTo(Self.bottomID, anchor: .bottom)
                    }
                }
                .onChange(of: conversation.prependAnchor) { _, anchor in
                    guard let anchor else { return }
                    // 刚打开会话时，首次布局会短暂渲染出顶部的加载行，触发一次翻页；这时用户还停在底部，
                    // 要留在最新消息那里，不能跳到翻页前的第一条
                    if isAtBottom {
                        proxy.scrollTo(Self.bottomID, anchor: .bottom)
                    } else {
                        // 用户往上翻出了更早的一页：回到翻页之前最上面的那条消息
                        proxy.scrollTo(anchor.messageID, anchor: .top)
                    }
                }
            }
        }
    }

    private func finishRestoration(_ frames: [String: CGRect], height: CGFloat, timedOut: Bool = false) {
        guard isRestoringScroll, restorationRequested, height > 0,
              let bottom = frames[Self.bottomID] else { return }
        let bottomVisible = bottom.maxY <= height + 1
        let restored = restorationAnchor == Self.bottomID ? bottomVisible
            : frames[restorationAnchor].map { $0.minY >= -1 && ($0.minY <= 1 || bottomVisible) } ?? false
        guard restored || timedOut else { return }
        isRestoringScroll = false
    }

    private func updateViewport(_ frames: [String: CGRect], height: CGFloat) {
        guard !isRestoringScroll else { return }
        reportViewport(frames, height: height)
        let atBottom = frames[Self.bottomID].map {
            $0.minY >= 0 && $0.maxY <= height + 1
        } ?? false
        if isAtBottom != atBottom { isAtBottom = atBottom }
        let anchor = atBottom ? Self.bottomID : VisibleScrollRows.first(
            in: frames.filter { $0.key != Self.bottomID && $0.key != Self.historyID }, height: height)
        if let anchor, messages.detailScrollAnchors[conversation.chatID] != anchor {
            messages.detailScrollAnchors[conversation.chatID] = anchor
        }
    }

    private func reportViewport(_ frames: [String: CGRect], height: CGFloat) {
        let positions = Dictionary(uniqueKeysWithValues: conversation.rows.map { ($0.id, $0.message.position) })
        let passed = VisibleScrollRows.passedPosition(in: frames, positions: positions, height: height)
        let bottom = frames[Self.bottomID].map { $0.minY >= 0 && $0.maxY <= height + 1 } ?? false
        messages.reportViewport(conversation, passedPosition: passed, isAtBottom: bottom)
    }
}

/// 消息列表最上面的一行：滚到这里就加载更早的消息；失败时显示原因和重试
private struct HistoryHeader: View {
    let conversation: Conversation

    var body: some View {
        Group {
            if let error = conversation.olderLoadError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                    Text(error)
                        .foregroundStyle(.secondary)
                    Button("重试") {
                        Task { await conversation.loadOlder() }
                    }
                    .controlSize(.small)
                    .fixedSize()
                }
                .font(.caption)
            } else if conversation.needsOlderContinuation, !conversation.isLoadingOlder {
                Button("加载更早的消息") {
                    Task { await conversation.loadOlder() }
                }
                .controlSize(.small)
                .font(.caption)
            } else if conversation.hasOlder {
                ProgressView()
                    .controlSize(.small)
            } else if conversation.hasLoaded, !conversation.rows.isEmpty {
                Text("没有更早的消息了")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }
}

private struct EmptyStateView: View {
    let conversation: Conversation
    let messages: MessagesState

    var body: some View {
        if let error = conversation.loadError {
            ContentUnavailableView {
                Label("加载失败", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("重试") {
                    Task { await messages.retryConversation() }
                }
                .disabled(conversation.isLoading)
            }
        } else if conversation.hasLoaded {
            ContentUnavailableView("还没有消息", systemImage: "bubble.left.and.bubble.right",
                                   description: Text("发出的第一条消息会显示在这里"))
        } else {
            ProgressView()
        }
    }
}

private struct MessageRowView: View {
    let row: MessageRow
    let conversation: Conversation
    let isImageVisible: Bool
    let maxBubbleWidth: CGFloat

    @Environment(\.today) private var today

    var body: some View {
        VStack(spacing: 0) {
            if row.showsTimestamp {
                Text(ChatTimeFormat.messageLabel(row.message.createTime, now: today))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 14)
                    .padding(.bottom, 4)
            }
            if row.message.isSystem {
                Text(row.message.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
            } else {
                MessageBubbleView(message: row.message, showsSender: row.showsSender, conversation: conversation,
                                  isImageVisible: isImageVisible, maxWidth: maxBubbleWidth)
                    .padding(.top, row.showsSender ? 10 : 3)
            }
        }
    }
}

private struct MessageBubbleView: View {
    let message: Message
    let showsSender: Bool
    let conversation: Conversation
    let isImageVisible: Bool
    let maxWidth: CGFloat

    @Environment(\.today) private var today

    /// 气泡最多占消息区宽度的 70%，宽窗口下再封顶，长消息不会拉成一整行
    static func maxWidth(forListWidth width: CGFloat) -> CGFloat {
        min(560, max(240, width * 0.7))
    }

    var body: some View {
        let meeting = message.meetingInvitation
        HStack(spacing: 0) {
            if message.isSelf {
                Spacer(minLength: 80)
            }
            VStack(alignment: message.isSelf ? .trailing : .leading, spacing: 3) {
                if showsSender {
                    // 和气泡的左边对齐
                    Text(message.senderName.isEmpty ? "未知用户" : message.senderName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if message.isViewableImage {
                    ImageMessageView(messageID: message.id, conversation: conversation, isVisible: isImageVisible)
                } else if let meeting {
                    MeetingCardView(meeting: meeting)
                        .frame(width: min(300, maxWidth))
                        .help(ChatTimeFormat.messageLabel(message.createTime, now: today))
                } else {
                    Text(MessageText.attributed(message.text))
                        .textSelection(.enabled)
                        .foregroundStyle(message.isSelf ? Color.white : Color.primary)
                        .tint(message.isSelf ? Color.white : Color.accentColor)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(message.isSelf ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
                                    in: .rect(cornerRadius: 12))
                        .frame(maxWidth: maxWidth, alignment: message.isSelf ? .trailing : .leading)
                        .help(ChatTimeFormat.messageLabel(message.createTime, now: today))
                }
            }
            if !message.isSelf {
                Spacer(minLength: 80)
            }
        }
        // 会议卡片里的“加入会议”要能单独操作，不和整行合并
        .accessibilityElement(children: meeting == nil ? .combine : .contain)
    }
}

/// 会议邀请卡片：图标、主题、会议号和“加入会议”。数据来自 Core 对后端会议文本的解析。
private struct MeetingCardView: View {
    let meeting: MeetingInvitation

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "video.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Color.teal.gradient, in: .rect(cornerRadius: 8))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("视频会议")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(meeting.topic ?? "未命名会议")
                        .fontWeight(.semibold)
                        .foregroundStyle(meeting.topic == nil ? .secondary : .primary)
                        .lineLimit(4)
                }
            }
            Divider()
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("会议号")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(meeting.formattedNumber)
                        .monospacedDigit()
                        .textSelection(.enabled)
                }
                Spacer(minLength: 8)
                Button("加入会议") { openURL(meeting.joinURL) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .help(meeting.joinURL.absoluteString)
                    .fixedSize()
            }
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.separator)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("视频会议邀请：\(meeting.topic ?? "未命名会议")，会议号 \(meeting.formattedNumber)")
    }
}

enum MessageText {
    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// 把正文里的网址变成可以点的链接
    static func attributed(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        guard text.contains("://") || text.contains("www."), let linkDetector else { return result }
        let matches = linkDetector.matches(in: text, range: NSRange(text.startIndex..., in: text))
        for match in matches {
            guard let url = match.url, let range = Range(match.range, in: text),
                  let lower = AttributedString.Index(range.lowerBound, within: result),
                  let upper = AttributedString.Index(range.upperBound, within: result) else { continue }
            result[lower..<upper].link = url
            result[lower..<upper].underlineStyle = .single
        }
        return result
    }
}
