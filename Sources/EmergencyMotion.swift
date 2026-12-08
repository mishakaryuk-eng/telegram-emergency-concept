import SwiftUI
import UIKit

enum EmergencyMotion {
    static let dialog = Animation.easeOut(duration: 0.24 * 5)
    // AlertComponent.animateIn/Out and Display's 0.4 s spring timing.
    static let confirmationFade = Animation.linear(duration: 0.20 * 5)
    static let confirmationScale = Animation.timingCurve(0.380, 0.700, 0.125, 1, duration: 0.40 * 5)
    static let confirmedExit = Animation.linear(duration: 0.08 * 5)
    // Telegram Display/NavigationTransitionSpring: noninteractive response 0.3, damping ratio 1.
    static let chatNavigation = Animation.spring(duration: 0.30, bounce: 0)
    // This short inline morph is not Telegram’s full-screen contact sheet.
    static let recipients = Animation.timingCurve(0.16, 0.85, 0.22, 1, duration: 0.27 * 5)
    static let closeRecipients = Animation.easeInOut(duration: 0.20 * 5)
    static let selection = Animation.spring(duration: 0.25 * 5, bounce: 0.03)
    static let touchDown = Animation.timingCurve(0.20, 0.80, 0.20, 1, duration: 0.11)
    static let touchUp = Animation.spring(duration: 0.31, bounce: 0.06)
    static let lap: CFTimeInterval = 5
    static let pulse: CFTimeInterval = 1
}

extension Glass {
    // GlassBackgroundView.TintColor.nativeEffect for a light, interactive panel.
    static var telegramInteractivePanel: Glass {
        .regular.tint(.white.opacity(0.10)).interactive()
    }
}

/// Cancel, Add People, Done, the cross, Edit, Add Story and New Message. In Telegram iOS these are
/// GlassBarButtonComponent. On iOS 26 its GlassBackgroundView builds a native UIGlassEffect with
/// `isInteractive` switched on (`isInteractive: component.isEnabled`) and draws no rim, no gradient and
/// no shadow of its own: `shadowView` and `foregroundView` exist only in the custom, pre-iOS 26 path.
/// So this style is the system glass with Telegram's tint. The press, the hold and the release belong to
/// the system, so there is no scale or animation of ours here.
/// Tints, GlassBackgroundComponent.swift, `TintColor.nativeEffect`: the panel kind is regular glass with
/// white 0.1 in a light theme; the tinted kind is regular glass with the button colour at full alpha.
/// The app theme is the light day theme, so `onDark` does not change the glass: the dimming behind the
/// Emergency alert is not a dark theme. The parameter stays so that call sites do not change.
struct TelegramGlassButtonStyle<Surface: InsettableShape>: ButtonStyle {
    let shape: Surface
    var tinted = false
    var onDark = false
    @Environment(\.isEnabled) private var enabled

    init(shape: Surface, tinted: Bool = false, onDark: Bool = false) {
        self.shape = shape
        self.tinted = tinted
        self.onDark = onDark
    }

    func makeBody(configuration: Configuration) -> some View {
        let glass: Glass = tinted ? .regular.tint(.telegramBlue) : .regular.tint(.white.opacity(0.10))
        return configuration.label
            .contentShape(shape)
            .glassEffect(glass.interactive(enabled), in: shape)
    }
}

/// Standalone adaptation of Telegram iOS ButtonComponent’s opaque .glass style
/// (GPL-2.0; see COPYING and Motion-References.md), as used by JoinLinkPreview.
private enum TelegramPrimaryArtwork {
    static let rim: UIImage = {
        let bands: [(CGFloat, CGFloat)] = [(0.5, 0.5), (0.83, 0.38), (1.17, 0.255), (1.5, 0.14), (2, 0.06), (3, 0.041), (4.5, 0.023), (6, 0.008)]
        let size = CGSize(width: 85, height: 52)
        let bounds = CGRect(origin: .zero, size: size)
        return UIGraphicsImageRenderer(size: size).image { renderer in
            let root = CALayer()
            root.frame = bounds
            var previous: CGFloat = 0
            for (depth, target) in bands.reversed() {
                let band = CALayer()
                band.frame = bounds
                band.cornerRadius = size.height / 2
                band.cornerCurve = .continuous
                band.borderWidth = depth
                band.borderColor = UIColor(white: 1, alpha: max(0, 1 - (1 - target) / (1 - previous))).cgColor
                root.insertSublayer(band, at: 0)
                previous = target
            }
            let cg = renderer.cgContext
            root.render(in: cg)
            let radius = size.height / 2
            let left = (0...16).map { radius * CGFloat($0) / 16 }
            let offsets = left + left.reversed().map { size.width - $0 }
            let colors = (left + left.reversed()).map { x in
                let t = (radius - x) / radius
                return UIColor(white: 1, alpha: pow(sqrt(max(0, 1 - t * t)), 3)).cgColor
            }
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: offsets.map({ $0 / size.width })) {
                cg.setBlendMode(.destinationIn)
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: 0), options: [])
            }
        }
    }()
}

// MARK: - Telegram touch effect for the large button

/// Port of GlassHighlightGestureRecognizer and TouchEffect
/// (Telegram-iOS, GlassBackgroundComponent/Sources/TouchEffect.swift, commit 4334a02).
/// Telegram tracks the finger separately from the tap: the effect starts on touch down,
/// follows the finger outside the button and ends on release or system cancel, while
/// the action is a UIButton `.touchUpInside`.
struct TelegramTouchState: Equatable {
    var tracking = false
    var location = CGPoint.zero
    var stretch = CGPoint.zero
}

enum TelegramTouchEffect {
    /// ButtonComponent: `glassHighlightRecognizer.pressedScale = 1.05`.
    static let pressedScale: CGFloat = 1.05
    /// TouchEffect.Parameters.liftOn / liftOff: CASpringAnimation, initial velocity 0.
    /// Damping ratio 0.71 on touch down (about 4 % overshoot) and 0.36 on release (about 30 % overshoot).
    static let liftOn = Animation.interpolatingSpring(mass: 1.36, stiffness: 568, damping: 39.7, initialVelocity: 0)
    static let liftOff = Animation.interpolatingSpring(mass: 2.0, stiffness: 460, damping: 21.8, initialVelocity: 0)
    /// updateRadialHighlight: opacity 0.1, 300 × 300, 0.12 s easeOut in and 0.22 s easeInEaseOut out.
    static let highlightOpacity = 0.1
    static let highlightDiameter: CGFloat = 300
    static let highlightIn = Animation.easeOut(duration: 0.12)
    static let highlightOut = Animation.easeInOut(duration: 0.22)

    struct Transform {
        var scaleX: CGFloat = 1
        var scaleY: CGFloat = 1
        var dx: CGFloat = 0
        var dy: CGFloat = 0
    }

    /// TouchEffect.currentTransform for `pressedScale != nil`. While the finger moves, the
    /// button stretches along the movement and shifts by up to 24 pt. Translation is applied
    /// after the scale, as in the CATransform3D `m41` / `m42`.
    static func transform(for touch: TelegramTouchState, size: CGSize) -> Transform {
        guard touch.tracking else { return Transform() }
        let width = max(1, size.width), height = max(1, size.height)
        let aspect = width / height
        let base = pressedScale
        let adjustedX = touch.stretch.x / aspect
        let length = hypot(adjustedX, touch.stretch.y)
        guard length != 0 else { return Transform(scaleX: base, scaleY: base) }
        let nx = adjustedX / length, ny = touch.stretch.y / length
        let k = -1 / ((length / height) / (5 * aspect) + 1) + 1
        let additionalMaxScale = (height + 16 / aspect) / height - 1
        let t = additionalMaxScale * k * aspect
        let maxOffset: CGFloat = 24
        if abs(nx) > abs(ny) {
            let diff = abs(nx) - abs(ny)
            return Transform(scaleX: base * (1 + t * diff), scaleY: base / (1 + t * diff),
                             dx: nx * maxOffset * k, dy: ny * maxOffset * k)
        } else {
            let diff = abs(ny) - abs(nx)
            return Transform(scaleX: base / (1 + t * diff), scaleY: base * (1 + t * diff),
                             dx: nx * maxOffset * k, dy: ny * maxOffset * k)
        }
    }
}

/// Same configuration as Telegram's recognizer: it never cancels touches, never delays them,
/// recognizes together with other recognizers and cannot be prevented by them.
final class TelegramTouchRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var onChange: (TelegramTouchState) -> Void = { _ in }
    private var current = TelegramTouchState()
    private var initial: CGPoint?

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        delegate = self
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        requiresExclusiveTouchType = false
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    override func reset() { finish() }

    private func finish() {
        initial = nil
        guard current.tracking else { return }
        current = TelegramTouchState(tracking: false, location: current.location, stretch: .zero)
        onChange(current)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let view, let touch = touches.first else { return }
        let point = touch.location(in: view)
        initial = point
        current = TelegramTouchState(tracking: true, location: point, stretch: .zero)
        onChange(current)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard current.tracking, let view, let touch = touches.first, let initial else { return }
        let point = touch.location(in: view)
        current.location = point
        current.stretch = CGPoint(x: point.x - initial.x, y: point.y - initial.y)
        onChange(current)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finish() }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish() }
}

/// UIControl with `.touchUpInside`, like the button under ButtonComponent. The action fires
/// only on release inside the button; a drag out and release outside, or a system cancel, does not call it.
final class TelegramTouchControl: UIControl {
    let recognizer = TelegramTouchRecognizer(target: nil, action: nil)
    var onActivate: () -> Void = {}

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isExclusiveTouch = true
        isAccessibilityElement = true
        accessibilityTraits = .button
        addGestureRecognizer(recognizer)
        addTarget(self, action: #selector(activated(_:event:)), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { nil }
    override func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        onActivate()
        return true
    }
    @objc private func activated(_ control: UIControl, event: UIEvent) {
        guard isEnabled, let finger = event.touches(for: self)?.first,
              bounds.contains(finger.location(in: self)) else { return }
        onActivate()
    }
}

struct TelegramTouchSurface: UIViewRepresentable {
    let title: String
    var isEnabled: Bool
    var onChange: (TelegramTouchState) -> Void
    var onActivate: () -> Void

    func makeUIView(context: Context) -> TelegramTouchControl { TelegramTouchControl() }
    func updateUIView(_ view: TelegramTouchControl, context: Context) {
        view.accessibilityLabel = title
        view.accessibilityIdentifier = "send-alert"
        view.accessibilityTraits = isEnabled ? .button : [.button, .notEnabled]
        view.isEnabled = isEnabled
        view.recognizer.isEnabled = isEnabled
        view.recognizer.onChange = onChange
        view.onActivate = onActivate
    }
}

/// Large Send Now: ButtonComponent `.glass` as in JoinLinkPreview (52 pt), with the touch effect of
/// TouchEffect.swift. The hit area stays in place while the visual part scales and stretches.
/// Disabled: the capsule keeps its colour and only the title drops to 0.7, as in
/// ButtonComponent (`contentAlpha = 0.7` for `tintWhenDisabled`).
struct TelegramPrimaryButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var touch = TelegramTouchState()

    var body: some View {
        GeometryReader { geo in
            let move = reduceMotion ? TelegramTouchEffect.Transform() : TelegramTouchEffect.transform(for: touch, size: geo.size)
            ZStack {
                Capsule()
                    .fill(Color.telegramBlue)
                    .overlay {
                        let rim = Image(uiImage: TelegramPrimaryArtwork.rim).resizable(capInsets: .init(top: 0, leading: 42, bottom: 0, trailing: 42), resizingMode: .stretch)
                        ZStack {
                            rim.blendMode(.overlay).opacity(0.75)
                            rim.opacity(0.17)
                        }.allowsHitTesting(false)
                    }
                    .overlay { Capsule().strokeBorder(.black.opacity(0.1), lineWidth: 1 / max(displayScale, 1)) }
                    .compositingGroup()
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .opacity(enabled ? 1 : 0.7)
            }
            .background {
                Image(uiImage: Self.shadow)
                    .resizable(capInsets: .init(top: 74, leading: 74, bottom: 73, trailing: 73), resizingMode: .stretch)
                    .frame(width: geo.size.width + 96, height: geo.size.height + 96)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .overlay { highlight.clipShape(Capsule()).allowsHitTesting(false).accessibilityHidden(true) }
            .scaleEffect(x: move.scaleX, y: move.scaleY)
            .offset(x: move.dx, y: move.dy)
            .animation(touch.tracking ? TelegramTouchEffect.liftOn : TelegramTouchEffect.liftOff, value: touch.tracking)
            .accessibilityHidden(true)
            .overlay {
                TelegramTouchSurface(title: title, isEnabled: enabled, onChange: { touch = $0 }, onActivate: action)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .frame(height: 52)
    }

    /// ButtonComponent.updateGlassEffect for `.glass` with an opaque colour:
    /// `generateLegacyShadowImage(cornerRadius:, shadowInset: 48, shadowIntensity: 0.18, shadowBlur: 64)`.
    /// A soft shadow 1 pt below, cut out under the capsule. It sits inside the pressed
    /// transform, so it scales and stretches with the button. The image is 52 pt tall, as is the button.
    private static let shadow: UIImage = {
        let inset: CGFloat = 48, radius: CGFloat = 26, innerInset: CGFloat = 0.5
        let side = inset * 2 + radius * 2
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { renderer in
            let cg = renderer.cgContext
            let rect = CGRect(x: inset + innerInset, y: inset + innerInset,
                              width: side - inset * 2 - innerInset * 2, height: side - inset * 2 - innerInset * 2)
            cg.setFillColor(UIColor.black.cgColor)
            cg.setShadow(offset: CGSize(width: 0, height: 1), blur: 64, color: UIColor(white: 0, alpha: 0.18).cgColor)
            cg.fillEllipse(in: rect)
            cg.setShadow(offset: .zero, blur: 0, color: nil)
            cg.setBlendMode(.copy)
            cg.setFillColor(UIColor.clear.cgColor)
            cg.fillEllipse(in: rect)
        }
    }()

    /// Radial white highlight under the finger. The position follows the finger without animation,
    /// only the opacity animates.
    private var highlight: some View {
        let d = TelegramTouchEffect.highlightDiameter
        return RadialGradient(stops: Self.highlightStops, center: .center, startRadius: 0, endRadius: d / 2)
            .frame(width: d, height: d)
            .position(touch.location)
            .transaction { $0.animation = nil }
            .opacity(touch.tracking ? TelegramTouchEffect.highlightOpacity : 0)
            .animation(touch.tracking ? TelegramTouchEffect.highlightIn : TelegramTouchEffect.highlightOut, value: touch.tracking)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// radialHighlightLayer colours: white at the centre, 0.5 at half the radius, then an
    /// ease-in-out fade to 0 at the edge (smoothstep stands in for `bezierPoint(0.42, 0, 0.58, 1)`).
    private static let highlightStops: [Gradient.Stop] = {
        var stops = [Gradient.Stop(color: .white, location: 0)]
        for i in 1..<8 {
            let step = CGFloat(i - 1) / 6
            let eased = step * step * (3 - 2 * step)
            stops.append(.init(color: .white.opacity(0.5 * (1 - eased)), location: 0.5 + 0.5 * step))
        }
        return stops
    }()
}

// MARK: - Telegram highlight button for the in-bubble action

/// A regular UIView receives the initial touch immediately, then yields to the chat's
/// scroll view. UIKit sends touchesCancelled when its pan recognizer takes over.
final class TelegramHighlightView: UIView {
    var onHighlight: (Bool) -> Void = { _ in }
    var onActivate: () -> Void = {}
    private weak var finger: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard finger == nil, let touch = touches.first else { return }
        finger = touch
        onHighlight(true)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger) else { return }
        let inside = bounds.contains(finger.location(in: self))
        self.finger = nil
        onHighlight(false)
        if inside { onActivate() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger) else { return }
        self.finger = nil
        onHighlight(false)
    }
}

struct TelegramHighlightSurface: UIViewRepresentable {
    var onHighlight: (Bool) -> Void
    var onActivate: () -> Void

    func makeUIView(context: Context) -> TelegramHighlightView { TelegramHighlightView() }
    func updateUIView(_ view: TelegramHighlightView, context: Context) {
        view.onHighlight = onHighlight
        view.onActivate = onActivate
    }
}

/// The in-bubble action: ChatMessageAttachedContentButtonNode. On highlight the node scales to
/// `(width - 10) / width` over 0.15 s; on release it goes back to 1 over 0.25 s from wherever it is,
/// both easeInEaseOut. The visible capsule is 40 pt in a 44 pt hit area, as agreed for this concept.
struct TelegramAttachedButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var highlighted = false

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let scale = highlighted && !reduceMotion ? max(0, (width - 10) / width) : 1
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.telegramBlue)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(Color.telegramBlue.opacity(0.10), in: Capsule())
                .scaleEffect(scale)
                .animation(reduceMotion ? nil : .easeInOut(duration: highlighted ? 0.15 : 0.25), value: highlighted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    TelegramHighlightSurface(onHighlight: { highlighted = $0 }, onActivate: action)
                }
        }
        .frame(height: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}

/// Disable delayed delivery on the nearest scroll view without changing pan cancellation.
/// Put this in `.background` of the content of a ScrollView.
struct ImmediateScrollTouches: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { Probe() }
    func updateUIView(_ view: UIView, context: Context) {}

    final class Probe: UIView {
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }
        required init?(coder: NSCoder) { nil }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            var view = superview
            while let current = view {
                if let scroll = current as? UIScrollView { scroll.delaysContentTouches = false; return }
                view = current.superview
            }
        }
    }
}

struct AlertEdgeGlow: UIViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    func makeUIView(context: Context) -> PerimeterView { PerimeterView() }
    func updateUIView(_ uiView: PerimeterView, context: Context) {
        uiView.animated = !reduceMotion && scenePhase == .active
    }
}

/// Only compositor properties change during the animation. The two stretchable
/// alpha masks are made once. The wider profile moves its half-alpha contour by
/// exactly two physical pixels, regardless of the scale of the display.
final class PerimeterView: UIView {
    private let field = CALayer()
    private let lamp = CAGradientLayer()
    private let maskGroup = CALayer()
    private let inwardFalloff = CALayer()
    private let pulseExpansion = CALayer()
    private var lastBounds = CGRect.zero
    private var lastScale: CGFloat = 0
    var animated = true {
        didSet { if animated != oldValue { updateAnimations() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        let red = UIColor(Color.telegramRed)
        field.backgroundColor = red.withAlphaComponent(0.39).cgColor
        lamp.type = .radial
        lamp.startPoint = CGPoint(x: 0.5, y: 0.5)
        lamp.endPoint = CGPoint(x: 1, y: 1)
        lamp.colors = [0.66, 0.52, 0.21, 0].map { red.withAlphaComponent($0).cgColor }
        lamp.locations = [0, 0.27, 0.65, 1]
        field.addSublayer(lamp)
        maskGroup.addSublayer(inwardFalloff)
        maskGroup.addSublayer(pulseExpansion)
        field.mask = maskGroup
        layer.addSublayer(field)
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
        updateAnimations()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = max(1, traitCollection.displayScale)
        guard !bounds.isEmpty, bounds != lastBounds || scale != lastScale else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        field.frame = bounds
        maskGroup.frame = bounds
        inwardFalloff.frame = bounds
        pulseExpansion.frame = bounds
        let diameter = min(730, max(440, bounds.width * 1.55))
        lamp.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        if scale != lastScale {
            let masks = Self.masks(for: scale)
            for (layer, image) in [(inwardFalloff, masks.0), (pulseExpansion, masks.1)] {
                layer.contents = image
                layer.contentsScale = 1
                let cap = CGFloat(image.width - 1) / 2
                let side = CGFloat(image.width)
                layer.contentsCenter = CGRect(x: cap/side, y: cap/side, width: 1/side, height: 1/side)
            }
        }
        lastScale = scale
        lastBounds = bounds
        CATransaction.commit()
        updateAnimations()
    }

    private func updateAnimations() {
        guard !bounds.isEmpty else { return }
        lamp.removeAnimation(forKey: "lap")
        pulseExpansion.removeAnimation(forKey: "breathing")
        let r = min(52, bounds.width / 2, bounds.height / 2)
        let w = bounds.width, h = bounds.height
        let start = CGPoint(x: w/2, y: 0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lamp.position = start
        pulseExpansion.opacity = 0
        CATransaction.commit()
        guard animated, window != nil else { return }
        let path = UIBezierPath()
        path.move(to: start)
        path.addLine(to: CGPoint(x: w-r, y: 0))
        path.addArc(withCenter: CGPoint(x: w-r, y: r), radius: r, startAngle: -.pi/2, endAngle: 0, clockwise: true)
        path.addLine(to: CGPoint(x: w, y: h-r))
        path.addArc(withCenter: CGPoint(x: w-r, y: h-r), radius: r, startAngle: 0, endAngle: .pi/2, clockwise: true)
        path.addLine(to: CGPoint(x: r, y: h))
        path.addArc(withCenter: CGPoint(x: r, y: h-r), radius: r, startAngle: .pi/2, endAngle: .pi, clockwise: true)
        path.addLine(to: CGPoint(x: 0, y: r))
        path.addArc(withCenter: CGPoint(x: r, y: r), radius: r, startAngle: .pi, endAngle: 1.5 * .pi, clockwise: true)
        path.addLine(to: start)
        let lap = CAKeyframeAnimation(keyPath: "position")
        lap.path = path.cgPath
        lap.calculationMode = .paced
        lap.duration = EmergencyMotion.lap
        lap.repeatCount = .infinity
        lamp.add(lap, forKey: "lap")

        let pulse = CAKeyframeAnimation(keyPath: "opacity")
        pulse.values = [0, 1, 0]
        pulse.keyTimes = [0, 0.5, 1]
        let ease = CAMediaTimingFunction(controlPoints: 0.37, 0, 0.63, 1)
        pulse.timingFunctions = [ease, ease]
        pulse.duration = EmergencyMotion.pulse
        pulse.repeatCount = .infinity
        pulseExpansion.add(pulse, forKey: "breathing")
    }

    private static var cached: (CGFloat, CGImage, CGImage)?
    private static func masks(for scale: CGFloat) -> (CGImage, CGImage) {
        if let c = cached, c.0 == scale { return (c.1, c.2) }
        let cap = 116, side = 2*cap+1, radius = 52.0, sigma = 17.0
        let wideSigma = sigma + 2.0 / Double(scale) / sqrt(2 * log(2.0))
        var narrow = [UInt8](repeating: 0, count: side*side)
        var expansion = narrow
        for y in 0..<side {
            for x in 0..<side {
                let dx = abs(Double(x-cap)) - (Double(cap)-radius)
                let dy = abs(Double(y-cap)) - (Double(cap)-radius)
                let inward = max(0, radius - hypot(max(0,dx), max(0,dy)) - min(0,max(dx,dy)))
                let a = exp(-0.5 * pow(inward/sigma, 2))
                let b = exp(-0.5 * pow(inward/wideSigma, 2))
                narrow[y*side+x] = UInt8(clamping: Int((a*255).rounded()))
                let delta = a < 0.99999 ? (b-a)/(1-a) : 0
                expansion[y*side+x] = UInt8(clamping: Int((delta*255).rounded()))
            }
        }
        func image(_ alpha: [UInt8]) -> CGImage {
            let bytes = Data(alpha.flatMap { [$0,$0,$0,$0] })
            return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32,
                           bytesPerRow: side*4, space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                           provider: CGDataProvider(data: bytes as CFData)!, decode: nil,
                           shouldInterpolate: true, intent: .defaultIntent)!
        }
        let a = image(narrow), b = image(expansion)
        cached = (scale,a,b)
        return (a,b)
    }
}
