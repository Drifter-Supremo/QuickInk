import Cocoa
import ScreenCaptureKit

final class AreaWindow: NSWindow {
  override var canBecomeKey: Bool { true }
  override func keyDown(with event: NSEvent) {
    if event.keyCode == 53 {
      (contentView as? AreaView)?.finish(nil)
    } else {
      super.keyDown(with: event)
    }
  }
}

final class AreaView: NSView {
  var finish: (CGRect?) -> Void = { _ in }
  var anchor: CGPoint?
  var region = CGRect.zero

  // Convert AppKit's lower-left origin to display coordinates in points.
  static func captureRect(_ region: CGRect, screen: CGRect, primaryHeight: CGFloat) -> CGRect {
    CGRect(
      x: screen.minX + region.minX, y: primaryHeight - screen.minY - region.maxY,
      width: region.width, height: region.height
    ).integral
  }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
  override func draw(_ dirtyRect: NSRect) {
    NSColor.black.withAlphaComponent(0.01).setFill()
    bounds.fill(using: .copy)
    guard !region.isEmpty else { return }
    NSColor.black.setStroke()
    let border = NSBezierPath(rect: region)
    border.lineWidth = 2
    border.stroke()
    NSColor.white.setStroke()
    border.lineWidth = 1
    border.stroke()
  }
  override func mouseDown(with event: NSEvent) {
    anchor = convert(event.locationInWindow, from: nil)
    region = .zero
    needsDisplay = true
  }
  override func mouseDragged(with event: NSEvent) {
    guard let a = anchor else { return }
    let p = convert(event.locationInWindow, from: nil)
    region = CGRect(
      x: min(a.x, p.x), y: min(a.y, p.y), width: abs(p.x - a.x), height: abs(p.y - a.y)
    ).intersection(bounds)
    needsDisplay = true
  }
  override func mouseUp(with event: NSEvent) {
    mouseDragged(with: event)
    guard !region.isEmpty, let frame = window?.frame, let primary = NSScreen.screens.first else {
      finish(nil)
      return
    }
    finish(Self.captureRect(region, screen: frame, primaryHeight: primary.frame.height))
  }
  override func rightMouseDown(with event: NSEvent) { finish(nil) }
}

extension Editor {
  @available(macOS 15.2, *)
  func selectArea() {
    win.orderOut(nil)
    if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.orderOut(nil) }
    app.activate(ignoringOtherApps: true)
    for screen in NSScreen.screens {
      let w = AreaWindow(
        contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
      w.level = .screenSaver
      w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
      w.isOpaque = false
      w.backgroundColor = .clear
      w.hasShadow = false
      let view = AreaView(frame: CGRect(origin: .zero, size: screen.frame.size))
      view.finish = { [weak self] in self?.endSelection($0) }
      w.contentView = view
      selectors.append(w)
      w.makeKeyAndOrderFront(nil)
    }
    NSCursor.crosshair.set()
  }
  @available(macOS 15.2, *)
  func endSelection(_ rect: CGRect?) {
    guard !selectors.isEmpty else { return }
    selectors.forEach { $0.orderOut(nil) }
    selectors.removeAll()
    NSCursor.arrow.set()
    guard let rect else {
      capturing = false
      show()
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) {
      SCScreenshotManager.captureImage(in: rect) { image, error in
        DispatchQueue.main.async {
          self.capturing = false
          self.show()
          if let image {
            self.canvas.load(image)
          } else if !CGPreflightScreenCaptureAccess() {
            self.accessHelp()
          } else {
            self.warn(error?.localizedDescription ?? "Could not capture this area.")
          }
        }
      }
    }
  }
  func accessHelp() {
    let alert = NSAlert()
    alert.messageText = "macOS hasn’t granted this build screen access"
    alert.informativeText =
      "If QuickInk is already enabled, remove the old QuickInk entry with − and use + to select /Applications/QuickInk.app. Quit and reopen QuickInk.\n\nYou can also copy a region with ⌃⇧⌘4 and paste it here with ⌘V."
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Open Settings")
    if alert.runModal() == .alertSecondButtonReturn {
      NSWorkspace.shared.open(
        URL(
          string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }
  }
}
