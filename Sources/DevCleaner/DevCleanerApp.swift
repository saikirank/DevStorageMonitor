import SwiftUI
import AppKit

@MainActor
@Observable
final class CleanerViewModel {
    var items: [CleanItem] = []
    var freeBytes: Int64 = DiskHelper.availableDiskBytes()
    var isScanning = false
    var statusMessage: String?

    private let providers: [any CleanProvider]

    init(providers: [any CleanProvider] = [
        CuratedCacheProvider(),
        SimulatorRuntimeProvider(),
        LargeCacheDiscoveryProvider(),
        LargeHomeFolderProvider()
    ]) {
        self.providers = providers
    }

    var isLowDiskSpace: Bool {
        freeBytes < 25 * 1_073_741_824 // Warn under 25 GB free
    }

    var selectedBytes: Int64 {
        Self.sumSelected(in: items)
    }

    func refresh() async {
        isScanning = true
        freeBytes = DiskHelper.availableDiskBytes()

        var results: [CleanItem] = []
        await withTaskGroup(of: [CleanItem].self) { group in
            for provider in providers {
                group.addTask { await provider.scan() }
            }
            for await batch in group {
                results.append(contentsOf: batch)
            }
        }

        items = results.sorted { $0.sizeBytes > $1.sizeBytes }
        isScanning = false
    }

    func cleanSelected() async {
        isScanning = true
        let selectedItems = Self.collectSelected(in: items)
        var reclaimed: Int64 = 0

        for item in selectedItems {
            for provider in providers {
                try? await provider.clean(item)
            }
            reclaimed += item.sizeBytes
        }

        statusMessage = "Reclaimed \(ByteFormatter.string(reclaimed))"
        await refresh()
    }

    private static func sumSelected(in nodes: [CleanItem]) -> Int64 {
        nodes.reduce(0) { total, node in
            if node.isSelected {
                // Parent is selected: count its full size and skip children to avoid double-counting
                return total + node.sizeBytes
            } else if let children = node.children {
                return total + sumSelected(in: children)
            }
            return total
        }
    }

    private static func collectSelected(in nodes: [CleanItem]) -> [CleanItem] {
        var result: [CleanItem] = []
        for node in nodes {
            if node.isSelected {
                result.append(node)
            } else if let children = node.children {
                result.append(contentsOf: collectSelected(in: children))
            }
        }
        return result
    }
}

enum ByteFormatter {
    static func string(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

@main
struct DevCleanerApp: App {
    @State private var vm = CleanerViewModel()

    init() {
        // Run as a pure menu bar utility without cluttering the Dock
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            CleanerPopoverView(vm: vm)
                .frame(width: 480, height: 540)
        } label: {
            Label {
                Text(ByteFormatter.string(vm.freeBytes))
            } icon: {
                Image(systemName: vm.isLowDiskSpace ? "exclamationmark.triangle.fill" : "internaldrive")
            }
        }
        .menuBarExtraStyle(.window)
    }
}

struct CleanerPopoverView: View {
    @Bindable var vm: CleanerViewModel
    @State private var confirmClean = false

    var body: some View {
        VStack(spacing: 0) {
            // Modern Translucent Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dev Storage Monitor")
                        .font(.headline)
                    Text("\(ByteFormatter.string(vm.freeBytes)) available on Macintosh HD")
                        .font(.caption)
                        .foregroundStyle(vm.isLowDiskSpace ? .orange : .secondary)
                }
                Spacer()
                Button {
                    Task { await vm.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(vm.isScanning)
            }
            .padding()
            .background(.ultraThinMaterial)

            Divider()

            // Expandable Tree List
            if vm.items.isEmpty && !vm.isScanning {
                ContentUnavailableView(
                    "Storage is Clean",
                    systemImage: "checkmark.seal",
                    description: Text("No large developer caches, folders, or unused runtimes found.")
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    OutlineGroup($vm.items, children: \.children) { $item in
                        HStack(spacing: 8) {
                            Toggle("", isOn: $item.isSelected)
                                .labelsHidden()

                            Image(systemName: item.children != nil ? "folder.fill" : "doc.fill")
                                .foregroundStyle(item.children != nil ? .blue : .secondary)
                                .font(.caption)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(item.name)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    Text(item.safety.rawValue)
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(item.safety.color.opacity(0.15))
                                        .foregroundStyle(item.safety.color)
                                        .clipShape(Capsule())
                                }
                                Text(item.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            if let revealURL = item.revealURL {
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([revealURL])
                                } label: {
                                    Image(systemName: "magnifyingglass")
                                        .font(.caption)
                                }
                                .buttonStyle(.borderless)
                                .help("Reveal in Finder")
                            }

                            Text(ByteFormatter.string(item.sizeBytes))
                                .font(.caption.monospacedDigit().bold())
                        }
                        .padding(.vertical, 2)
                    }
                }
                .listStyle(.inset)
            }

            Divider()

            // Footer Bar
            HStack {
                if let msg = vm.statusMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(.green)
                } else {
                    Text("Selected: \(ByteFormatter.string(vm.selectedBytes))")
                        .font(.caption.bold())
                }

                Spacer()

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.secondary)

                Button("Clean Selected") {
                    confirmClean = true
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(vm.selectedBytes == 0 || vm.isScanning)
            }
            .padding(12)
            .background(.ultraThinMaterial)
        }
        .task { await vm.refresh() }
        .onAppear {
            // Re-scan automatically when the menu bar popover is opened
            Task { await vm.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Re-scan automatically when returning from System Settings or Finder
            Task { await vm.refresh() }
        }
        .confirmationDialog("Clean \(ByteFormatter.string(vm.selectedBytes))?", isPresented: $confirmClean) {
            Button("Clean Now", role: .destructive) {
                Task { await vm.cleanSelected() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Selected files and caches move to Trash; Simulator runtimes are removed via simctl.")
        }
    }
}

private extension CleanItem {
    var revealURL: URL? {
        switch action {
        case .trashItem(let url), .trashDirectoryContents(let url):
            return url
        case .deleteSimRuntime:
            return nil
        }
    }
}
