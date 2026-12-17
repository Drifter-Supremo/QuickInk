import Carbon
import Cocoa
import ServiceManagement
import UniformTypeIdentifiers

let app = NSApplication.shared
let editor = Editor()
app.delegate = editor
app.setActivationPolicy(.regular)
if CommandLine.arguments.contains("--self-test") {
  selfTest()
} else {
  app.run()
}

final class EditorWindow: NSWindow {
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown, event.keyCode == 53, attachedSheet == nil,
      NSApp.modalWindow == nil, !editor.capturing
    {
      editor.cancelImage()
      return
    }
    super.sendEvent(event)
  }
}

final class Editor: NSObject, NSApplicationDelegate {
  let canvas = Canvas()
  let win = EditorWindow(
    contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
    styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  var hotkey: EventHotKeyRef?
  var capturing = false
  var selectors = [AreaWindow]()
  let hint = NSTextField(labelWithString: "")
  let welcome = NSStackView()
  let palette = NSStackView()
  var tools = [NSButton]()
  var undoButton = NSButton(), redoButton = NSButton(), copyButton = NSButton(),
    saveButton = NSButton()
  var dirty = false
  func button(_ name: String, _ icon: String, _ action: Selector, iconOnly: Bool = false)
    -> NSButton
  {
    let b = NSButton(
      title: iconOnly ? "" : name,
      image: NSImage(systemSymbolName: icon, accessibilityDescription: name)!, target: self,
      action: action)
    b.imagePosition = iconOnly ? .imageOnly : .imageLeading
    b.bezelStyle = .rounded
    b.toolTip = name
    return b
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    if CommandLine.arguments.contains("--enable-login") {
      do {
        if SMAppService.mainApp.status != .enabled
          && SMAppService.mainApp.status != .requiresApproval
        {
          try SMAppService.mainApp.register()
        }
      } catch { print(error.localizedDescription) }
    }
    if CommandLine.arguments.contains("--check-access") {
      print(
        "Status", SMAppService.mainApp.status.rawValue, "Login enabled",
        SMAppService.mainApp.status == .enabled, "approval pending",
        SMAppService.mainApp.status == .requiresApproval)
      print(CGPreflightScreenCaptureAccess() ? "Access granted" : "Access unavailable")
      exit(0)
    }
    win.title = "QuickInk"
    win.isReleasedWhenClosed = false
    win.minSize = NSSize(width: 800, height: 450)
    win.center()
    let root = win.contentView!
    let bar = NSStackView()
    bar.spacing = 8
    let capture = button("Capture", "viewfinder", #selector(snap))
    capture.bezelColor = .controlAccentColor
    undoButton = button("Undo", "arrow.uturn.backward", #selector(back), iconOnly: true)
    redoButton = button("Redo", "arrow.uturn.forward", #selector(forward), iconOnly: true)
    copyButton = button("Copy", "doc.on.doc", #selector(copyImage))
    saveButton = button("Save PNG", "square.and.arrow.down", #selector(save))
    hint.textColor = .secondaryLabelColor
    hint.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    let gap = NSView()
    for b in [
      capture, button("Open", "folder", #selector(openImage)),
      button("Paste", "doc.on.clipboard", #selector(pasteImage)), gap, hint, undoButton, redoButton,
      copyButton, saveButton,
    ] as [NSView] { bar.addArrangedSubview(b) }
    gap.widthAnchor.constraint(greaterThanOrEqualToConstant: 4).isActive = true
    palette.spacing = 6
    for (index, t) in Tool.allCases.enumerated() {
      let b = button(t.rawValue, t.icon, #selector(choose(_:)), iconOnly: true)
      b.tag = index
      b.toolTip = "\(t.rawValue) (\(index+1))"
      b.setButtonType(.toggle)
      b.widthAnchor.constraint(equalToConstant: 42).isActive = true
      palette.addArrangedSubview(b)
      tools.append(b)
    }
    let well = NSColorWell()
    well.color = canvas.ink
    well.target = self
    well.action = #selector(color(_:))
    well.widthAnchor.constraint(equalToConstant: 42).isActive = true
    well.heightAnchor.constraint(equalToConstant: 26).isActive = true
    palette.addArrangedSubview(well)
    let slider = NSSlider(
      value: 4, minValue: 1, maxValue: 12, target: self, action: #selector(weight(_:)))
    slider.toolTip = "Stroke width, text size or blur strength"
    slider.widthAnchor.constraint(equalToConstant: 94).isActive = true
    palette.addArrangedSubview(slider)
    choose(tools[0])
    welcome.orientation = .vertical
    welcome.spacing = 14
    let logo = NSImageView(
      image: NSImage(systemSymbolName: "viewfinder", accessibilityDescription: nil)!)
    logo.symbolConfiguration = .init(pointSize: 48, weight: .medium)
    logo.contentTintColor = .systemTeal
    let title = NSTextField(labelWithString: "Capture an area to mark up")
    title.font = .systemFont(ofSize: 24, weight: .semibold)
    title.textColor = .white
    let sub = NSTextField(labelWithString: "Or open an image with ⌘O or paste one with ⌘V")
    sub.textColor = .lightGray
    let start = NSButton(title: "Capture area    ⇧⌘2", target: self, action: #selector(snap))
    start.controlSize = .large
    start.bezelStyle = .rounded
    start.bezelColor = .controlAccentColor
    for v in [logo, title, sub, start] as [NSView] { welcome.addArrangedSubview(v) }
    for v in [bar, canvas, palette, welcome] as [NSView] {
      v.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(v)
    }
    NSLayoutConstraint.activate([
      bar.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
      bar.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
      bar.topAnchor.constraint(equalTo: root.topAnchor),
      bar.heightAnchor.constraint(equalToConstant: 52),
      canvas.topAnchor.constraint(equalTo: bar.bottomAnchor),
      canvas.leadingAnchor.constraint(equalTo: root.leadingAnchor),
      canvas.trailingAnchor.constraint(equalTo: root.trailingAnchor),
      canvas.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -60),
      palette.centerXAnchor.constraint(equalTo: root.centerXAnchor),
      palette.centerYAnchor.constraint(equalTo: root.bottomAnchor, constant: -30),
      welcome.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
      welcome.centerYAnchor.constraint(equalTo: canvas.centerYAnchor),
    ])
    canvas.changed = { [weak self] in self?.refresh() }
    refresh()
    if CommandLine.arguments.contains("--check-layout") {
      root.layoutSubtreeIfNeeded()
      precondition(
        canvas.bounds.width > 700 && canvas.bounds.height > 300 && welcome.frame.width > 100
          && palette.frame.width > 300)
      print("Canvas", canvas.frame, "Controls", palette.frame, "Welcome", welcome.frame)
      exit(0)
    }
    if CommandLine.arguments.contains("--check-copy") {
      selfTest()
      let board = NSPasteboard.withUniqueName()
      win.orderFront(nil)
      precondition(win.isVisible)
      copyTo(board)
      precondition(!win.isVisible && !dirty && NSImage(pasteboard: board) != nil)
      win.orderFront(nil)
      precondition(win.isVisible)
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
      let first = try! writePNG(in: folder)
      let second = try! writePNG(in: folder)
      precondition(
        first != second && NSImage(contentsOf: first) != nil && NSImage(contentsOf: second) != nil)
      try! FileManager.default.removeItem(at: folder)
      dirty = true
      let escape = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: win.windowNumber, context: nil, characters: "\u{1b}",
        charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
      win.sendEvent(escape)
      precondition(
        !win.isVisible && !dirty && canvas.base == nil && canvas.marks.isEmpty
          && canvas.future.isEmpty)
      print("PASS Escape and unique PNG saves")
      board.releaseGlobally()
      print("PASS copy, close and reopen")
      exit(0)
    }
    menus()
    if SMAppService.mainApp.status != .enabled && !CommandLine.arguments.contains("--background") {
      show()
    }
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  @objc func toggleLogin(_ sender: NSMenuItem) {
    let service = SMAppService.mainApp
    do {
      switch service.status {
      case .enabled: try service.unregister()
      case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
      default: try service.register()
      }
      if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    } catch { warn(error.localizedDescription) }
    sender.state = service.status == .enabled ? .on : .off
  }
  func refresh() {
    let loaded = canvas.base != nil
    welcome.isHidden = loaded
    undoButton.isEnabled = !canvas.marks.isEmpty
    redoButton.isEnabled = !canvas.future.isEmpty
    copyButton.isEnabled = loaded
    saveButton.isEnabled = loaded
    if let image = canvas.base { hint.stringValue = "\(image.width) × \(image.height)" }
    win.invalidateCursorRects(for: canvas)
    dirty = loaded
  }
  func menus() {
    let main = NSMenu()
    app.mainMenu = main
    func menu(_ title: String) -> NSMenu {
      let m = NSMenu(title: title)
      main.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = m
      return m
    }
    func add(_ m: NSMenu, _ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
      let item = m.addItem(withTitle: title, action: action, keyEquivalent: key)
      item.target = self
      return item
    }
    let about = menu("QuickInk")
    about.addItem(
      withTitle: "Quit QuickInk", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
    )
    let file = menu("File")
    _ = add(file, "Capture Area", #selector(snap), "2")
    _ = add(file, "Open…", #selector(openImage), "o")
    _ = add(file, "Save PNG to Desktop", #selector(save), "s")
    file.addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    let edit = menu("Edit")
    _ = add(edit, "Undo", #selector(back), "z")
    add(edit, "Redo", #selector(forward), "z").keyEquivalentModifierMask = [.command, .shift]
    _ = add(edit, "Copy", #selector(copyImage), "c")
    _ = add(edit, "Paste", #selector(pasteImage), "v")
    let toolMenu = menu("Tools")
    for (i, t) in Tool.allCases.enumerated() {
      let item = add(toolMenu, t.rawValue, #selector(choose(_:)), String(i + 1))
      item.tag = i
      item.keyEquivalentModifierMask = []
    }
    status.button?.image = NSImage(
      systemSymbolName: "viewfinder", accessibilityDescription: "QuickInk")
    let tray = NSMenu()
    status.menu = tray
    _ = add(tray, "Capture Area", #selector(snap))
    _ = add(tray, "Show QuickInk", #selector(show))
    let login = add(tray, "Launch at Login", #selector(toggleLogin(_:)))
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    tray.addItem(
      withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let installed = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, _ in
        DispatchQueue.main.async { editor.snap() }
        return noErr
      }, 1, &spec, nil, nil)
    if installed == noErr
      && RegisterEventHotKey(
        UInt32(kVK_ANSI_2), UInt32(cmdKey | shiftKey), EventHotKeyID(signature: 0x5149_4e4b, id: 1),
        GetApplicationEventTarget(), 0, &hotkey) == noErr
    {
      tray.items[0].title = "Capture Area     ⇧⌘2"
    } else {
      (welcome.arrangedSubviews.last as? NSButton)?.title = "Capture area    ⌘2"
    }
  }
  @objc func choose(_ sender: AnyObject) {
    let index = (sender as? NSButton)?.tag ?? (sender as? NSMenuItem)?.tag ?? 0
    canvas.tool = Tool.allCases[index]
    for b in tools { b.state = b.tag == index ? .on : .off }
  }
  @objc func color(_ sender: NSColorWell) { canvas.ink = sender.color }
  @objc func weight(_ sender: NSSlider) { canvas.thickness = CGFloat(sender.doubleValue) }
  @objc func back() { canvas.undoMark() }
  @objc func forward() { canvas.redoMark() }
  @objc func show() {
    app.activate(ignoringOtherApps: true)
    win.makeKeyAndOrderFront(nil)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    replaceOK() ? .terminateNow : .terminateCancel
  }
  func replaceOK() -> Bool {
    guard dirty else { return true }
    show()
    let a = NSAlert()
    a.messageText = "Discard the unsaved image?"
    a.addButton(withTitle: "Cancel")
    a.addButton(withTitle: "Discard")
    return a.runModal() == .alertSecondButtonReturn
  }
  func warn(_ message: String) {
    let a = NSAlert()
    a.messageText = message
    a.runModal()
  }
  func load(_ url: URL, unsaved: Bool) {
    // ImageIO can defer reading the file until the next draw, after capture cleanup.
    guard let bytes = try? Data(contentsOf: url),
      let source = CGImageSourceCreateWithData(bytes as CFData, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else {
      warn("Could not read the image.")
      return
    }
    canvas.load(image)
    dirty = unsaved
  }
  @objc func openImage() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.png, .jpeg, .tiff, .heic]
    if panel.runModal() == .OK, let url = panel.url, replaceOK() { load(url, unsaved: false) }
  }
  @objc func pasteImage() {
    guard
      let img = NSImage(pasteboard: .general)?.cgImage(
        forProposedRect: nil, context: nil, hints: nil)
    else {
      warn("Copy an image first.")
      return
    }
    if replaceOK() { canvas.load(img) }
  }
  @objc func snap() {
    guard !capturing, app.modalWindow == nil, replaceOK() else { return }
    capturing = true
    if #available(macOS 15.2, *) {
      selectArea()
      return
    }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString + ".png")
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-i", "-x", url.path]
    p.terminationHandler = { _ in
      DispatchQueue.main.async {
        defer { try? FileManager.default.removeItem(at: url) }
        self.capturing = false
        self.show()
        if FileManager.default.fileExists(atPath: url.path) {
          self.load(url, unsaved: true)
        }
      }
    }
    app.hide(nil)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
      do { try p.run() } catch {
        self.capturing = false
        self.show()
        self.warn(error.localizedDescription)
      }
    }
  }
  @objc func copyImage() { copyTo(.general) }
  func copyTo(_ pb: NSPasteboard) {
    guard canvas.base != nil, let image = canvas.render() else { return }
    pb.clearContents()
    if pb.writeObjects([NSImage(cgImage: image, size: .zero)]) {
      dirty = false
      win.close()
      if pb.name == NSPasteboard.general.name { app.hide(nil) }
    }
  }
  func cancelImage() {
    canvas.load(nil)
    hint.stringValue = ""
    win.close()
    app.hide(nil)
  }

  func writePNG(in directory: URL) throws -> URL {
    guard let image = canvas.render(),
      let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { throw CocoaError(.fileWriteUnknown) }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
    let name = "QuickInk " + formatter.string(from: Date())
    var index = 1
    while true {
      let suffix = index == 1 ? "" : " (\(index))"
      let url = directory.appendingPathComponent(name + suffix + ".png")
      do {
        try data.write(to: url, options: .withoutOverwriting)
        return url
      } catch CocoaError.fileWriteFileExists { index += 1 }
    }
  }

  @objc func save() {
    guard canvas.base != nil else { return }
    do {
      let desktop = try FileManager.default.url(
        for: .desktopDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
      let url = try writePNG(in: desktop)
      dirty = false
      hint.stringValue = "Saved to Desktop"
      hint.toolTip = url.lastPathComponent
    } catch { warn(error.localizedDescription) }
  }
}
