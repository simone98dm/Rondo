import SwiftUI

/// Everything that moves or finds a window: zones, Window Ring, switcher and tiling suggestions.
struct WindowsPane: View {
    @Environment(WindowManagerService.self) private var windowManager
    @Environment(WindowRingService.self) private var ring
    @Environment(TabSwitchService.self) private var switcher
    @State private var zone = WindowZone.leftHalf

    var body: some View {
        Form {
            if !windowManager.isPermissionGranted {
                Section {
                    PermissionStatusRow(
                        title: "Accessibility", detail: "Needed to move windows and to switch between them",
                        isGranted: false, pane: .accessibility)
                }
            }
            zones
            ringSection
            switcherSection
            suggestions
        }
        .formStyle(.grouped)
    }

    private var zones: some View {
        Section {
            ZoneGrid(selection: zone, caption: { windowManager.shortcuts[$0.rawValue]?.displayString ?? "None" }) { zone = $0 }
                .padding(.vertical, 4)
            ZoneShortcutRow(zone: zone)
        } header: {
            Text("Zone shortcuts")
        } footer: {
            Text("Pick a zone, then record its shortcut. Shortcuts need ⌘, ⌃ or ⌥ so they never block typing.")
        }
    }

    private var ringSection: some View {
        @Bindable var ring = ring
        return Section("Window Ring") {
            Toggle(isOn: $ring.isRingEnabled) {
                Text("Show the ring")
                Text("Hold \(ring.triggerDisplay), move toward a zone and release. Release in the middle to cancel.")
            }
            .accessibilityLabel("Show the ring")
            LabeledContent("Keys to hold") {
                ModifierRecorder(flags: ring.trigger, actionName: "Window Ring") { ring.trigger = $0 }
            }
            Picker("Size", selection: $ring.ringSize) {
                ForEach(WindowRingService.RingSize.allCases) { Text($0.title).tag($0) }
            }
            .accessibilityLabel("Size")
            Toggle("Preview where the window will go", isOn: $ring.showsPreview)
                .accessibilityLabel("Preview where the window will go")
            Toggle("Haptic feedback on trackpads", isOn: $ring.usesHaptics)
                .accessibilityLabel("Haptic feedback on trackpads")
        }
    }

    private var switcherSection: some View {
        Section {
            Toggle(isOn: Binding(get: { switcher.isEnabled }, set: { switcher.setEnabled($0) })) {
                Text("Enable window switcher")
                Text("Shows every window, including several of the same app.")
            }
            .accessibilityLabel("Enable window switcher")
            .disabled(!switcher.isPermissionGranted)
            LabeledContent("Activation shortcut") {
                ShortcutRecorder(binding: switcher.hotkey, actionName: "Window Switcher") { switcher.setHotkey($0) }
            }
        } header: {
            Text("Window Switcher")
        } footer: {
            Text("Hold the modifier and press Tab / ⇧Tab or ← → to move, Q to quit the selected app. Release it (or press Return) to switch, Esc to cancel.")
        }
    }

    private var suggestions: some View {
        @Bindable var service = windowManager
        return Section("After a snap") {
            Toggle(isOn: $service.isAutoLayoutEnabled) {
                Text("Suggest windows for the free space")
                Text("After a window snaps to a side, pick another open window to fill the rest of the screen.")
            }
            .accessibilityLabel("Suggest windows for the free space")
            Picker("Hide suggestions after", selection: $service.autoLayoutDelay) {
                ForEach(WindowManagerService.autoLayoutDelays, id: \.self) { Text("\(Int($0)) seconds").tag($0) }
            }
            .accessibilityLabel("Hide suggestions after")
            .disabled(!service.isAutoLayoutEnabled)
        }
    }
}
