import SwiftUI

@main struct HelpConceptApp: App {
    @StateObject private var model = Conversation()
    var body: some Scene {
        WindowGroup {
            EmergencyRoot(model: model)
                .environment(\.locale, Locale(identifier: "en_US"))
                .tint(.telegramBlue)
                .preferredColorScheme(.light)
                .task { await ChatWallpaper.warmPattern() }
                .task {
                    guard ProcessInfo.processInfo.arguments.contains("--seed-no-keyboard-film"),
                          model.person == .michael, model.showingAlert else { return }
                    model.sendAlert(to: [.sasha, .anna, .maya])
                }
                .task { _ = await LocationPreview.snapshot(.demo) }
                .onOpenURL { url in
                    guard url.scheme == "tghelpdemo" else { return }
                    if url.host == "emergency" { model.beginDemoAlert(); return }
                    guard url.host == "account",
                          let account = Person(rawValue: url.lastPathComponent) else { return }
                    model.changeAccount(account)
                }
        }
    }
}

struct EmergencyRoot: View {
    @ObservedObject var model: Conversation
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var body: some View {
        ZStack {
            EmergencyChatNavigation(model: model, peer: model.peer, reduceMotion: reduceMotion)
                .ignoresSafeArea(.container)
            .blur(radius: model.showingAlert ? 12 : 0)
            .allowsHitTesting(!model.showingAlert)
            .accessibilityHidden(model.showingAlert)
            if model.showingAlert {
                EmergencyAlert(model: model)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 1.007)))
                    .zIndex(1)
            }
        }
        .animation(reduceMotion ? nil : EmergencyMotion.dialog, value: model.showingAlert)
    }
}


// The short stack transition runs on the view layers, like Telegram's
// NavigationTransitionCoordinator. SwiftUI lays out each screen before the
// spring starts and does not have to rebuild the movement on each frame.
private struct EmergencyChatNavigation: UIViewControllerRepresentable {
    let model: Conversation
    let peer: Person?
    let reduceMotion: Bool

    func makeUIViewController(context: Context) -> ChatTransitionController {
        ChatTransitionController(model: model)
    }

    func updateUIViewController(_ controller: ChatTransitionController, context: Context) {
        controller.show(peer: peer, reduceMotion: reduceMotion)
    }
}

@MainActor private final class ChatTransitionController: UIViewController {
    private let model: Conversation
    private lazy var lobby = makeLobby()
    private var chat: UIHostingController<Chat>?
    private var prepared: (account: Person, peer: Person, controller: UIHostingController<Chat>)?
    private var exitWave: (host: UIHostingController<EmergencyExitWave>, frames: EmergencyExitFrames)?
    private weak var dim: UIView?
    private var visiblePeer: Person?
    private var animator: UIViewPropertyAnimator?

    init(model: Conversation) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    private func makeLobby(previewingExit: Bool = false) -> UIHostingController<ChatsLobby> {
        UIHostingController(rootView: ChatsLobby(
            model: model,
            previewingExit: previewingExit,
            prepareExitWave: { [weak self] prepare in self?.prepareExitWave(prepare) },
            beginExitWave: { [weak self] source in self?.beginExitWave(from: source) ?? false }
        ))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(Color.telegramPanel)
        view.clipsToBounds = true
        mount(lobby)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Prepare the first visible conversation under the opaque list. This
        // does not modify unread state or expose a second accessible screen.
        guard let peer = model.inbox.first, prepared == nil, visiblePeer == nil else { return }
        let controller = UIHostingController(rootView: Chat(model: model, peer: peer))
        mount(controller, below: lobby.view)
        controller.view.accessibilityElementsHidden = true
        controller.view.isUserInteractionEnabled = false
        prepared = (model.person, peer, controller)
    }

    private func mount(_ child: UIViewController, below sibling: UIView? = nil) {
        addChild(child)
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        child.view.backgroundColor = UIColor(Color.telegramPanel)
        if let sibling { view.insertSubview(child.view, belowSubview: sibling) }
        else { view.addSubview(child.view) }
        child.didMove(toParent: self)
        child.view.setNeedsLayout()
        child.view.layoutIfNeeded()
    }

    private func remove(_ child: UIViewController) {
        child.willMove(toParent: nil)
        child.view.removeFromSuperview()
        child.removeFromParent()
    }

    private func prepareExitWave(_ preparation: ExitWavePreparation) {
        guard preparation != .discard else { finishExitWave(); return }
        guard model.emergencyMode, visiblePeer == nil else { return }
        if exitWave == nil { warmExitWave() }
        if preparation == .captureActiveChats {
            exitWave?.frames.activeMode = snapshot(of: lobby.view, afterUpdates: false)
        }
    }

    private func warmExitWave() {
        let frames = EmergencyExitFrames()
        let host = UIHostingController(rootView: EmergencyExitWave(frames: frames) { [weak self, weak frames] in
            if self?.exitWave?.frames === frames { self?.finishExitWave() }
        })
        exitWave = (host, frames)
        mount(host, below: lobby.view)
        host.view.accessibilityElementsHidden = true
        host.view.isUserInteractionEnabled = false

        // Render the same Chats view with its ordinary filters behind the active list.
        // The model keeps the active recipients until the user confirms.
        DispatchQueue.main.async { [weak self, weak frames] in
            guard let self, let frames, self.exitWave?.frames === frames else { return }
            let preview = self.makeLobby(previewingExit: true)
            preview.view.accessibilityElementsHidden = true
            preview.view.isUserInteractionEnabled = false
            self.mount(preview, below: self.lobby.view)
            frames.restoredChats = self.snapshot(of: preview.view, afterUpdates: true)
            self.remove(preview)
        }
    }

    private func beginExitWave(from source: CGRect) -> Bool {
        guard visiblePeer == nil, !source.isEmpty, let exitWave,
              exitWave.frames.activeMode?.size == view.bounds.size,
              exitWave.frames.restoredChats?.size == view.bounds.size else { return false }
        view.bringSubviewToFront(exitWave.host.view)
        lobby.view.accessibilityElementsHidden = true
        lobby.view.isUserInteractionEnabled = false
        exitWave.frames.source = source
        return true
    }

    private func finishExitWave() {
        guard let exitWave else { return }
        remove(exitWave.host)
        self.exitWave = nil
        lobby.view.accessibilityElementsHidden = false
        lobby.view.isUserInteractionEnabled = true
    }

    private func snapshot(of surface: UIView, afterUpdates: Bool) -> UIImage? {
        guard surface.window != nil, !surface.bounds.isEmpty else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(surface.traitCollection.displayScale, 2)
        format.opaque = true
        let rect = CGRect(origin: .zero, size: surface.bounds.size)
        var drewContent = false
        let image = UIGraphicsImageRenderer(size: rect.size, format: format).image { _ in
            drewContent = surface.drawHierarchy(in: rect, afterScreenUpdates: afterUpdates)
        }
        return drewContent ? image : nil
    }

    func show(peer: Person?, reduceMotion: Bool) {
        if !model.emergencyMode && exitWave?.frames.source == nil { finishExitWave() }
        guard peer != visiblePeer else { return }
        loadViewIfNeeded()
        finishExitWave()
        // Finish a step interrupted by a second action before changing children.
        if let animator {
            animator.stopAnimation(false)
            animator.finishAnimation(at: .end)
        }
        let width = view.bounds.width
        let animate = width > 0 && !reduceMotion && view.window != nil
        let parallax = CGAffineTransform(translationX: -width * 0.30, y: 0)
        let offRight = CGAffineTransform(translationX: width, y: 0)
        visiblePeer = peer

        if let peer {
            if let chat { remove(chat) }
            dim?.removeFromSuperview()
            let shade = UIView(frame: lobby.view.bounds)
            shade.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            shade.backgroundColor = .black
            shade.alpha = 0
            shade.isUserInteractionEnabled = false
            lobby.view.addSubview(shade)
            dim = shade

            let incoming: UIHostingController<Chat>
            if let prepared, prepared.account == model.person, prepared.peer == peer {
                incoming = prepared.controller
                self.prepared = nil
                incoming.view.transform = animate ? offRight : .identity
                view.bringSubviewToFront(incoming.view)
                incoming.view.accessibilityElementsHidden = false
                incoming.view.isUserInteractionEnabled = true
            } else {
                if let prepared { remove(prepared.controller); self.prepared = nil }
                incoming = UIHostingController(rootView: Chat(model: model, peer: peer))
                mount(incoming)
            }
            chat = incoming
            lobby.view.accessibilityElementsHidden = true
            lobby.view.isUserInteractionEnabled = false
            incoming.view.transform = animate ? offRight : .identity
            animateLayers(animate) {
                incoming.view.transform = .identity
                self.lobby.view.transform = animate ? parallax : .identity
                shade.alpha = animate ? 0.10 : 0
            }
        } else if let outgoing = chat {
            outgoing.view.isUserInteractionEnabled = false
            outgoing.view.accessibilityElementsHidden = true
            animateLayers(animate) {
                outgoing.view.transform = animate ? offRight : .identity
                self.lobby.view.transform = .identity
                self.dim?.alpha = 0
            } completion: {
                self.remove(outgoing)
                self.chat = nil
                self.dim?.removeFromSuperview()
                self.lobby.view.accessibilityElementsHidden = false
                self.lobby.view.isUserInteractionEnabled = true
            }
        }
    }

    private func animateLayers(_ enabled: Bool, animations: @escaping () -> Void,
                               completion: @escaping () -> Void = {}) {
        guard enabled else { animations(); completion(); return }
        // Keep Telegram's two-layer spatial movement; finish the visible
        // travel in a fixed window rather than waiting on UIKit’s spring tail.
        let timing = UICubicTimingParameters(controlPoint1: CGPoint(x: 0.16, y: 0.83),
                                             controlPoint2: CGPoint(x: 0.22, y: 1))
        let next = UIViewPropertyAnimator(duration: 0.30 * 5, timingParameters: timing)
        next.addAnimations(animations)
        next.addCompletion { [weak self] _ in
            self?.animator = nil
            completion()
        }
        animator = next
        // The views already have their initial geometry; don't enqueue a
        // separate idle turn between the tap and submitting movement.
        next.startAnimation()
    }
}
