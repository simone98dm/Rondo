import ServiceManagement
import SwiftUI

struct GeneralPane: View {
    @Environment(PopoverState.self) private var popover
    @Environment(AppSettings.self) private var settings
    @Environment(WindowManagerService.self) private var windowManager
    @Environment(TabSwitchService.self) private var tabSwitch
    @Environment(ToastCenter.self) private var toasts
    @Environment(WindowRingService.self) private var ring
    @Environment(FileConverterController.self) private var converter
    @Environment(UpdateChecker.self) private var updates
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchError: String?
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin)) {
                    Text("Launch at login")
                    Text("Start Rondo automatically when you log in.")
                }
                .accessibilityLabel("Launch at login")
                if let launchError {
                    Label(launchError, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                }
            }

            Section {
                Toggle(isOn: Binding(get: { updates.isEnabled }, set: { updates.isEnabled = $0 })) {
                    Text("Check for updates daily")
                    Text("Ask to open the GitHub release page when a new version is out.")
                }
                .accessibilityLabel("Check for updates daily")
            } header: {
                Text("Updates")
            }

            Section("About") {
                LabeledContent("Version", value: version)
                Button {
                    popover.open(.about)
                } label: {
                    Label("About Rondo…", systemImage: "info.circle")
                }
                .pointerStyle(.link)
                Button {
                    popover.open(.welcome)
                } label: {
                    Label("Show Welcome…", systemImage: "hand.wave")
                }
                .pointerStyle(.link)
                Link(destination: URL(string: "https://github.com/simone98dm/rondo")!) {
                    Label("Project on GitHub", systemImage: "arrow.up.forward.square")
                }
                .pointerStyle(.link)
                Link(destination: URL(string: "https://github.com/simone98dm/rondo/issues")!) {
                    Label("Report a problem", systemImage: "exclamationmark.bubble")
                }
                .pointerStyle(.link)
            }

            Section {
                Button("Reset All Settings…", role: .destructive) { confirmReset = true }
                    .pointerStyle(.link)
            } footer: {
                Text("Clears shortcuts, menu bar options and feature switches.")
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Reset all settings?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) {
                settings.resetAll()
                windowManager.reset()
                tabSwitch.reset()
                ring.reset()
                converter.settings.reset()
                updates.reset()
                converter.apply()
                toasts.show("All settings were reset")
            }
        } message: {
            Text("This can't be undone.")
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchError = nil
        } catch {
            launchError = "Couldn't change the login item: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
