import AppKit
import RondoCore
import SwiftUI

/// The drag wheels: their keys, where results go, and help.
struct FilesPane: View {
    @Environment(FileConverterController.self) private var converter

    var body: some View {
        @Bindable var settings = converter.settings
        Form {
            Section {
                Toggle(isOn: Binding(get: { settings.isEnabled }, set: { converter.setEnabled($0) })) {
                    Text("Open wheels while dragging files")
                    Text("Start dragging a file and tap one of the keys below.")
                }
                .accessibilityLabel("Open wheels while dragging files")
            }
            Group {
                Section {
                    ForEach(WheelKind.allCases, id: \.self) { modifierPicker($0, settings: settings) }
                    if settings.hasConflict {
                        Label("Two wheels share the same keys; the first one wins.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.warning)
                    }
                    Button("Restore Default Keys") { settings.binding = .default }
                        .pointerStyle(.link)
                } header: {
                    Text("While you drag a file, tap")
                } footer: {
                    Text("With a wheel open: arrows move, Return picks (or opens the full list), Esc closes.")
                }

                Section("Save results") {
                    Picker("Location", selection: $settings.useCustomFolder) {
                        Text("Next to the original").tag(false)
                        Text("In a folder").tag(true)
                    }
                    .accessibilityLabel("Location")
                    if settings.useCustomFolder {
                        LabeledContent("Folder") {
                            HStack {
                                Text(settings.customFolder).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                                Button("Choose…") { chooseFolder(settings) }.pointerStyle(.link)
                            }
                        }
                    }
                    Toggle("Reveal results in Finder", isOn: $settings.revealOutput)
                        .accessibilityLabel("Reveal results in Finder")
                }

                Section {
                    Button("Clear Recent Results") { settings.clearRecents() }
                        .disabled(settings.recents.isEmpty)
                    Button("How the Wheels Work") { converter.showOnboarding() }
                } footer: {
                    Text("Everything runs locally; files never leave your Mac.")
                }
                .pointerStyle(.link)
            }
            .disabled(!settings.isEnabled)
        }
        .formStyle(.grouped)
    }

    private func modifierPicker(
        _ kind: WheelKind, settings: ConverterSettings
    ) -> some View {
        let options: [(String, UInt)] =
            ModifierBinding.choices.map { ($0.0, $0.1.rawValue) }
            + [("⌥⇧ Option + Shift", NSEvent.ModifierFlags([.option, .shift]).rawValue)]
        let keyPath = kind.bindingKey
        return Picker(
            selection: Binding(
                get: { settings.binding[keyPath: keyPath] },
                set: { settings.binding[keyPath: keyPath] = $0 })
        ) {
            ForEach(options, id: \.1) { Text($0.0).tag($0.1) }
        } label: {
            Text(kind.title)
            Text(kind.summary)
        }
        .accessibilityLabel("\(kind.title) wheel")
    }

    private func chooseFolder(_ settings: ConverterSettings) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url { settings.customFolder = url.path }
    }
}
