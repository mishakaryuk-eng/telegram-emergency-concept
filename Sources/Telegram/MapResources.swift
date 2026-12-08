// iPhone chat map, sourced from Telegram-iOS/LocationResources, commit 4334a025.
// Projection, coordinate offset and MapKit settings below follow fetchMapSnapshotResource.
// The demo substitutes a local image cache for TelegramEngine's media storage.
import UIKit
import MapKit

let TGGoogleMapsOffset: Int = 268435456
let TGGoogleMapsRadius = Double(TGGoogleMapsOffset) / Double.pi
private let maximumWebMercatorLatitude = 85.05112878

private func yToLatitude(_ y: Int) -> Double {
    return ((Double.pi / 2.0) - 2 * atan(exp((Double(y - TGGoogleMapsOffset)) / TGGoogleMapsRadius))) * 180.0 / Double.pi;
}

private func latitudeToY(_ latitude: Double) -> Int {
    let clampedLatitude: Double
    if latitude.isNaN {
        clampedLatitude = 0.0
    } else {
        clampedLatitude = min(max(latitude, -maximumWebMercatorLatitude), maximumWebMercatorLatitude)
    }
    let y = Double(TGGoogleMapsOffset) - TGGoogleMapsRadius * log((1.0 + sin(clampedLatitude * Double.pi / 180.0)) / (1.0 - sin(clampedLatitude * Double.pi / 180.0))) / 2.0
    guard y.isFinite else {
        return TGGoogleMapsOffset
    }
    let clampedY = min(max(y, 0.0), Double(TGGoogleMapsOffset * 2))
    return Int(round(clampedY))
}

private func adjustGMapLatitude(_ latitude: Double, offset: Int, zoom: Int) -> Double {
    let t: Int = (offset << (21 - zoom))
    return yToLatitude(latitudeToY(latitude) + t)
}

private struct MapSnapshotMediaResource {
    let latitude: Double
    let longitude: Double
    let width: Int32
    let height: Int32
}

@MainActor enum ChatMapResources {
    nonisolated static let chatSnapshotSize = CGSize(width: 350, height: 175)
    private static let cache = NSCache<NSString, UIImage>()

    private static func key(for point: SharedPoint, size: CGSize) -> NSString {
        "map-\(point.latitude)-\(point.longitude)-\(Int32(size.width))x\(Int32(size.height))" as NSString
    }

    static func cachedImage(point: SharedPoint, size: CGSize) -> UIImage? {
        cache.object(forKey: key(for: point, size: size))
    }

    static func image(point: SharedPoint, size: CGSize) async -> UIImage? {
        let resource = MapSnapshotMediaResource(latitude: point.latitude, longitude: point.longitude,
                                               width: Int32(size.width), height: Int32(size.height))
        let key = key(for: point, size: size)
        if let cached = cache.object(forKey: key) { return cached }

        let sizeSuffix = size == chatSnapshotSize ? "" : "-\(resource.width)x\(resource.height)"
        let fixture = point == .demo
            ? URL.cachesDirectory.appendingPathComponent("emergency-demo-map-en\(sizeSuffix).png")
            : nil
        if let fixture, let data = try? Data(contentsOf: fixture), let bitmap = UIImage(data: data, scale: 2) {
            let prepared = await bitmap.byPreparingForDisplay() ?? bitmap
            cache.setObject(prepared, forKey: key)
            return prepared
        }

        let options = MKMapSnapshotter.Options()
        let latitude = adjustGMapLatitude(resource.latitude, offset: -10, zoom: 15)
        options.region = MKCoordinateRegion(center: CLLocationCoordinate2DMake(latitude, resource.longitude), span: MKCoordinateSpan(latitudeDelta: 0.003, longitudeDelta: 0.003))
        options.mapType = .standard
        options.pointOfInterestFilter = .excludingAll
        options.showsBuildings = true
        options.size = CGSize(width: CGFloat(resource.width + 1), height: CGFloat(resource.height + 10))
        options.scale = 2.0
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        let anchor = snapshot.point(for: point.coordinate)
        let map = snapshot.image
        let format = UIGraphicsImageRendererFormat()
        format.scale = map.scale
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: map.size, format: format).image { renderer in
            map.draw(at: .zero)
            // The dot in Telegram's 186 × 222 pin artwork is at (93, 180).
            let pin = CGRect(x: anchor.x - 21, y: anchor.y - 40.6, width: 42, height: 50)
            UIImage(named: "LocationPinBackground")?.withTintColor(.systemRed, renderingMode: .alwaysOriginal).draw(in: pin)
            renderer.cgContext.setFillColor(UIColor.white.cgColor)
            renderer.cgContext.fillEllipse(in: CGRect(x: pin.midX - 4.5, y: pin.minY + 13.5, width: 9, height: 9))
        }
        if let fixture, let data = image.pngData() { try? data.write(to: fixture, options: .atomic) }
        cache.setObject(image, forKey: key)
        return image
    }
}
