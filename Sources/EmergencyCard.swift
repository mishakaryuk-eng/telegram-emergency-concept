import MapKit
import SwiftUI

struct LocationPreview: View {
    let point: SharedPoint
    let imageSize: CGSize
    @State private var bitmap: UIImage?
    static let alertImageSize = CGSize(width: 350, height: 218)

    init(point: SharedPoint, imageSize: CGSize = ChatMapResources.chatSnapshotSize) {
        self.point = point
        self.imageSize = imageSize
        _bitmap = State(initialValue: ChatMapResources.cachedImage(point: point, size: imageSize))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.telegramPanel
                if let bitmap = bitmap ?? ChatMapResources.cachedImage(point: point, size: ChatMapResources.chatSnapshotSize) {
                    Image(uiImage: bitmap).resizable().scaledToFill()
                } else {
                    Text(String(format: "%.5f, %.5f", point.latitude, point.longitude))
                        .font(.footnote.monospacedDigit()).offset(y: 27)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height).clipped()
            .task(id: "\(point.latitude)/\(point.longitude)/\(Int(geo.size.width))") {
                guard geo.size.width > 0, bitmap == nil else { return }
                if let snapshot = await Self.snapshot(point, size: imageSize) {
                    bitmap = snapshot
                } else if imageSize != ChatMapResources.chatSnapshotSize, !Task.isCancelled {
                    bitmap = await Self.snapshot(point)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Shared location on the map")
    }

    // Both views use Telegram's snapshot code and the same coordinate.
    static func snapshot(_ point: SharedPoint, size: CGSize = ChatMapResources.chatSnapshotSize) async -> UIImage? {
        await ChatMapResources.image(point: point, size: size)
    }
}

struct EmergencyCard: View {
    let message: Message
    let point: SharedPoint
    let outgoing: Bool
    let read: Bool
    @State private var mapFailed = false
    var body: some View {
        VStack(spacing: 0) {
            LocationPreview(point: point).frame(height: 125)
                .clipShape(.rect(topLeadingRadius: 13, topTrailingRadius: 13))
                .padding(.horizontal, 4).padding(.top, 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(message.text).font(.body).foregroundStyle(.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
                TimeMark(time: message.time, outgoing: outgoing, read: read)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            TelegramAttachedButton(title: "Get Directions") {
                let destination = MKMapItem(location: CLLocation(latitude: point.latitude, longitude: point.longitude), address: nil)
                destination.name = message.sender.name + "’s location"
                Task {
                    let opened = await destination.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving], from: nil)
                    mapFailed = !opened
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 4)
            .accessibilityIdentifier("open-route")
        }
        .padding(.leading, outgoing ? 1 : 5).padding(.trailing, outgoing ? 5 : 1)
        .padding(.bottom, 2)
        .background(Bubble(outgoing: outgoing))
        .alert("Couldn’t open Maps", isPresented: $mapFailed) {
            Button("Close", role: .cancel) {}
        } message: { Text(String(format: "%.5f, %.5f", point.latitude, point.longitude)) }
    }
}
