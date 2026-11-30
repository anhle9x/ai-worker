// Draws packaging/locate-mac/app-icon.png: the white tile of the AI Worker icon with the ring and the G grown to fill it.
// Vẽ packaging/locate-mac/app-icon.png: ô trắng của biểu tượng AI Worker với vòng viền và chữ G phóng to cho đầy ô.
// swift draw-icon.swift app-icon.png
import AppKit
let size: CGFloat = 1024
let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()
// the white tile, as in the menu bar app's icon (server/menubar/icons/app-icon.png)
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
NSGradient(starting: NSColor(calibratedWhite: 0.93, alpha: 1), ending: NSColor(calibratedWhite: 0.99, alpha: 1))!.draw(in: tilePath, angle: 90)
// the black ring around the G, grown to just inside the tile
let ink = NSColor(calibratedWhite: 0.17, alpha: 1)
let stroke: CGFloat = 66
let ringOuter = tile.insetBy(dx: 28, dy: 28)
let ring = NSBezierPath(roundedRect: ringOuter.insetBy(dx: stroke / 2, dy: stroke / 2), xRadius: 162, yRadius: 162)
ink.setStroke(); ring.lineWidth = stroke; ring.stroke()
// the G, centred on its capital height
let font = NSFont.systemFont(ofSize: 640, weight: .bold)
let text = NSAttributedString(string: "G", attributes: [.font: font, .foregroundColor: ink])
let w = text.size().width
text.draw(at: NSPoint(x: (size - w) / 2, y: size / 2 - font.capHeight / 2 + font.descender))
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
