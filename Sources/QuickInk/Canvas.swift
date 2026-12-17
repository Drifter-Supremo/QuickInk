import Cocoa
import CoreImage

enum Tool: String, CaseIterable {
  case arrow = "Arrow"
  case box = "Rectangle"
  case oval = "Ellipse"
  case pen = "Pen"
  case highlight = "Highlight"
  case text = "Text"
  case blur = "Blur"
  case hide = "Redact"
  var icon: String {
    switch self {
    case .arrow: return "arrow.up.right"
    case .box: return "rectangle"
    case .oval: return "circle"
    case .pen: return "pencil.tip"
    case .highlight: return "highlighter"
    case .text: return "textformat"
    case .blur: return "drop.halffull"
    case .hide: return "rectangle.fill"
    }
  }
}

struct Mark {
  let tool: Tool
  let color: NSColor
  let width: CGFloat
  var start, end: CGPoint
  var points = [CGPoint]()
  var label = ""
  var patch: CGImage?
  var rect: CGRect {
    CGRect(
      x: min(start.x, end.x), y: min(start.y, end.y),
      width: abs(end.x - start.x), height: abs(end.y - start.y)
    ).integral
  }

  func draw(_ ctx: CGContext) {
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.setStrokeColor(color.cgColor)
    ctx.setFillColor(color.cgColor)
    ctx.setLineWidth(width)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    switch tool {
    case .box: ctx.stroke(rect)
    case .oval: ctx.strokeEllipse(in: rect)
    case .hide:
      ctx.setFillColor(NSColor.black.cgColor)
      ctx.fill(rect)
    case .blur:
      if let patch {
        ctx.draw(patch, in: rect)
      } else {
        ctx.setFillColor(NSColor.gray.withAlphaComponent(0.7).cgColor)
        ctx.fill(rect)
        ctx.setLineDash(phase: 0, lengths: [width * 2, width])
        ctx.stroke(rect)
      }
    case .highlight:
      ctx.setAlpha(0.36)
      ctx.fill(rect)
    case .text:
      let style: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: width * 6, weight: .bold), .foregroundColor: color,
      ]
      (label as NSString).draw(
        at: CGPoint(x: start.x, y: start.y - width * 6), withAttributes: style)
    case .pen:
      ctx.beginPath()
      ctx.addLines(between: points)
      ctx.strokePath()
    case .arrow:
      let dx = end.x - start.x
      let dy = end.y - start.y
      let length = hypot(dx, dy)
      guard length > 0 else { return }
      let head = min(length * 0.55, width * 4.5)
      let x = dx / length * head
      let y = dy / length * head
      ctx.move(to: start)
      ctx.addLine(to: end)
      ctx.move(to: CGPoint(x: end.x - x - y * 0.55, y: end.y - y + x * 0.55))
      ctx.addLine(to: end)
      ctx.addLine(to: CGPoint(x: end.x - x + y * 0.55, y: end.y - y - x * 0.55))
      ctx.strokePath()
    }
  }
}

final class Canvas: NSView {
  override var isOpaque: Bool { true }
  var tool = Tool.arrow
  var ink = NSColor.systemRed
  var thickness: CGFloat = 4
  var changed = {}
  private(set) var base: CGImage?
  private(set) var marks = [Mark]()
  private(set) var future = [Mark]()
  private var draft: Mark?
  private lazy var ci = CIContext()
  private var size: CGSize {
    CGSize(width: base?.width ?? 1, height: base?.height ?? 1)
  }
  private var scale: CGFloat {
    max(0.001, min((bounds.width - 72) / size.width, (bounds.height - 66) / size.height, 1))
  }
  private var target: CGRect {
    CGRect(
      x: (bounds.width - size.width * scale) / 2, y: (bounds.height - size.height * scale) / 2,
      width: size.width * scale, height: size.height * scale)
  }
  func load(_ image: CGImage?) {
    base = image
    marks = []
    future = []
    draft = nil
    needsDisplay = true
    changed()
  }
  func undoMark() {
    if let mark = marks.popLast() {
      future.append(mark)
      needsDisplay = true
      changed()
    }
  }
  func redoMark() {
    if let mark = future.popLast() {
      marks.append(mark)
      needsDisplay = true
      changed()
    }
  }
  func commit(_ input: Mark) {
    var mark = input
    if mark.tool == .blur {
      guard let source = render(area: mark.rect) else {
        NSSound.beep()
        return
      }
      let image = CIImage(cgImage: source)
      let result = image.clampedToExtent().applyingFilter(
        "CIGaussianBlur", parameters: [kCIInputRadiusKey: max(12, mark.width * 4)])
      guard let patch = ci.createCGImage(result, from: image.extent) else {
        NSSound.beep()
        return
      }
      mark.patch = patch
    }
    marks.append(mark)
    future = []
    needsDisplay = true
    changed()
  }
  private func paint(_ ctx: CGContext) {
    guard let base else { return }
    ctx.clip(to: CGRect(origin: .zero, size: size))
    ctx.draw(base, in: CGRect(origin: .zero, size: size))
    for mark in marks { mark.draw(ctx) }
  }
  func render(area: CGRect? = nil) -> CGImage? {
    let region = area ?? CGRect(origin: .zero, size: size)
    guard
      let ctx = CGContext(
        data: nil, width: Int(region.width), height: Int(region.height), bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    ctx.translateBy(x: -region.minX, y: -region.minY)
    paint(ctx)
    return ctx.makeImage()
  }
  override func draw(_ dirtyRect: NSRect) {
    let ctx = NSGraphicsContext.current!.cgContext
    NSColor(srgbRed: 0.105, green: 0.115, blue: 0.14, alpha: 1).setFill()
    bounds.fill()
    guard base != nil else { return }
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -5), blur: 18, color: NSColor.black.cgColor)
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fill(target)
    ctx.restoreGState()
    ctx.translateBy(x: target.minX, y: target.minY)
    ctx.scaleBy(x: scale, y: scale)
    paint(ctx)
    draft?.draw(ctx)
  }
  override func resetCursorRects() {
    if base != nil { addCursorRect(target, cursor: .crosshair) }
  }
  private func point(_ event: NSEvent) -> CGPoint {
    let p = convert(event.locationInWindow, from: nil)
    return CGPoint(
      x: max(0, min(size.width, (p.x - target.minX) / scale)),
      y: max(0, min(size.height, (p.y - target.minY) / scale)))
  }
  override func mouseDown(with event: NSEvent) {
    guard base != nil, target.contains(convert(event.locationInWindow, from: nil)) else { return }
    let p = point(event)
    var mark = Mark(tool: tool, color: ink, width: thickness / scale, start: p, end: p, points: [p])
    if tool == .text {
      let alert = NSAlert()
      alert.messageText = "Add text"
      let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 310, height: 26))
      alert.accessoryView = field
      alert.window.initialFirstResponder = field
      alert.addButton(withTitle: "Add")
      alert.addButton(withTitle: "Cancel")
      if alert.runModal() == .alertFirstButtonReturn, !field.stringValue.isEmpty {
        mark.label = field.stringValue
        commit(mark)
      }
    } else {
      draft = mark
    }
  }
  override func mouseDragged(with event: NSEvent) {
    guard draft != nil else { return }
    let p = point(event)
    draft?.end = p
    if draft?.tool == .pen { draft?.points.append(p) }
    needsDisplay = true
  }
  override func mouseUp(with event: NSEvent) {
    mouseDragged(with: event)
    guard let mark = draft else { return }
    draft = nil
    needsDisplay = true
    if mark.tool == .pen || mark.tool == .arrow || !mark.rect.isEmpty { commit(mark) }
  }
}
