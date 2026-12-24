import AppKit

// Finder renders the two draggable icons and their localized names above this artwork.
let scale = Int(CommandLine.arguments[1])!
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 640 * scale,
  pixelsHigh: 400 * scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
  isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let context = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.current = context
context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
let blue = NSColor(srgbRed: 0.13, green: 0.42, blue: 0.92, alpha: 1)
let ink = NSColor(srgbRed: 0.09, green: 0.12, blue: 0.19, alpha: 1)
NSGradient(starting: .white, ending: NSColor(srgbRed: 0.9, green: 0.94, blue: 1, alpha: 1))!
  .draw(in: NSRect(x: 0, y: 0, width: 640, height: 400), angle: 90)
func label(_ value: String, center: CGFloat, y: CGFloat, size: CGFloat, bold: Bool = false) {
  let attributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: size, weight: bold ? .bold : .medium),
    .foregroundColor: bold ? ink : ink.withAlphaComponent(0.72)]
  let text = NSAttributedString(string: value, attributes: attributes)
  text.draw(at: NSPoint(x: center - text.size().width / 2, y: y))
}
blue.set()
for i in 0...2 {
  let height = CGFloat(29 - i * 8)
  let path = NSBezierPath(roundedRect: NSRect(x: 0, y: -height, width: 7, height: height), xRadius: 3.5, yRadius: 3.5)
  var t = AffineTransform()
  t.translate(x: CGFloat(274 + 11*i), y: 358)
  t.m21 = 0.19
  path.transform(using: t)
  path.fill()
}
label("Felt", center: 339, y: 323, size: 33, bold: true)
label("将 Felt 拖到右侧的「应用程序」文件夹", center: 320, y: 283, size: 17)
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 287, y: 193))
arrow.line(to: NSPoint(x: 353, y: 193))
arrow.move(to: NSPoint(x: 339, y: 207))
arrow.line(to: NSPoint(x: 353, y: 193))
arrow.line(to: NSPoint(x: 339, y: 179))
arrow.lineWidth = 4
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
blue.setStroke()
arrow.stroke()
label("复制完成后，请从「应用程序」中打开 Felt", center: 320, y: 32, size: 13)
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
