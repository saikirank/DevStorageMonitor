import Foundation
import SwiftUI

enum SafetyLevel: String, Sendable {
    case safe = "Safe"
    case caution = "Caution"

    var color: Color {
        self == .safe ? .green : .orange
    }
}

enum CleanAction: Sendable {
    case trashItem(URL)               // Trashes a specific file or subfolder
    case trashDirectoryContents(URL)  // Empties contents of a cache/parent folder
    case deleteSimRuntime(uuid: String)
}

struct CleanItem: Identifiable, Sendable {
    let id: String
    let category: String
    let name: String
    let subtitle: String
    let safety: SafetyLevel
    let sizeBytes: Int64
    let action: CleanAction
    var isSelected: Bool
    var children: [CleanItem]? = nil  // Enables recursive SwiftUI OutlineGroup tree
}

// Open/Closed + Dependency Inversion: Add new scanners without touching ViewModel or UI
protocol CleanProvider: Sendable {
    func scan() async -> [CleanItem]
    func clean(_ item: CleanItem) async throws
}
