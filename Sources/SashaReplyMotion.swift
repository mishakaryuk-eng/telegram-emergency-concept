import SwiftUI
import UIKit

enum SashaReplyMotion {
    static let phrase = "bro… I’m on my way"
    static let duration = 0.30
    static let xCurve = (0.23, 1.0, 0.32, 1.0)
    static let yCurve = (0.199194729136164, 0.01064453125, 0.279209370424597, 0.91025390625)
    static let scroll = Animation.timingCurve(yCurve.0, yCurve.1, yCurve.2, yCurve.3, duration: duration)

    static func selector(_ t: Double) -> Double {
        if t <= 0 { return 1 }
        if t < 0.18 { return 1 - t / 0.18 }
        if t >= 0.68 { return 0 }
        let u = t - 0.18
        return (-1 / 0.18) * sin(u * 2 * .pi) / (exp(10 * u) * 2 * .pi)
    }
    static func ease(_ x: Double, _ c: (Double, Double, Double, Double)) -> CGFloat {
        func cubic(_ a: Double, _ b: Double, _ t: Double) -> Double {
            3 * (1-t) * (1-t) * t * a + 3 * (1-t) * t * t * b + t*t*t
        }
        let x = min(max(x,0),1)
        var lo = 0.0, hi = 1.0
        for _ in 0..<18 {
            let t = (lo+hi)/2
            if cubic(c.0,c.2,t) < x { lo = t } else { hi = t }
        }
        return CGFloat(cubic(c.1,c.3,(lo+hi)/2))
    }
}

struct SashaReveal: View {
    let epoch: Date
    private let letters = Array(SashaReplyMotion.phrase)
    private let advance: [CGFloat] = {
        let f = UIFont.systemFont(ofSize: 17)
        let letters = Array(SashaReplyMotion.phrase)
        return letters.indices.map { (String(letters.prefix($0)) as NSString).size(withAttributes: [.font:f]).width }
    }()
    var body: some View {
        TimelineView(.animation) { tick in
            let time = tick.date.timeIntervalSince(epoch)
            if time >= 1.13 {
                Text(SashaReplyMotion.phrase).font(.system(size: 17)).fixedSize()
            } else {
                ZStack(alignment: .leading) {
                    Text(SashaReplyMotion.phrase).font(.system(size: 17)).fixedSize().hidden()
                    ForEach(letters.indices, id: \.self) { i in
                        let p = SashaReplyMotion.selector(time - Double(i+1) * 0.025)
                        Text(String(letters[i])).font(.system(size: 17)).fixedSize()
                            .scaleEffect(x: 1, y: 1 - 0.22 * p)
                            .rotationEffect(.degrees(12 * p))
                            .opacity(min(max(1-p, 0), 1))
                            .blur(radius: 10 * max(p,0))
                            .offset(x: advance[i], y: 32*p)
                    }
                }
            }
        }
        .foregroundStyle(.black)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SashaBubbleFlight: View {
    let epoch: Date
    let from: CGRect
    let target: CGRect
    let message: Message
    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 60)) { tick in
                let t = tick.date.timeIntervalSince(epoch) / SashaReplyMotion.duration
                let dx = SashaReplyMotion.ease(t, SashaReplyMotion.xCurve)
                let dy = SashaReplyMotion.ease(t, SashaReplyMotion.yCurve)
                let tx = from.minX + (target.minX + 12 - from.minX) * dx
                let ty = from.midY + (target.midY - from.midY) * dy
                ZStack(alignment: .topLeading) {
                    Bubble(outgoing: true)
                        .frame(width: target.width, height: target.height)
                        .opacity(min(max(t * 2.5, 0),1))
                        .position(x: tx - 12 + target.width/2, y: ty)
                    Canvas { context, _ in
                        context.draw(Text(message.text).font(.system(size: 17)).foregroundStyle(.black),
                                     at: CGPoint(x: tx, y: ty), anchor: .leading)
                    }
                    TimeMark(time: message.time, outgoing: true, read: false).fixedSize()
                        .opacity(min(max((t - 0.35) * 2.1, 0),1))
                        .padding(.trailing, 16)
                        .frame(width: target.width, alignment: .trailing)
                        .position(x: tx - 12 + target.width/2, y: ty + 2.4)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
