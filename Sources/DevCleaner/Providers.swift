import Foundation

// 1. Curated Developer Caches (Xcode, SwiftPM, Pip, Claude VM)
struct CuratedCacheProvider: CleanProvider {
    struct Target: Sendable {
        let name: String
        let relativePath: String
        let safety: SafetyLevel
        let note: String
        let defaultSelected: Bool
    }

    private let targets: [Target] = [
        Target(name: "Xcode DerivedData", relativePath: "Library/Developer/Xcode/DerivedData", safety: .safe, note: "Build intermediates; rebuilds on compile.", defaultSelected: true),
        Target(name: "iOS DeviceSupport", relativePath: "Library/Developer/Xcode/iOS DeviceSupport", safety: .safe, note: "iPhone debug symbols; re-extracts on plug-in.", defaultSelected: true),
        Target(name: "SwiftPM Cache", relativePath: "Library/Caches/org.swift.swiftpm", safety: .safe, note: "Swift package archives; re-fetches automatically.", defaultSelected: true),
        Target(name: "CoreSimulator Caches", relativePath: "Library/Developer/CoreSimulator/Caches", safety: .safe, note: "Simulator runtime caches.", defaultSelected: true),
        Target(name: "Pip Wheel Cache", relativePath: "Library/Caches/pip", safety: .safe, note: "Python download cache; venvs remain intact.", defaultSelected: true),
        Target(name: "Claude VM Bundle", relativePath: "Library/Application Support/Claude/vm_bundles", safety: .caution, note: "Linux VM image for Claude Cowork mode.", defaultSelected: false)
    ]

    func scan() async -> [CleanItem] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return targets.compactMap { target in
            let url = home.appendingPathComponent(target.relativePath)
            let bytes = DiskHelper.directorySize(at: url)
            guard bytes > 0 else { return nil }
            return CleanItem(
                id: target.relativePath,
                category: "Developer Caches",
                name: target.name,
                subtitle: target.note,
                safety: target.safety,
                sizeBytes: bytes,
                action: .trashDirectoryContents(url),
                isSelected: target.defaultSelected,
                children: DiskHelper.buildTree(at: url, maxDepth: 1, minChildBytes: 100 * 1_048_576)
            )
        }
    }

    func clean(_ item: CleanItem) async throws {
        try DiskHelper.performTrashAction(item.action)
    }
}

// 2. Dynamic Discovery: Finds any unknown ~/Library/Caches folder > 500 MB
struct LargeCacheDiscoveryProvider: CleanProvider {
    private let thresholdBytes: Int64 = 500 * 1_048_576 // 500 MB
    private let excludedNames: Set<String> = ["org.swift.swiftpm", "pip", "com.apple.bird"]

    func scan() async -> [CleanItem] {
        let cachesURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches")
        guard let folders = try? FileManager.default.contentsOfDirectory(
            at: cachesURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return folders.compactMap { folder in
            let name = folder.lastPathComponent
            guard !excludedNames.contains(name) else { return nil }
            let bytes = DiskHelper.directorySize(at: folder)
            guard bytes >= thresholdBytes else { return nil }
            return CleanItem(
                id: "dynamic-\(name)",
                category: "Large App Caches (>500 MB)",
                name: name,
                subtitle: folder.path,
                safety: .caution,
                sizeBytes: bytes,
                action: .trashDirectoryContents(folder),
                isSelected: false,
                children: DiskHelper.buildTree(at: folder, maxDepth: 2, minChildBytes: 100 * 1_048_576)
            )
        }
    }

    func clean(_ item: CleanItem) async throws {
        try DiskHelper.performTrashAction(item.action)
    }
}

// 3. iOS Simulator Runtimes via `xcrun simctl runtime list -j`
struct SimulatorRuntimeProvider: CleanProvider {
    private struct RuntimeRecord: Decodable {
        let identifier: String
        let platformIdentifier: String?
        let version: String?
        let sizeBytes: Int64?
        let state: String?
    }

    func scan() async -> [CleanItem] {
        guard let data = try? await DiskHelper.runProcess("/usr/bin/xcrun", args: ["simctl", "runtime", "list", "-j"]),
              let map = try? JSONDecoder().decode([String: RuntimeRecord].self, from: data) else {
            return []
        }

        // Sort newest version first so only older runtimes default to selected
        let sorted = map.values.sorted { ($0.version ?? "") > ($1.version ?? "") }
        return sorted.enumerated().compactMap { index, rt in
            let bytes = rt.sizeBytes ?? 0
            guard bytes > 0 else { return nil }
            let platform = rt.platformIdentifier?.components(separatedBy: ".").last ?? "Simulator"
            let isNewest = (index == 0)
            return CleanItem(
                id: rt.identifier,
                category: "Simulator Runtimes",
                name: "\(platform) \(rt.version ?? "")",
                subtitle: isNewest ? "Latest installed runtime (keep if active)" : "Older runtime image • UUID: \(rt.identifier.prefix(8))…",
                safety: isNewest ? .caution : .safe,
                sizeBytes: bytes,
                action: .deleteSimRuntime(uuid: rt.identifier),
                isSelected: !isNewest
            )
        }
    }

    func clean(_ item: CleanItem) async throws {
        guard case .deleteSimRuntime(let uuid) = item.action else { return }
        _ = try await DiskHelper.runProcess("/usr/bin/xcrun", args: ["simctl", "runtime", "delete", uuid])
    }
}

// 4. Forgotten Large Folder Discovery: Scans ~/ (including Downloads, Documents & hidden dot-folders) & App Support >= 1 GB
struct LargeHomeFolderProvider: CleanProvider {
    private let thresholdBytes: Int64 = 1 * 1_073_741_824 // 1 GB
    private let excludedHomeNames: Set<String> = [
        "Library", "Applications", "Desktop", "Movies", "Music", "Pictures", "Public", ".Trash"
    ]
    private let excludedAppSupportNames: Set<String> = [
        "Claude", "Code", "Google", "Apple", "MobileSync"
    ]

    func scan() async -> [CleanItem] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var discovered: [CleanItem] = []

        // 1. Top-level folders in ~/ (including Downloads, Documents, and hidden dot-folders like .ollama, .gradle, .cocoapods)
        if let homeEntries = try? FileManager.default.contentsOfDirectory(
            at: home,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) {
            for folder in homeEntries {
                let name = folder.lastPathComponent
                guard !excludedHomeNames.contains(name),
                      (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
                let bytes = DiskHelper.directorySize(at: folder)
                guard bytes >= thresholdBytes else { continue }
                discovered.append(CleanItem(
                    id: "home-large-\(name)",
                    category: "Large Folders (≥1 GB)",
                    name: name,
                    subtitle: folder.path,
                    safety: .caution,
                    sizeBytes: bytes,
                    action: .trashDirectoryContents(folder),
                    isSelected: false,
                    children: DiskHelper.buildTree(at: folder, maxDepth: 2, minChildBytes: 100 * 1_048_576)
                ))
            }
        }

        // 2. Large folders in ~/Library/Application Support
        let appSupport = home.appendingPathComponent("Library/Application Support")
        if let supportEntries = try? FileManager.default.contentsOfDirectory(
            at: appSupport,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for folder in supportEntries {
                let name = folder.lastPathComponent
                guard !excludedAppSupportNames.contains(name),
                      (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
                let bytes = DiskHelper.directorySize(at: folder)
                guard bytes >= thresholdBytes else { continue }
                discovered.append(CleanItem(
                    id: "appsupport-large-\(name)",
                    category: "Large Folders (≥1 GB)",
                    name: "\(name) (App Support)",
                    subtitle: folder.path,
                    safety: .caution,
                    sizeBytes: bytes,
                    action: .trashDirectoryContents(folder),
                    isSelected: false,
                    children: DiskHelper.buildTree(at: folder, maxDepth: 2, minChildBytes: 100 * 1_048_576)
                ))
            }
        }

        return discovered
    }

    func clean(_ item: CleanItem) async throws {
        try DiskHelper.performTrashAction(item.action)
    }
}

// Stateless Utility Helpers
enum DiskHelper {
    static func directorySize(at url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys)) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return total
    }

    static func buildTree(at url: URL, currentDepth: Int = 0, maxDepth: Int = 2, minChildBytes: Int64 = 100 * 1_048_576) -> [CleanItem]? {
        guard currentDepth < maxDepth,
              let entries = try? FileManager.default.contentsOfDirectory(
                  at: url,
                  includingPropertiesForKeys: [.isDirectoryKey, .totalFileAllocatedSizeKey, .fileSizeKey],
                  options: []
              ) else { return nil }

        var nodes: [CleanItem] = []
        for entry in entries {
            let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .totalFileAllocatedSizeKey, .fileSizeKey])
            let isDir = values?.isDirectory ?? false
            let size: Int64 = isDir
                ? directorySize(at: entry)
                : Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)

            guard size >= minChildBytes else { continue }

            let subChildren = isDir
                ? buildTree(at: entry, currentDepth: currentDepth + 1, maxDepth: maxDepth, minChildBytes: minChildBytes)
                : nil

            nodes.append(CleanItem(
                id: entry.path,
                category: "Subdirectory",
                name: entry.lastPathComponent,
                subtitle: isDir ? "Folder" : "File",
                safety: .caution,
                sizeBytes: size,
                action: .trashItem(entry),
                isSelected: false,
                children: subChildren?.isEmpty == true ? nil : subChildren
            ))
        }

        let sorted = nodes.sorted { $0.sizeBytes > $1.sizeBytes }
        return sorted.isEmpty ? nil : sorted
    }

    static func performTrashAction(_ action: CleanAction) throws {
        switch action {
        case .trashItem(let url):
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        case .trashDirectoryContents(let url):
            try trashContents(of: url)
        case .deleteSimRuntime:
            break
        }
    }

    static func trashContents(of url: URL) throws {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else { return }
        for child in children {
            try? fm.trashItem(at: child, resultingItemURL: nil)
        }
    }

    static func availableDiskBytes() -> Int64 {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    static func runProcess(_ launchPath: String, args: [String]) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: launchPath)
            process.arguments = args
            process.standardOutput = pipe
            process.terminationHandler = { _ in
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                continuation.resume(returning: data)
            }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
