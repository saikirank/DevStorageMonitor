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

<img width="475" height="310" alt="Screenshot 2026-12-17 at 10 29 26 PM" src="https://github.com/user-attachments/assets/efa442d9-c119-47a1-ba37-d023695dae75" />

## Requirements

- macOS 14.0+ (Sonoma or newer)
- Xcode 15+ / Swift 5.9+

## Quick Start

### Option 1: Run from Xcode or Terminal
1. Clone the repository:
   ```bash
   git clone [https://github.com/saikirank/DevStorageMonitor.git](https://github.com/saikirank/DevStorageMonitor.git)
   cd DevStorageMonitor
