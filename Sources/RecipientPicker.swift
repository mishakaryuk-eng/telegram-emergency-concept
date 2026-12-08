import SwiftUI
import UIKit

/// The alert reads this anchor in its own coordinate space, including after the keyboard appears.
struct RecipientButtonAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

/// Keep the content laid out at its final size. A single compositor mask
/// expands from the source button; text, glass and scrolling do not relayout
/// or render a new shadow on every geometry tick.
struct RecipientMorphHost: UIViewControllerRepresentable {
    let content: RecipientPicker
    let button: CGSize
    let verticalCorrection: CGFloat
    let active: Bool
    let reduceMotion: Bool

    func makeUIViewController(context: Context) -> RecipientMorphController {
        RecipientMorphController(content: content)
    }

    func updateUIViewController(_ controller: RecipientMorphController, context: Context) {
        controller.update(content: content, button: button, correction: verticalCorrection,
                          active: active, reduceMotion: reduceMotion)
    }
}

@MainActor final class RecipientMorphController: UIViewController {
    private let host: UIHostingController<RecipientPicker>
    private let shape = CAShapeLayer()
    private let surface = UIView()
    private let fill = UIView()
    private let backdrop = UIView()
    private var button: CGSize = .zero
    private var correction: CGFloat = 0
    private var active = false
    private var lastBounds: CGRect = .zero

    init(content: RecipientPicker) {
        host = UIHostingController(rootView: content)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        surface.backgroundColor = .clear
        fill.backgroundColor = .white
        fill.alpha = 0
        fill.isUserInteractionEnabled = false
        surface.addSubview(fill)
        surface.layer.mask = shape
        backdrop.backgroundColor = .clear
        backdrop.layer.shadowColor = UIColor.black.cgColor
        backdrop.layer.shadowRadius = 13
        backdrop.layer.shadowOffset = CGSize(width: 0, height: 7)
        backdrop.layer.shadowOpacity = 0
        view.addSubview(backdrop)
        view.addSubview(surface)
        addChild(host)
        host.view.backgroundColor = .clear
        host.view.alpha = 0
        surface.addSubview(host.view)
        host.didMove(toParent: self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds != lastBounds, !view.bounds.isEmpty else { return }
        lastBounds = view.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surface.frame = view.bounds
        backdrop.frame = view.bounds
        shape.frame = surface.bounds
        fill.frame = surface.bounds
        host.view.frame = surface.bounds
        let path = mask(open: active)
        shape.path = path
        backdrop.layer.shadowPath = path
        CATransaction.commit()
    }

    func update(content: RecipientPicker, button: CGSize, correction: CGFloat,
                active: Bool, reduceMotion: Bool) {
        loadViewIfNeeded()
        host.rootView = content
        let previous = self.active
        self.button = button
        self.correction = correction
        self.active = active
        surface.isUserInteractionEnabled = active
        surface.accessibilityElementsHidden = !active
        let toPath = mask(open: active)
        if previous == active {
            // While opening or closing, updates from a draft selection must
            // not interrupt the animation already running on the mask.
            if shape.animation(forKey: "disclosure") == nil {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                shape.path = toPath
                backdrop.layer.shadowPath = toPath
                surface.alpha = active ? 1 : 0
                CATransaction.commit()
            }
            return
        }
        let fromPath = shape.presentation()?.path ?? mask(open: previous)
        let duration = reduceMotion ? 0 : (active ? 0.29 : 0.20) * 5
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.path = toPath
        backdrop.layer.shadowPath = toPath
        backdrop.layer.shadowOpacity = active ? 0.20 : 0
        CATransaction.commit()
        if duration == 0 {
            shape.removeAnimation(forKey: "disclosure")
            surface.alpha = active ? 1 : 0
            host.view.alpha = active ? 1 : 0
            fill.alpha = active ? 1 : 0
            return
        }
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 0.70, 0.30, 1)
        func animate(_ layer: CALayer, key: String, from: Any?, to: Any?) {
            let animation = CABasicAnimation(keyPath: key)
            animation.fromValue = from
            animation.toValue = to
            animation.duration = duration
            animation.timingFunction = timing
            layer.add(animation, forKey: "disclosure")
        }
        animate(shape, key: "path", from: fromPath, to: toPath)
        animate(backdrop.layer, key: "shadowPath", from: fromPath, to: toPath)
        surface.alpha = 1
        UIView.animate(withDuration: (active ? 0.18 : 0.14) * 5, delay: 0,
                       options: [.beginFromCurrentState, .curveEaseOut, .allowUserInteraction]) {
            self.host.view.alpha = active ? 1 : 0
            self.fill.alpha = active ? 1 : 0
        }
        if !active {
            UIView.animate(withDuration: duration, delay: 0, options: [.beginFromCurrentState, .curveEaseIn]) {
                self.surface.alpha = 0
            }
        }
    }

    private func mask(open: Bool) -> CGPath {
        let area = surface.bounds
        let sourceW = max(1, button.width), sourceH = max(1, button.height)
        let frame = open ? area : CGRect(x: area.maxX - sourceW, y: correction, width: sourceW, height: sourceH)
        return UIBezierPath(roundedRect: frame, cornerRadius: open ? 26 : sourceH / 2).cgPath
    }
}

struct RecipientPicker: View {
    let contacts: [Person]
    @Binding var draft: [Person]
    let active: Bool
    let cancel: () -> Void
    let done: () -> Void
    @State private var query = ""
    @State private var armedTag: Person?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // EditableTokenListNode uses the day theme's selection stroke at 25% opacity.
    private let tokenFill = Color(rgb: 0xc7c7cc).opacity(0.25)
    private var results: [Person] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return contacts.filter { term.isEmpty || $0.name.localizedCaseInsensitiveContains(term) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                VStack(spacing: 1) {
                    Text("Add People").font(.system(size: 17, weight: .semibold))
                    Text("\(draft.count) selected · Timer paused").font(.system(size: 12)).foregroundStyle(Color.telegramGrey)
                        .monospacedDigit()
                }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                HStack {
                    Button(action: cancel) {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold))
                            .frame(width: 36, height: 36)
                    }.buttonStyle(TelegramGlassButtonStyle(shape: Circle()))
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        .accessibilityLabel("Close without saving").accessibilityIdentifier("close-people")
                    Spacer()
                    Button(action: done) {
                        Text("Done").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 15).frame(height: 36)
                    }.buttonStyle(TelegramGlassButtonStyle(shape: Capsule(), tinted: true))
                        .frame(minHeight: 44).accessibilityIdentifier("done-people")
                }
            }.padding(.horizontal, 10).padding(.top, 8)

            TokenFlow {
                ForEach(draft) { person in
                    Button { handleTag(person) } label: {
                        HStack(spacing: 1) {
                            ZStack {
                                Avatar(person: person, size: 28)
                                if armedTag == person {
                                    Circle().fill(Color.telegramBlue)
                                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                }
                            }.frame(width: 28, height: 28)
                            Text(person.name).font(.system(size: 15)).lineLimit(1)
                        }.padding(.trailing, 9).background(armedTag == person ? Color.telegramBlue : tokenFill, in: Capsule())
                            .foregroundStyle(armedTag == person ? Color.white : Color.black)
                    }.buttonStyle(.plain)
                        .accessibilityLabel(armedTag == person ? "Remove " + person.name : person.name + ", selected")
                        .accessibilityAction(named: "Remove") { toggle(person) }
                        .accessibilityIdentifier("tag-" + person.rawValue)
                }
                TokenSearch(text: $query, deleteEmpty: { if let p = draft.last { handleTag(p) } })
                    .padding(.leading, 4)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background {
                GeometryReader { geo in
                    Color.clear.glassEffect(.telegramInteractivePanel, in: .rect(cornerRadius: min(44, geo.size.height) / 2))
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
            .onChange(of: query) { _,_ in armedTag = nil }

            if results.isEmpty {
                Text("No people found").font(.system(size: 15)).foregroundStyle(Color.telegramGrey)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(results) { person in
                            Button { toggle(person); if !query.isEmpty { query = "" } } label: {
                                HStack(spacing: 10) {
                                    ZStack {
                                        Circle().strokeBorder(Color(rgb: 0xc8c7cc), lineWidth: 1.4)
                                        if draft.contains(person) {
                                            Circle().fill(Color.telegramBlue)
                                            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                                        }
                                    }.frame(width: 21, height: 21)
                                    Avatar(person: person, size: 37)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(person.name).font(.system(size: 16, weight: .medium))
                                        Text(person.presence).font(.system(size: 13))
                                            .foregroundStyle(person.presence == "online" ? Color.telegramBlue : Color.telegramGrey)
                                    }
                                    Spacer(minLength: 0)
                                }.padding(.horizontal, 15).frame(height: 52).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityIdentifier("select-" + person.rawValue)
                                .accessibilityAddTraits(draft.contains(person) ? .isSelected : [])
                                .overlay(alignment: .bottomLeading) {
                                    if person != results.last {
                                        Rectangle().fill(Color(rgb: 0xc8c7cc).opacity(0.65))
                                            .frame(height: 0.5).padding(.leading, 94).padding(.trailing, 12)
                                    }
                                }
                        }
                    }
                }.scrollDismissesKeyboard(.interactively)
                    .accessibilityIdentifier("people-list")
            }
        }
        .foregroundStyle(.black).padding(.bottom, 8)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, cancel)
        .onChange(of: active) { _, isOpen in
            if !isOpen { query = ""; armedTag = nil }
        }
    }
    private func toggle(_ person: Person) {
        withAnimation(reduceMotion ? nil : EmergencyMotion.selection) {
            if let i = draft.firstIndex(of: person) { draft.remove(at: i) }
            else { draft.append(person) }
            armedTag = nil
        }
    }
    private func handleTag(_ person: Person) {
        if armedTag == person { toggle(person) } else { armedTag = person }
    }
}

/// The query follows the last token onto a new line when it no longer fits.
private struct TokenFlow: Layout {
    let gap: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 280
        return CGSize(width: width, height: positions(width: width, subviews: subviews).last?.maxY ?? 28)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let boxes = positions(width: bounds.width, subviews: subviews)
        for (view, box) in zip(subviews, boxes) {
            view.place(at: CGPoint(x: bounds.minX + box.minX, y: bounds.minY + box.midY), anchor: .leading,
                       proposal: ProposedViewSize(width: box.width, height: box.height))
        }
    }
    private func positions(width: CGFloat, subviews: Subviews) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0
        return subviews.indices.map { index in
            let input = index == subviews.count - 1
            let minimum = input ? min(width, 108) : min(width, subviews[index].sizeThatFits(.unspecified).width.rounded(.up))
            if x > 0 && x + minimum > width { x = 0; y += 28 + gap }
            let length = input ? max(1, width - x) : minimum
            let box = CGRect(x: x, y: y, width: length, height: 28)
            x += length + gap
            return box
        }
    }
}

private final class TokenInput: UITextField {
    var onEmptyDelete: (() -> Void)?
    override func deleteBackward() {
        if (text ?? "").isEmpty { onEmptyDelete?() } else { super.deleteBackward() }
    }
}
private struct TokenSearch: UIViewRepresentable {
    @Binding var text: String
    let deleteEmpty: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(owner: self) }
    func makeUIView(context: Context) -> TokenInput {
        let f = TokenInput()
        f.placeholder = "Search people"
        f.accessibilityLabel = "Search people"
        f.accessibilityIdentifier = "people-search"
        f.font = .systemFont(ofSize: 15)
        f.autocorrectionType = .no
        f.autocapitalizationType = .none
        f.returnKeyType = .done
        f.delegate = context.coordinator
        f.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return f
    }
    func updateUIView(_ f: TokenInput, context: Context) {
        context.coordinator.owner = self
        if f.text != text { f.text = text }
        f.onEmptyDelete = deleteEmpty
    }
    final class Coordinator: NSObject, UITextFieldDelegate {
        var owner: TokenSearch
        init(owner: TokenSearch) { self.owner = owner }
        @objc func changed(_ f: UITextField) { owner.text = f.text ?? "" }
        func textFieldShouldReturn(_ textField: UITextField) -> Bool { textField.resignFirstResponder(); return true }
    }
}
