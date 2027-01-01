import SwiftUI

/// Everything Rondo needs from the Mac in one place: permissions and optional command-line programs.
struct SetupPane: View {
    @Environment(PermissionCenter.self) private var permissions
    @Environment(SettingsState.self) private var state
    @Environment(MoleService.self) private var mole
    @State private var checkID = 0

    var body: some View {
        Form {
            Section {
                PermissionStatusRow(
                    title: "Accessibility", detail: "Moves windows, runs the switcher and locks the keyboard",
                    isGranted: permissions.isAccessibilityGranted, pane: .accessibility)
                PermissionStatusRow(
                    title: "Screen Recording", detail: "Optional: live thumbnails in the window switcher",
                    isGranted: permissions.isScreenRecordingGranted, pane: .screenRecording)
                PermissionStatusRow(
                    title: "Full Disk Access", detail: "Optional: lets Disk Clean read the Trash and other protected folders. Mole gets this access too",
                    isGranted: permissions.isFullDiskAccessGranted, pane: .fullDiskAccess)
            } header: {
                Text("Permissions")
            } footer: {
                Text("Rondo notices changes by itself. For some permissions macOS asks to quit and reopen it.")
            }

            Section {
                ForEach(HelperApp.allCases) { DependencyRow(helper: $0) }
                    .id(checkID)  // re-runs the lookups on Check Again
                HStack {
                    Button("Check Again") {
                        permissions.refresh()
                        mole.refreshInstallation()
                        checkID += 1
                        Task { await state.refreshHelpers() }
                    }
                    Link("About Mole", destination: MoleService.homepage)
                }
            } header: {
                Text("Helper apps")
            } footer: {
                Text("Optional and free. Copy the command and run it in Terminal. Pages, Keynote and Numbers are used for iWork formats when installed.")
            }
        }
        .formStyle(.grouped)
    }
}

/// Granted / missing permission with a link to System Settings.
struct PermissionStatusRow: View {
    @Environment(PermissionCenter.self) private var permissions
    let title: String
    let detail: String
    let isGranted: Bool
    let pane: PermissionCenter.Pane

    var body: some View {
        HStack {
            Image(systemName: isGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(isGranted ? Color.green : Theme.warning)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if isGranted {
                Text("Granted").foregroundStyle(.secondary)
            } else {
                Button("Allow…") { permissions.request(pane) }
                    .accessibilityLabel("Allow \(title)")
                    .pointerStyle(.link)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isGranted ? "Granted" : "Not granted")
    }
}
