import Cocoa

func selfTest() {
  let c = editor.canvas
  let ctx = CGContext(
    data: nil, width: 400, height: 240, bitsPerComponent: 8, bytesPerRow: 1600,
    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.setFillColor(NSColor.white.cgColor)
  ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 240))
  ctx.setFillColor(NSColor.black.cgColor)
  ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 240))
  // Reproduce capture cleanup before the first frame is displayed.
  let url = FileManager.default.temporaryDirectory.appendingPathComponent(
    UUID().uuidString + ".png")
  let fixture = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(
    using: .png, properties: [:])!
  try! fixture.write(to: url)
  editor.load(url, unsaved: true)
  try! FileManager.default.removeItem(at: url)
  let area = CGRect(x: 25, y: 20, width: 100, height: 50)
  let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
  precondition(
    AreaView.captureRect(area, screen: primary, primaryHeight: 900)
      == CGRect(x: 25, y: 830, width: 100, height: 50))
  precondition(
    AreaView.captureRect(area, screen: primary.offsetBy(dx: -1440, dy: 900), primaryHeight: 900)
      == CGRect(x: -1415, y: -70, width: 100, height: 50))
  func sample(_ x: Int, _ y: Int) -> CGFloat {
    NSBitmapImageRep(cgImage: c.render()!).colorAt(x: x, y: 239 - y)!.usingColorSpace(.deviceRGB)!
      .redComponent
  }
  precondition(sample(20, 60) < 0.01 && sample(200, 60) > 0.99)
  c.commit(
    Mark(
      tool: .blur, color: .red, width: 4, start: CGPoint(x: 50, y: 20), end: CGPoint(x: 150, y: 100)
    ))
  precondition((0.1...0.9).contains(sample(100, 60)) && sample(100, 160) > 0.99)
  c.commit(
    Mark(
      tool: .hide, color: .red, width: 4, start: CGPoint(x: 300, y: 120),
      end: CGPoint(x: 200, y: 40)))
  precondition(sample(250, 60) < 0.01)
  c.undoMark()
  precondition(sample(250, 60) > 0.99)
  c.redoMark()
  precondition(sample(250, 60) < 0.01)
  for t in Tool.allCases.prefix(6) {
    let p = CGPoint(x: 120, y: 180)
    let q = CGPoint(x: 300, y: 210)
    c.commit(Mark(tool: t, color: .red, width: 4, start: p, end: q, points: [p, q], label: "Test"))
  }
  let data = NSBitmapImageRep(cgImage: c.render()!).representation(using: .png, properties: [:])!
  let png = NSBitmapImageRep(data: data)!
  precondition(png.pixelsWide == 400 && png.pixelsHigh == 240)
  print(
    "PASS: area coordinates, temporary PNG cleanup, blur, blackout, undo/redo, all tools rendered, PNG dimensions"
  )
}
