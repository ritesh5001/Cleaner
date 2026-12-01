import SwiftUI
import AppKit

enum SidebarItem: String, CaseIterable, Identifiable, Hashable {
    case dashboard, smartScan, explorer, appStorage, largeFiles, duplicates, organizer, uninstaller, maintenance, agent, assistant, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "Overview"
        case .smartScan: "Smart Scan"
        case .largeFiles: "Large & Old Files"
        case .duplicates: "Duplicates"
        case .explorer: "Storage Explorer"
        case .appStorage: "Storage by App"
        case .organizer: "Organizer"
        case .uninstaller: "Uninstaller"
        case .maintenance: "Memory & Maintenance"
        case .agent: "Cleanup Agent"
        case .assistant: "AI Assistant"
        case .settings: "Settings"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: "gauge.with.dots.needle.67percent"
        case .smartScan: "sparkles"
        case .largeFiles: "doc.badge.ellipsis"
        case .duplicates: "doc.on.doc"
        case .explorer: "chart.bar.doc.horizontal"
        case .appStorage: "square.grid.3x3.square"
        case .organizer: "folder.badge.gearshape"
        case .uninstaller: "xmark.app"
        case .maintenance: "memorychip"
        case .agent: "wand.and.sparkles"
        case .assistant: "bubble.left.and.text.bubble.right"
        case .settings: "gearshape"
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var selection: SidebarItem? = .dashboard

    // Live stats live in SystemStats so their periodic updates only refresh the screens that
    // show them — not the whole window. (Rebuilding the whole window every 4 s for hours
    // eventually left it blank.)
    let stats = SystemStats.shared
    var disk: DiskInfo { stats.disk }
    var memory: MemoryInfo { stats.memory }
    var hasFullDiskAccess: Bool { stats.hasFullDiskAccess }

    let junk = JunkScanner()
    let largeFiles = LargeFileFinder()
    let duplicates = DuplicateFinder()
    let explorer = ExplorerModel()
    let appStorage = AppStorageModel()
    let organizer = OrganizerModel()
    let uninstaller = UninstallerModel()
    let maintenance = MaintenanceModel()
    let assistant = AssistantModel()
    let agent = AgentModel()

    init() {
        maintenance.loadSnapshots()
    }

    func refreshStats() { stats.refresh(force: true) }
}

/// Disk / memory / permission stats, refreshed every few seconds — but only while one of the
/// app's windows is actually visible, and only published when the numbers really change.
@MainActor
final class SystemStats: ObservableObject {
    static let shared = SystemStats()

    @Published private(set) var disk = DiskInfo.current()
    @Published private(set) var memory = MemoryInfo.current()
    @Published private(set) var hasFullDiskAccess = FullDiskAccess.isGranted

    private var timer: Timer?

    private init() {
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            Task { @MainActor in SystemStats.shared.refresh(force: false) }
        }
        timer?.tolerance = 1
    }

    func refresh(force: Bool) {
        // Skip work while nothing is on screen (hidden, minimized, in the Stage Manager strip).
        if !force, !NSApp.windows.contains(where: { $0.isVisible && $0.occlusionState.contains(.visible) }) { return }
        let d = DiskInfo.current()
        if abs(d.free - disk.free) > 50_000_000 || abs(d.availableIncludingPurgeable - disk.availableIncludingPurgeable) > 50_000_000 || d.total != disk.total {
            disk = d
        }
        let m = MemoryInfo.current()
        if abs(m.used - memory.used) > 50_000_000 || abs(m.swapUsed - memory.swapUsed) > 50_000_000 || m.pressureLevel != memory.pressureLevel {
            memory = m
        }
        let fda = FullDiskAccess.isGranted
        if fda != hasFullDiskAccess { hasFullDiskAccess = fda }
    }
}
