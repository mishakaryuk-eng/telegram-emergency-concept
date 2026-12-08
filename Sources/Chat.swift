import SwiftUI

struct Avatar: View {
    let person: Person
    let size: CGFloat
    var body: some View {
        Image("Portrait" + person.name).resizable().scaledToFill()
            .frame(width: size, height: size).clipShape(Circle())
            .accessibilityHidden(true)
    }
}

struct Bubble: View {
    let outgoing: Bool
    private static let incomingImage = telegramBubbleImage(incoming: true, joined: false, color: .white)
    private static let outgoingImage = telegramBubbleImage(incoming: false, joined: false, color: UIColor(red: 225/255, green: 1, blue: 199/255, alpha: 1))
    var body: some View {
        let image = outgoing ? Self.outgoingImage : Self.incomingImage
        let insets = image.capInsets
        Image(uiImage: image).resizable(capInsets: .init(top: insets.top, leading: insets.left, bottom: insets.bottom, trailing: insets.right))
            .accessibilityHidden(true)
    }
}

struct TimeMark: View {
    let time: String
    let outgoing: Bool
    var read = true
    var body: some View {
        HStack(spacing: 2) {
            Text(time).font(.system(size: 11)).monospacedDigit()
            if outgoing {
                Image(read ? "IconMessageRead" : "IconMessageSent")
                    .renderingMode(.template).resizable().scaledToFit()
                    .frame(width: read ? 16 : 19, height: read ? 12 : 19)
                    .frame(width: 16, height: 12, alignment: .trailing)
                    .accessibilityLabel(read ? "Read" : "Sent")
            }
        }.foregroundStyle(outgoing ? Color(rgb: 0x008c09) : .secondary)
    }
}

struct ChatWallpaper: View {
    @MainActor private static var preparedPattern: UIImage?

    @MainActor static func warmPattern() async {
        guard preparedPattern == nil, let source = UIImage(named: "ChatPattern") else { return }
        preparedPattern = await source.byPreparingForDisplay() ?? source
    }

    private var pattern: Image {
        if let prepared = Self.preparedPattern { Image(uiImage: prepared) }
        else { Image("ChatPattern") }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [Color(rgb: 0x88b884), Color(rgb: 0xdbddbb), Color(rgb: 0xd5d88d)], startPoint: .topLeading, endPoint: .bottomTrailing)
                pattern.resizable().scaledToFill().opacity(0.13)
            }.frame(width: geo.size.width, height: geo.size.height).clipped()
        }.ignoresSafeArea().accessibilityHidden(true)
    }
}

private struct TextBubble: View {
    let m: Message
    let outgoing: Bool
    let read: Bool
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(m.text).fixedSize()
                TimeMark(time: m.time, outgoing: outgoing, read: read)
            }.fixedSize()
            VStack(alignment: .trailing, spacing: 0) {
                Text(m.text).frame(maxWidth: .infinity, alignment: .leading)
                TimeMark(time: m.time, outgoing: outgoing, read: read)
            }
        }.font(.body).foregroundStyle(.black)
            .padding(.leading, outgoing ? 12 : 16).padding(.trailing, outgoing ? 16 : 12)
            .padding(.vertical, 8).background(Bubble(outgoing: outgoing))
    }
}

struct Chat: View {
    @ObservedObject var model: Conversation
    let peer: Person
    @State private var draft = ""
    @State private var showStickers = false
    @State private var showVoiceHint = false
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reveal: Date?
    @State private var filmBegan = false
    @State private var filmPending = false
    @State private var composerRect = CGRect.zero
    @State private var fromRect = CGRect.zero
    @State private var flightMessage: Message?
    @State private var flightTarget = CGRect.zero
    @State private var flightEpoch: Date?
    @State private var historyOffset: CGFloat = 0
    private var filmReply: Bool {
        ProcessInfo.processInfo.arguments.contains("--sasha-film-reply") && model.person == .sasha && peer == .michael
    }
    private var filmNoKeyboard: Bool {
        filmReply && ProcessInfo.processInfo.arguments.contains("--sasha-no-keyboard")
    }

    private func autoRevealForFilm() async {
        guard filmNoKeyboard, model.peer == peer, !filmBegan, draft.isEmpty else { return }
        // The first chat may be preheated under the lobby. Arm only when it is opened.
        do { try await Task.sleep(for: .milliseconds(1690)) } catch { return }
        guard model.peer == peer, !filmBegan, draft.isEmpty else { return }
        filmBegan = true
        if !reduceMotion { reveal = Date() }
        draft = SashaReplyMotion.phrase
        guard let start = reveal else { return }
        do { try await Task.sleep(for: .milliseconds(1130)) } catch { return }
        if reveal == start { reveal = nil }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ChatWallpaper()
                VStack(spacing: 0) {
                    header.padding(.horizontal, 12).padding(.vertical, 4)
                    ScrollViewReader { reader in
                        let messages = model.dialogue(with: peer)
                        ScrollView {
                            VStack(spacing: 2) {
                                ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                                    if index == 0 || messages[index - 1].yesterday != message.yesterday {
                                        Text(message.yesterday ? "Yesterday" : "Today")
                                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                                            .padding(.horizontal, 10).padding(.vertical, 4)
                                            .background(Color.black.opacity(0.21), in: Capsule())
                                            .frame(maxWidth: .infinity).padding(.vertical, 9)
                                            .offset(y: filmNoKeyboard ? historyOffset : 0)
                                    }
                                    let outgoing = message.sender == model.person
                                    HStack(spacing: 0) {
                                        if outgoing { Spacer(minLength: 0) }
                                        if let point = message.point {
                                            EmergencyCard(message: message, point: point, outgoing: outgoing, read: !model.unread.contains(message.id))
                                                .frame(width: min(292, geometry.size.width * 0.76))
                                        } else {
                                            TextBubble(m: message, outgoing: outgoing, read: !model.unread.contains(message.id))
                                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("reply-flight")) } action: { frame in
                                                guard message.id == flightMessage?.id, flightEpoch == nil else { return }
                                                flightTarget = frame
                                                let now = Date()
                                                flightEpoch = now
                                                if filmNoKeyboard {
                                                    withAnimation(SashaReplyMotion.scroll) { historyOffset = 0 }
                                                }
                                                if filmReply { print("reply.flight source=\(fromRect) target=\(frame)") }
                                                Task { @MainActor in
                                                    try? await Task.sleep(for: .milliseconds(300))
                                                    guard flightEpoch == now else { return }
                                                    flightMessage = nil
                                                    flightEpoch = nil
                                                    try? await Task.sleep(for: .milliseconds(90))
                                                    focused = false
                                                }
                                            }
                                            .opacity(message.id == flightMessage?.id ? 0 : 1)
                                            .accessibilityHidden(message.id == flightMessage?.id)
                                            .frame(maxWidth: geometry.size.width * 0.76, alignment: outgoing ? .trailing : .leading)
                                        }
                                        if !outgoing { Spacer(minLength: 0) }
                                    }
                                    .offset(y: filmNoKeyboard && message.id != flightMessage?.id ? historyOffset : 0)
                                }
                                Color.clear.frame(height: 1).id("end")
                            }.padding(.horizontal, 7).padding(.bottom, 3)
                                .background(ImmediateScrollTouches())
                        }
                        .defaultScrollAnchor(.bottom)
                        .scrollDismissesKeyboard(.interactively)
                        .onChange(of: messages.count) { _,_ in
                            let curve: Animation? = reduceMotion ? nil : flightMessage != nil ? SashaReplyMotion.scroll : .easeOut(duration: 0.24)
                            if filmNoKeyboard && flightMessage != nil {
                                reader.scrollTo("end", anchor: .bottom)
                            } else {
                                withAnimation(curve) { reader.scrollTo("end", anchor: .bottom) }
                            }
                        }
                    }
                    composer.padding(.horizontal, 8).padding(.bottom, 2).padding(.top, 4)
                }
                if let message = flightMessage {
                    if let epoch = flightEpoch {
                        SashaBubbleFlight(epoch: epoch, from: fromRect, target: flightTarget, message: message)
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    } else {
                        Text(message.text).font(.system(size: 17)).fixedSize()
                            .position(x: fromRect.midX, y: fromRect.midY)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            }
            .coordinateSpace(name: "reply-flight")
        }
        .task(id: model.peer) { await autoRevealForFilm() }
        .onChange(of: focused) { _, value in
            guard value, filmReply, !filmNoKeyboard, !filmBegan, draft.isEmpty else { return }
            filmBegan = true
            filmPending = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(420))
                defer { filmPending = false }
                guard focused, draft.isEmpty else { return }
                if !reduceMotion { reveal = Date() }
                draft = SashaReplyMotion.phrase
                guard let start = reveal else { return }
                try? await Task.sleep(for: .milliseconds(1130))
                if reveal == start { reveal = nil }
            }
        }
        .onChange(of: draft) { _, value in
            if value != SashaReplyMotion.phrase { reveal = nil }
        }
        .simultaneousGesture(DragGesture(minimumDistance: 16).onEnded { drag in
            guard drag.startLocation.x < 24, drag.translation.width > 30,
                  drag.predictedEndTranslation.width > 100,
                  abs(drag.translation.height) < drag.translation.width else { return }
            model.peer = nil
        })
        .alert("Voice message", isPresented: $showVoiceHint) { Button("OK") {} } message: { Text("Hold the microphone to record a voice message.") }
    }

    private var header: some View {
        ZStack {
            VStack(spacing: 1) {
                Text(peer.name).font(.system(size: 16, weight: .semibold))
                Text("online").font(.system(size: 12)).foregroundStyle(Color.telegramBlue)
            }
            .padding(.horizontal, 21).frame(height: 43)
            .glassEffect(.regular, in: .capsule)
            HStack {
                backButton
                Spacer()
                Avatar(person: peer, size: 41).padding(2).glassEffect(.regular, in: .circle)
            }
        }.frame(height: 46)
    }

    private var backButton: some View {
        let unread = model.unreadCount(outside: peer)
        // NavigationBarBackButtonView keeps a 44 pt arrow cell and starts the badge at x = 30.
        return Button { model.peer = nil } label: {
            HStack(spacing: 0) {
                Image("IconChatBack").renderingMode(.template)
                    .frame(width: 44, height: 44)
                    .frame(width: unread > 0 ? 30 : 44, alignment: .leading)
                if unread > 0 {
                    Text(unread.formatted()).font(.system(size: 13)).foregroundStyle(.white)
                        .padding(.horizontal, unread < 10 ? 0 : 5.5)
                        .frame(minWidth: 18).frame(height: 18)
                        .background(.black, in: Capsule())
                        .padding(.trailing, 11)
                }
            }
            .foregroundStyle(.black)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.telegramInteractivePanel, in: .capsule)
        .accessibilityLabel("Back to Chats")
        .accessibilityValue(unread > 0 ? Text("\(unread) unread \(unread == 1 ? "message" : "messages")") : Text(""))
        .accessibilityIdentifier("back-to-chats")
    }

    private var composer: some View {
        let isEmpty = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(alignment: .bottom, spacing: 6) {
            Image("IconAttachment").renderingMode(.template).foregroundStyle(.black)
                .frame(width: 40, height: 40)
                .glassEffect(.telegramInteractivePanel.interactive(false), in: .circle)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            HStack(alignment: .bottom, spacing: 0) {
                TextField("Message", text: $draft, prompt: Text("Message").foregroundStyle(.black.opacity(0.40)), axis: .vertical)
                    .font(.system(size: 17)).focused($focused).lineLimit(1...4)
                    .keyboardType(filmReply ? .asciiCapable : .default)
                    .autocorrectionDisabled(filmReply)
                    .opacity(reveal == nil && !filmPending && flightMessage == nil ? 1 : 0)
                    .overlay(alignment: .leading) {
                        if let reveal { SashaReveal(epoch: reveal) }
                        else if !draft.isEmpty && filmReply {
                            Text(draft).font(.system(size: 17)).fixedSize().hidden()
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("reply-flight")) } action: { composerRect = $0 }
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 8)
                    .frame(minHeight: 40).accessibilityIdentifier("chat-draft")
                    .allowsHitTesting(!filmNoKeyboard)
                    // The button may cross-fade, but hidden draft text is never interpolated.
                    .transaction { if filmNoKeyboard { $0.animation = nil } }
                Button { showStickers = true } label: {
                    Image("IconStickers").renderingMode(.template).foregroundStyle(.black.opacity(0.50))
                        .frame(width: 32, height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stickers").accessibilityIdentifier("stickers")
                .confirmationDialog("Stickers", isPresented: $showStickers) {
                    Button("🙂") { draft += "🙂" }
                    Button("Cancel", role: .cancel) {}
                }
                if !isEmpty {
                    Button {
                        let body = draft
                        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                              reveal == nil, flightMessage == nil else { return }
                        if filmReply, body == SashaReplyMotion.phrase, !reduceMotion, !composerRect.isEmpty {
                            // One insertion, using the existing persisted model. Do not copy a second message.
                            fromRect = composerRect
                            if filmNoKeyboard {
                                // TextBubble is one 20.33pt line + 16pt vertical padding + 2pt spacing.
                                historyOffset = ceil(UIFont.preferredFont(forTextStyle: .body).lineHeight) + 18
                            }
                            model.send(body, to: [peer])
                            flightMessage = model.dialogue(with: peer).last
                        } else {
                            model.send(body, to: [peer])
                        }
                        draft = ""
                    } label: {
                        Image("IconChatSend").renderingMode(.template).foregroundStyle(.white)
                    }
                    .buttonStyle(ChatSendButtonStyle())
                    .transition(filmNoKeyboard ? .asymmetric(insertion: .opacity.combined(with: .offset(x: -22, y: 18)), removal: .opacity) : .identity)
                    .accessibilityLabel("Send message").accessibilityIdentifier("voice-or-send")
                }
            }
            .padding(.trailing, isEmpty ? 4 : 0)
            .glassEffect(.telegramInteractivePanel, in: .rect(cornerRadius: 20))
            if isEmpty {
                Button { showVoiceHint = true } label: {
                    Image("IconMicrophone").renderingMode(.template).foregroundStyle(.black)
                        .frame(width: 40, height: 40).contentShape(Circle())
                }.buttonStyle(.plain).glassEffect(.telegramInteractivePanel, in: .circle)
                    .accessibilityLabel("Voice message").accessibilityIdentifier("voice-or-send")
                    .transition(filmNoKeyboard ? .opacity : .identity)
            }
        }
        .animation(filmNoKeyboard && !reduceMotion ? .easeInOut(duration: 0.2) : nil, value: isEmpty)
    }
}

private struct ChatSendButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 34, height: 34)
            .background(Color.telegramBlue, in: Circle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.88 : 1)
            .animation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: configuration.isPressed ? 0.09 : 0.16),
                       value: configuration.isPressed)
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
    }
}
