import AppKit

extension NSImage {
  // The menu bar can be light even when the app is dark. AppKit colors the template.
  static func feltStatusIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
      guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
      ctx.saveGState()
      defer { ctx.restoreGState() }
      ctx.setStrokeColor(CGColor(gray: 0, alpha: 1))
      ctx.setLineWidth(3.35)
      ctx.setLineCap(.round)
      for (index, length) in [11.8, 7.5, 3.2].enumerated() {
        let x = 5.0 + CGFloat(index) * 5.35
        ctx.move(to: CGPoint(x: x, y: 14.9))
        ctx.addLine(to: CGPoint(x: x - 0.19 * length, y: 14.9 - length))
      }
      ctx.strokePath()
      return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Felt"
    return image
  }
}
