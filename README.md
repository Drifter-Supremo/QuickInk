<img src="Assets/QuickInk.png" width="104" alt="QuickInk app icon">

# QuickInk

Drag to capture a region, mark it up and copy it with ⌘C. QuickInk is a native macOS menu bar app built in Swift. Images stay on your Mac.

## Quick start

Build with Swift 5.9 or newer and the macOS 15.2 SDK or newer. The app runs on macOS 13 and later.

```sh
git clone https://github.com/Drifter-Supremo/QuickInk.git
cd QuickInk
bash build.sh
open QuickInk.app
```

The build script creates a locally signed app for your Mac. For regular use, move QuickInk.app to Applications before granting screen recording access. To work on the code in Xcode, open Package.swift.

## Capture and edit

| Action | Shortcut |
| --- | --- |
| Drag to capture a region | ⇧⌘2 globally or ⌘2 in QuickInk |
| Open an image or paste one | ⌘O or ⌘V |
| Select arrow, rectangle, ellipse or pen | 1–4 |
| Select highlight, text, blur or redact | 5–8 |
| Undo or redo | ⌘Z or ⇧⌘Z |
| Copy and close the editor | ⌘C |
| Save a new full-resolution PNG to the Desktop | ⌘S |
| Cancel a selection, or discard the current image and close the editor | Esc |

Click to place text and drag for other tools. The color well and slider affect new marks. Use **Redact** for sensitive details. Blur can leave text readable.

Save keeps the editor open. Each save creates a separate timestamped file. Escape discards unsaved changes immediately and leaves existing files and the clipboard alone.

The viewfinder menu lets you reopen the editor, capture again or enable **Launch at Login**. With that setting enabled QuickInk starts quietly. Quit with ⌘Q.

## Permissions

Allow screen recording to take screenshots and Desktop access when prompted to save. Locally signed builds can lose screen access after an update. If the switch is enabled but capture fails, remove the old entry under System Settings → Privacy & Security → Screen & System Audio Recording, add the installed app again and relaunch it. You can also copy a region with ⌃⇧⌘4 and paste it with ⌘V.

## How it works

On macOS 15.2 and later, QuickInk uses transparent AppKit windows to select a rectangle and asks ScreenCaptureKit for that region. Older systems use interactive screencapture. Core Graphics renders marks in source pixels. Core Image processes only the selected area when committing a blur.

QuickInk edits one image at a time. Marks are fixed once drawn. Large screenshots and many blur patches can increase memory use.

## Tests

After building, run this check in a logged-in Mac session.

```sh
QuickInk.app/Contents/MacOS/QuickInk --check-copy
```

It uses synthetic pixels, a private pasteboard and a temporary directory to check rendering, area coordinates, undo and redo, copy and close, Escape and repeated PNG saves.

## License

[MIT](LICENSE)
