import SwiftUI

/// Now, Windows and Files mirror the popover's tabs; Setup gathers everything Rondo needs from the Mac.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general, now, windows, files, setup

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .now: "Now"
        case .windows: "Windows"
        case .files: "Files"
        case .setup: "Setup"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .now: "gauge.with.dots.needle.33percent"
        case .windows: "rectangle.3.group"
        case .files: "arrow.triangle.2.circlepath"
        case .setup: "checklist"
        }
    }

    /// Extra words the sidebar search matches.
    var keywords: [String] {
        switch self {
        case .general: ["login", "startup", "updates", "reset", "version", "help", "about", "github"]
        case .now:
            [
                "menu bar", "status", "cpu", "memory", "ram", "network", "disk", "stats", "style", "interval", "sampling", "frequency",
                "power", "sleep", "awake", "caffeinate", "keyboard", "cleaning", "display",
            ]
        case .windows:
            [
                "window manager", "shortcuts", "zones", "snap", "tiling", "keyboard", "suggestions", "ring", "radial", "trigger",
                "control option", "preview", "mouse", "loop", "switcher", "alt tab", "hotkey", "thumbnails",
            ]
        case .files: ["file converter", "convert", "wheel", "drag", "pdf", "image", "video", "tools", "recent"]
        case .setup:
            [
                "permissions", "accessibility", "screen recording", "thumbnails", "full disk access", "ffmpeg", "cwebp", "webp", "mole",
                "disk clean", "helpers", "install",
            ]
        }
    }

    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return true }
        return title.lowercased().contains(query) || keywords.contains { $0.contains(query) }
    }
}

@Observable
final class SettingsState {
    var section: SettingsSection = .general
    var search = ""

    /// Command-line helpers that aren't installed, for the Setup badge.
    private(set) var missingHelpers = 0

    func refreshHelpers() async {
        var missing = 0
        for helper in HelperApp.allCases where await helper.locate() == nil { missing += 1 }
        missingHelpers = missing
    }

    var visibleSections: [SettingsSection] { SettingsSection.allCases.filter { $0.matches(search) } }
}

struct SettingsView: View {
    static let minSize = CGSize(width: 760, height: 540)

    @Environment(SettingsState.self) private var state
    @Environment(PermissionCenter.self) private var permissions

    /// Permissions and helpers still missing, optional ones included.
    private var missingSetup: Int { permissions.missingCount + state.missingHelpers }

    var body: some View {
        @Bindable var state = state
        NavigationSplitView {
            List(
                state.visibleSections,
                selection: Binding(
                    get: { state.section },
                    set: { if let section = $0 { state.section = section } }
                )
            ) { section in
                Label(section.title, systemImage: section.symbol)
                    .badge(section == .setup ? missingSetup : 0)
                    .tag(section)
            }
            .searchable(text: $state.search, placement: .sidebar, prompt: "Search settings")
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
        } detail: {
            pane
                .navigationTitle(state.section.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(minWidth: Self.minSize.width, minHeight: Self.minSize.height)
        .toastOverlay()
        .task { await state.refreshHelpers() }
    }

    @ViewBuilder
    private var pane: some View {
        switch state.section {
        case .general: GeneralPane()
        case .now: NowPane()
        case .windows: WindowsPane()
        case .files: FilesPane()
        case .setup: SetupPane()
        }
    }
}
