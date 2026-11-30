// the AI Worker location app: asks macOS once where this computer is and writes only which of the 34 provinces is nearest, never the coordinates.
// The plugin runs it with `open -W -n "AI Worker.app" --args <file>` when the company server asks (PLACE_HINT=1) and reads the
// file: "province=<0-33>" and "accuracy=<metres>", or "none" / "denied". A reading coarser than 50 km is "none". Nothing is sent here.
// the AI Worker location app: hỏi macOS một lần máy đang ở đâu và chỉ ghi tỉnh nào trong 34 tỉnh gần nhất, không bao giờ ghi toạ độ. Plugin chạy
// nó bằng `open -W -n "AI Worker.app" --args <file>` khi máy chủ công ty xin (PLACE_HINT=1) rồi đọc file: "province=<0-33>" và
// "accuracy=<mét>", hoặc "none" / "denied". Kết quả thô hơn 50 km là "none". App này không gửi gì đi.
import CoreLocation
import Foundation

// the same list and order as server/board/provinces.py
// cùng danh sách và thứ tự với server/board/provinces.py
let provinces: [(Double, Double)] = [(21.03, 105.85), (10.78, 106.7), (20.86, 106.68), (16.05, 108.21), (10.04, 105.78), (16.46, 107.59),
    (10.01, 105.08), (21.28, 106.2), (9.18, 105.15), (22.67, 106.26), (12.67, 108.04), (21.39, 103.02), (10.95, 106.82), (10.36, 106.36),
    (13.78, 109.22), (18.34, 105.91), (20.65, 106.05), (12.24, 109.19), (22.39, 103.46), (11.94, 108.44), (21.85, 106.76), (21.72, 104.9),
    (18.67, 105.68), (20.25, 105.97), (21.32, 105.4), (15.12, 108.8), (20.95, 107.08), (17.47, 106.62), (21.33, 103.91), (10.54, 106.41),
    (21.59, 105.85), (19.81, 105.78), (21.82, 105.21), (10.25, 105.97)]

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ""

func finish(_ text: String) -> Never {
    if !out.isEmpty { try? (text + "\n").write(toFile: out, atomically: true, encoding: .utf8) }
    print(text)
    exit(0)
}

final class Locate: NSObject, CLLocationManagerDelegate {
    let manager = CLLocationManager()

    func start() {
        guard CLLocationManager.locationServicesEnabled() else { finish("none") }
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.requestWhenInUseAuthorization()
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        switch m.authorizationStatus {
        case .denied, .restricted: finish("denied")
        case .authorizedAlways: m.requestLocation()
        default: break
        }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let l = locations.last, l.horizontalAccuracy > 0, l.horizontalAccuracy <= 50_000 else { return }
        let lat = l.coordinate.latitude, lon = l.coordinate.longitude
        var best = 0
        for (i, p) in provinces.enumerated() where hypot(p.0 - lat, p.1 - lon) < hypot(provinces[best].0 - lat, provinces[best].1 - lon) {
            best = i
        }
        finish("province=\(best)\naccuracy=\(Int(l.horizontalAccuracy))")
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        if (error as NSError).code == CLError.denied.rawValue { finish("denied") }
    }
}

let locate = Locate()
locate.start()
RunLoop.main.run(until: Date().addingTimeInterval(30))
finish("none")
