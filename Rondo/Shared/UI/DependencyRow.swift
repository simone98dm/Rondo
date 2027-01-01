import AppKit
import RondoCore
import SwiftUI

/// Optional command-line programs Rondo runs when they're installed.
enum HelperApp: String, CaseIterable, Identifiable {
    case mole = "mo", ffmpeg, cwebp

    var id: Self { self }
    var name: String { self == .mole ? "Mole" : rawValue }

    var purpose: String {
        switch self {
        case .mole: "disk analysis and Disk Clean"
        case .ffmpeg: "video and audio"
        case .cwebp: "WebP output"
        }
    }

    var install: String {
        switch self {
        case .mole: MoleService.installCommand
        case .ffmpeg: "brew install ffmpeg"
        case .cwebp: "brew install webp"
        }
    }

    /// Where the program is, or nil. Runs a lookup, so it stays off the main thread.
    func locate() async -> String? {
        let command = rawValue
        return await Task.detached { Shell.which(command) }.value
    }
}

/// Whether a command-line helper is installed, with a copyable install command.
struct DependencyRow: View {
    let helper: HelperApp
    @State private var path: String?
    @State private var checked = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: path != nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(path != nil ? Color.green : Theme.warning)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(helper.name) · \(helper.purpose)")
                Text(path ?? (checked ? "Not found: \(helper.install)" : "Checking…"))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer()
            if checked, path == nil {
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(helper.install, forType: .string)
                }
                .accessibilityLabel("Copy install command for \(helper.name)")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(path != nil ? "Installed" : "Not installed")
        .task {
            path = await helper.locate()
            checked = true
        }
    }
}
