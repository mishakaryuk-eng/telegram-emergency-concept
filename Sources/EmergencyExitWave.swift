import DistortionWavesKit
import SwiftUI

enum ExitWavePreparation {
    case warmUp
    case captureActiveChats
    case discard
}

@MainActor final class EmergencyExitFrames: ObservableObject {
    @Published var activeMode: UIImage?
    @Published var restoredChats: UIImage?
    @Published var source: CGRect?
}

struct EmergencyExitWave: View {
    @ObservedObject var frames: EmergencyExitFrames
    let onFinish: () -> Void

    var body: some View {
        // The screenshots include Liquid Glass. Metal samples the images while the
        // original chat list stays live beneath the transition.
        DistortionWave(
            isRevealed: frames.source != nil,
            source: frames.source ?? .zero,
            style: Self.style,
            onFinish: onFinish
        ) {
            surface(frames.activeMode)
        } revealed: {
            surface(frames.restoredChats)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ViewBuilder private func surface(_ image: UIImage?) -> some View {
        if let image { Image(uiImage: image).resizable() }
        else { Color.telegramPanel }
    }

    private static let style: DistortionWaveStyle = {
        var style = DistortionWaveStyle.center
        style.palette = .single(.init(hex: UInt32(Color.telegramRedHex)))
        style.anticipation = 0.02
        style.gatherGlow = 0.7
        style.pull = 4
        style.travel = 1.24
        style.easing = .init(0.27, 0.65, 0.46, 1)
        style.linger = 0.14
        style.rimFade = 0.96
        style.hairlineLinger = 0.10
        style.hairlineFade = 0.86
        style.strength = 0.88
        style.rimStrength = 0.74
        style.cornerRadius = 60
        style.particleCount = 0
        style.particleLife = 0
        return style
    }()
}
