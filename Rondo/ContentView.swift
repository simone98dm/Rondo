import SwiftUI

enum AppTab: Int, CaseIterable, Identifiable {
    case now, windows, files

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .now: "Now"
        case .windows: "Windows"
        case .files: "Files"
        }
    }

    /// ⌘1…⌘n
    var shortcut: KeyEquivalent { KeyEquivalent(Character(String(rawValue + 1))) }
}

/// Popover navigation, shared so any view can switch tabs or open a window.
@Observable
final class PopoverState {
    var selectedTab: AppTab = .now
    /// Tabs opened at least once; kept alive afterwards so their state survives.
    private(set) var visitedTabs: Set<AppTab> = [.now]
    enum Destination: Equatable {
        case settings(SettingsSection?)
        case systemMonitor
        case diskClean
        case about
        case welcome
    }

    /// Opens a window outside the popover (wired by AppDelegate).
    @ObservationIgnored var open: (Destination) -> Void = { _ in }

    func select(_ tab: AppTab) {
        visitedTabs.insert(tab)
        selectedTab = tab
    }

    func selectAdjacent(_ offset: Int) {
        let all = AppTab.allCases
        let index = (selectedTab.rawValue + offset + all.count) % all.count
        select(all[index])
    }
}

struct ContentView: View {
    static let width: CGFloat = 380

    @Environment(PopoverState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack(alignment: .top) {
                ForEach(AppTab.allCases) { tab in
                    if state.visitedTabs.contains(tab) {
                        let isSelected = state.selectedTab == tab
                        page(for: tab)
                            .fixedSize(horizontal: false, vertical: true)
                            // hidden tabs stay alive but take no height: the popover hugs the selected one
                            .frame(height: isSelected ? nil : 0, alignment: .top)
                            .clipped()
                            .opacity(isSelected ? 1 : 0)
                            .allowsHitTesting(isSelected)
                            .disabled(!isSelected)
                            .accessibilityHidden(!isSelected)
                    }
                }
            }
        }
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .toastOverlay()
    }

    private var header: some View {
        HStack(spacing: 8) {
            tabBar
            settingsButton
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = state.selectedTab == tab
                Button {
                    state.select(tab)
                } label: {
                    Text(tab.title)
                        .font(.callout.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .foregroundStyle(isSelected ? Color.white : .primary)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: Theme.cornerRadius)
                                    .fill(Color.accentColor)
                            }
                        }
                }
                .buttonStyle(.rondoTile)
                .keyboardShortcut(tab.shortcut, modifiers: .command)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityHint("Command \(tab.rawValue + 1)")
                .help("\(tab.title) (⌘\(tab.rawValue + 1))")
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: Theme.cornerRadius + 3))
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) {
            state.selectAdjacent(-1); return .handled
        }
        .onKeyPress(.rightArrow) {
            state.selectAdjacent(1); return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }

    private var settingsButton: some View {
        Button {
            state.open(.settings(nil))
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .frame(width: 26, height: 26)
        }
        .buttonStyle(.rondoIcon)
        .keyboardShortcut(",", modifiers: .command)
        .accessibilityLabel("Settings")
        .help("Settings (⌘,)")
    }

    @ViewBuilder
    private func page(for tab: AppTab) -> some View {
        switch tab {
        case .now: NowView()
        case .windows: WindowManagerView()
        case .files: ConverterView()
        }
    }
}
