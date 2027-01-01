import AppKit
import RondoCore
import SwiftUI
import UniformTypeIdentifiers

/// Popover Files tab: a drop zone, the three wheels with their keys (also buttons, the accessible
/// alternative to dragging) and recent results.
struct ConverterView: View {
    private static let recentCount = 4

    @Environment(FileConverterController.self) private var converter
    @State private var isTargeted = false
    @State private var droppedFiles: [URL] = []

    private var settings: ConverterSettings { converter.settings }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if settings.isEnabled {
                dropZone
                wheels
                recents
            } else {
                EmptyStateView(
                    symbol: "power", message: "The File Converter is off. Turn it on to use the drag wheels.",
                    actionTitle: "Turn On"
                ) { converter.setEnabled(true) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private var dropTitle: String {
        switch droppedFiles.count {
        case 0: "Drop files here"
        case 1: droppedFiles[0].lastPathComponent
        default: "\(droppedFiles.count) files"
        }
    }

    private var dropZone: some View {
        VStack(spacing: 8) {
            Image(systemName: isTargeted || !droppedFiles.isEmpty ? "tray.and.arrow.down.fill" : "tray.and.arrow.down")
                .font(.system(size: 26))
                .foregroundStyle(isTargeted ? Color.accentColor : .secondary)
                .accessibilityHidden(true)
            Text(dropTitle).font(.callout.weight(.semibold)).lineLimit(1).truncationMode(.middle)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: 112)
        .background(RoundedRectangle(cornerRadius: 12).fill(isTargeted ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04)))
        .overlay(
            RoundedRectangle(cornerRadius: 12).strokeBorder(
                isTargeted ? Color.accentColor : .secondary.opacity(0.5),
                style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            loadURLs(providers)
            return true
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Drop zone. \(dropTitle)")
    }

    private var wheels: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(droppedFiles.isEmpty ? "Tap a key while you drag, or click to choose files" : "What do you want to do?")
                .font(.callout.weight(.semibold))
                .padding(.bottom, 2)
            ForEach(WheelKind.allCases, id: \.self) { kind in
                Button {
                    start(kind)
                } label: {
                    HStack(spacing: 12) {
                        Text(settings.binding.keySymbols(for: kind))
                            .font(.body.weight(.semibold))
                            .frame(minWidth: 30, minHeight: 28)
                            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                        Text(kind.title).fontWeight(.semibold).frame(width: 60, alignment: .leading)
                        Text(kind.summary).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    .font(.callout)
                }
                .buttonStyle(.rondoRow)
                .padding(.horizontal, -8)
                .accessibilityLabel("\(kind.title), \(kind.summary)")
                .accessibilityHint(droppedFiles.isEmpty ? "Chooses files first" : "Uses the dropped files")
            }
        }
    }

    private func start(_ kind: WheelKind) {
        guard droppedFiles.isEmpty else {
            converter.offer(kind, for: droppedFiles, at: NSEvent.mouseLocation)
            return
        }
        switch kind {
        case .convert: converter.chooseConvert()
        case .tools: converter.chooseTools()
        case .actions: converter.chooseActions()
        }
    }

    @ViewBuilder
    private var recents: some View {
        let existing = settings.recents.filter { FileManager.default.fileExists(atPath: $0) }
        if !existing.isEmpty {
            Divider()
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Recent results").font(.callout.weight(.semibold))
                    Spacer()
                    Button("Clear") { settings.clearRecents() }.buttonStyle(.rondo).font(.callout)
                }
                ForEach(existing.prefix(Self.recentCount), id: \.self) { path in
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                    } label: {
                        HStack(spacing: 8) {
                            Image(nsImage: IconCache.icon(forFile: path)).resizable().frame(width: 18, height: 18)
                            Text((path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                            Spacer()
                        }
                        .font(.callout)
                    }
                    .buttonStyle(.rondoRow)
                    .padding(.horizontal, -8)
                    .accessibilityHint("Shows the file in Finder")
                }
            }
        }
    }

    private func loadURLs(_ providers: [NSItemProvider]) {
        droppedFiles = []
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                DispatchQueue.main.async { droppedFiles.append(url) }
            }
        }
    }
}

extension WheelKind {
    var summary: String {
        switch self {
        case .convert: "to another format"
        case .tools: "compress, crop, metadata"
        case .actions: "copy, move, AirDrop"
        }
    }

    var bindingKey: WritableKeyPath<ModifierBinding, UInt> {
        switch self {
        case .convert: \.convert
        case .tools: \.tools
        case .actions: \.actions
        }
    }
}

extension ModifierBinding {
    /// The keys that open a wheel, e.g. "⇧".
    func keySymbols(for kind: WheelKind) -> String {
        ShortcutBinding.modifierSymbols(CGEventFlags(rawValue: UInt64(self[keyPath: kind.bindingKey])))
    }
}
