import SwiftUI

/// The light Telegram iOS AlertComponent layout and generic/destructive actions.
struct EmergencyExitConfirmation: View {
    let cancel: () -> Void
    let confirm: (CGRect) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var settled = false
    @State private var confirmFrame = CGRect.zero

    var body: some View {
        ZStack {
            Color.black.opacity(0.20)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: cancel)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Exit Emergency Mode?")
                        .font(.headline.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($titleFocused)
                    Text("You’ll see all your chats again.")
                        .font(.subheadline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 21)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { actions }
                    VStack(spacing: 8) { actions }
                }
                .buttonStyle(ExitConfirmationActionStyle())
                .padding([.horizontal, .bottom], 16)
            }
            .foregroundStyle(.black)
            .frame(width: 300)
            .glassEffect(.telegramInteractivePanel, in: .rect(cornerRadius: 35))
            .scaleEffect(reduceMotion || settled ? 1 : 1.15)
            .animation(EmergencyMotion.confirmationScale, value: settled)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, cancel)
            .onAppear {
                settled = true
                titleFocused = true
            }
        }
    }

    @ViewBuilder private var actions: some View {
        Button("Cancel", role: .cancel, action: cancel)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("cancel-exit-mode")
        Button("Exit Mode", role: .destructive) { confirm(confirmFrame) }
            .accessibilityIdentifier("confirm-exit-mode")
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { confirmFrame = $0 }
    }
}

private struct ExitConfirmationActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body)
            .foregroundStyle(configuration.role == .destructive ? Color.telegramRed : .black)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(.black.opacity(configuration.isPressed ? 0.035 : 0.10), in: Capsule())
            .contentShape(Capsule())
    }
}
