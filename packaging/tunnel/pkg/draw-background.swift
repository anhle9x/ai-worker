import AppKit
// Draws the installer's left column, like the AI Worker installer (packaging/macos-installer/main.swift) and the Windows ones
// (server/menubar/windows-app/draw-installer-images.swift): a gradient with a large faint G running off the left edge.
// macOS's Installer draws its own step list on top in black (light mode) or white (dark mode), so there are two pictures:
// a light column for light mode, a dark one for dark mode.
// Vẽ cột trái của trình cài, giống bộ cài AI Worker (packaging/macos-installer/main.swift) và bộ cài Windows
// (server/menubar/windows-app/draw-installer-images.swift): nền chuyển màu có chữ G lớn chìm tràn ra mép trái.
// Installer của macOS tự vẽ danh sách bước lên trên bằng chữ đen (giao diện sáng) hoặc trắng (giao diện tối), nên có hai hình:
// cột sáng cho giao diện sáng, cột tối cho giao diện tối.
// Usage / Cách dùng: swift draw-background.swift <output folder>
let out = CommandLine.arguments[1]
// 172 points: the column ends 12 points before the text box, which starts at 184 in a 620-point Installer window / 172 điểm: cột dừng trước khung chữ 12 điểm, khung bắt đầu ở 184 trong cửa sổ Installer rộng 620
let w: CGFloat = 172, h: CGFloat = 480
func draw(_ file: String, top: NSColor, bottom: NSColor, g: NSColor) {
    // twice the pixels, marked 144 dpi, so it is sharp on a Retina screen and the right size on others
    // gấp đôi số điểm ảnh, ghi 144 dpi, để nét trên màn Retina và đúng cỡ trên màn khác
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * 2), pixelsHigh: Int(h * 2), bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: w, height: h)
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let col = NSRect(x: 0, y: 0, width: w, height: h)
    NSGradient(starting: top, ending: bottom)!.draw(in: col, angle: -90)
    NSBezierPath(rect: col).addClip()
    ("G" as NSString).draw(at: NSPoint(x: -95, y: -10), withAttributes: [.font: NSFont.systemFont(ofSize: 330, weight: .heavy), .foregroundColor: g])
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out + "/" + file))
}
func c(_ v: CGFloat, _ b: CGFloat = 0) -> NSColor { NSColor(calibratedRed: v / 255, green: v / 255, blue: (v + b) / 255, alpha: 1) }
draw("background-dark.png", top: c(46, 6), bottom: c(22, 6), g: NSColor(calibratedWhite: 1, alpha: 0.07))
draw("background-light.png", top: c(244, 2), bottom: c(226, 4), g: NSColor(calibratedWhite: 0, alpha: 0.06))
