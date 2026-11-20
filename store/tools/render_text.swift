import AppKit
import Foundation

// 把一段文字渲染成透明 PNG，交给 CoreText 做阿拉伯语整形 / RTL 排版。
// 用法: render_text <text> <maxWidthPx> <fontSizePx> <colorHex> <out.png>
// 字体：系统字体 Semibold；居中，RTL 基准方向。
let args = CommandLine.arguments
guard args.count >= 6 else {
    FileHandle.standardError.write(Data("usage: render_text <text> <maxWidth> <fontSize> <colorHex> <out.png>\n".utf8))
    exit(1)
}
let text = args[1]
let maxWidth = CGFloat(Double(args[2]) ?? 1200)
var fontSize = CGFloat(Double(args[3]) ?? 120)
let hex = args[4].trimmingCharacters(in: CharacterSet(charactersIn: "#"))
let out = args[5]

func color(_ hex: String) -> NSColor {
    guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return .black }
    return NSColor(calibratedRed: CGFloat((v >> 16) & 0xFF) / 255,
                   green: CGFloat((v >> 8) & 0xFF) / 255,
                   blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}

let style = NSMutableParagraphStyle()
style.alignment = .center
style.baseWritingDirection = .rightToLeft
style.lineBreakMode = .byWordWrapping

func attrs(_ size: CGFloat) -> [NSAttributedString.Key: Any] {
    [.font: NSFont.systemFont(ofSize: size, weight: .bold),
     .foregroundColor: color(hex),
     .paragraphStyle: style]
}

var attributed = NSAttributedString(string: text, attributes: attrs(fontSize))
var bounds = attributed.boundingRect(with: NSSize(width: maxWidth, height: 100_000),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading])
while bounds.width > maxWidth && fontSize > 20 {
    fontSize -= 2
    attributed = NSAttributedString(string: text, attributes: attrs(fontSize))
    bounds = attributed.boundingRect(with: NSSize(width: maxWidth, height: 100_000),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading])
}

let width = Int(ceil(bounds.width)) + 8
let height = Int(ceil(bounds.height)) + 8

guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
    exit(2)
}
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: width, height: height).fill()
attributed.draw(with: NSRect(x: 4, y: 4, width: width - 8, height: height - 8),
                options: [.usesLineFragmentOrigin, .usesFontLeading])
NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { exit(3) }
try? png.write(to: URL(fileURLWithPath: out))
print("\(width)x\(height)")
