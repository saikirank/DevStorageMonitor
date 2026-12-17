# DevStorageMonitor (DevCleaner) for macOS

![macOS](https://img.shields.io/badge/macOS-14.0%2B-blue?logo=apple)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange?logo=swift)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-blue)
![Dependencies](https://img.shields.io/badge/Dependencies-Zero-brightgreen)
![License](https://img.shields.io/badge/License-MIT-lightgrey)

A lightweight, native **SwiftUI macOS menu bar utility** to monitor free disk space, uncover hidden **System Data** bloat, inspect large developer caches in an expandable tree view, and safely move selected items to the Trash.

> **Created using Gemini.** Built with zero third-party dependencies, modern Swift concurrency (`@Observable`, `Sendable`, `async/await`), and a SOLID provider-based architecture.

---

## Why Use This?

macOS **System Data** quietly balloons on developer machines due to old iOS Simulator runtimes, Xcode `DerivedData`, SwiftPM/Pip caches, and forgotten folders like `~/.npm`, `~/.ollama`, or `~/Downloads`. Most disk cleaners are bloated, paid, or blindly delete files.

**DevStorageMonitor** stays quietly in your menu bar, surfaces exactly what is eating your storage with **Safe / Caution** tags, lets you drill down folder-by-folder before deleting, and sends everything to the Trash so actions are reversible.

## Key Features

- **Live Menu Bar Monitor:** Displays available disk space right in the top-right macOS menu bar, turning into a warning indicator when free space drops below **25 GB**.
- **Curated Developer Caches:** Scans `Xcode DerivedData`, `iOS DeviceSupport`, `SwiftPM Cache`, `CoreSimulator Caches`, `Pip Wheel Cache`, and `Claude VM Bundle` with safety badges.
- **iOS Simulator Runtimes:** Parses `xcrun simctl runtime list -j` and lets you cleanly remove outdated runtime images via `simctl runtime delete`.
- **Dynamic Cache Discovery:** Automatically flags unknown folders inside `~/Library/Caches` larger than **500 MB**.
- **Expandable Directory Tree (`OutlineGroup`):** Scans `~/Downloads`, `~/Documents`, hidden dot-folders (`~/.npm`, `~/.vscode`, `~/.gradle`, `~/.ollama`), and `~/Library/Application Support` (≥ 1 GB) so you can inspect subfolders and files ≥ 100 MB.
- **Recursive Selection (No Double-Counting):** Check an entire parent folder or pick individual nested files—sizes and cleanup actions never double-count.
- **Reveal in Finder:** Click the magnifying glass icon on any row to inspect the exact file or folder in Finder before cleaning.
- **Safe by Default:** Uses `FileManager.trashItem` instead of permanent `rm -rf`.

## Screenshots

> <img width="475" height="310" alt="Screenshot 2026-12-17 at 10 29 26 PM" src="https://github.com/user-attachments/assets/9bcd56a9-b936-43a1-89cf-646a91d6d019" />

![Uploading Screenshot 2026-12-17 at 10.29.26 PM.png…]()


## Requirements

- macOS 14.0+ (Sonoma or newer)
- Xcode 15+ / Swift 5.9+

## Quick Start

### Option 1: Run from Xcode or Terminal
1. Clone the repository:
   ```bash
   git clone https://github.com/saikirank/DevStorageMonitor.git
   cd DevStorageMonitor
   ```
2. Double-click `Package.swift` to open in Xcode and press **`Cmd + R`**, or run directly from Terminal:
   ```bash
   swift run
   ```

### Option 2: Install as a Standalone Menu Bar App (No Xcode Needed)
Run this from inside the project folder to compile a release build, wrap it as a Dock-free `.app` bundle, sign it, and launch it:

```bash
swift build -c release
mkdir -p /Applications/DevStorageMonitor.app/Contents/MacOS
cp "$(swift build -c release --show-bin-path)/DevCleaner" /Applications/DevStorageMonitor.app/Contents/MacOS/DevStorageMonitor

cat << 'EOF' > /Applications/DevStorageMonitor.app/Contents/Info.plist
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>DevStorageMonitor</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.DevStorageMonitor</string>
    <key>CFBundleName</key>
    <string>DevStorageMonitor</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF

codesign --force --deep --sign - /Applications/DevStorageMonitor.app
open /Applications/DevStorageMonitor.app
```

To start it automatically on login, go to **System Settings → General → Login Items & Extensions → Open at Login**, click **`+`**, and select **`/Applications/DevStorageMonitor.app`**.

## Permissions & Troubleshooting

- **`Downloads` / `Documents` not showing up:** When running as a standalone app, macOS will prompt for folder access. Click **Allow**, then click the **Refresh** icon (or reopen the popover). You can also grant access anytime under **System Settings → Privacy & Security → Files and Folders**.
- **Updating after code changes:**
  ```bash
  killall DevStorageMonitor 2>/dev/null || true
  swift build -c release
  cp "$(swift build -c release --show-bin-path)/DevCleaner" /Applications/DevStorageMonitor.app/Contents/MacOS/DevStorageMonitor
  codesign --force --deep --sign - /Applications/DevStorageMonitor.app
  open /Applications/DevStorageMonitor.app
  ```

## Architecture (SOLID)

```text
DevCleaner/
├── Package.swift
├── README.md
├── .gitignore
└── Sources/
    └── DevCleaner/
        ├── Models.swift          # CleanItem, SafetyLevel, CleanAction, CleanProvider protocol
        ├── Providers.swift       # Modular scanners + DiskHelper utilities
        └── DevCleanerApp.swift   # @Observable ViewModel, recursive tree logic, MenuBarExtra UI
```

- **Single Responsibility:** Each scanner handles one source (`CuratedCacheProvider`, `LargeCacheDiscoveryProvider`, `SimulatorRuntimeProvider`, `LargeHomeFolderProvider`).
- **Open/Closed:** Add new scanners (Homebrew, Docker, Gradle, etc.) by conforming a new struct to `CleanProvider` without touching the ViewModel or UI.
- **Dependency Inversion:** `CleanerViewModel` depends only on `[any CleanProvider]`.

## Contributing

Issues and PRs are welcome! Great first contributions include adding providers for **Homebrew caches**, **Docker**, **Gradle**, or **CocoaPods**.

## License

MIT — feel free to fork, modify, and share.
