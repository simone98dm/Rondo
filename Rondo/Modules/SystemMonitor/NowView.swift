import AppKit
import SwiftUI

/// Popover Now tab: usage rings, network, the heaviest apps and the power controls.
struct NowView: View {
    private static let appCount = 4

    @Environment(SystemMonitorService.self) private var monitor
    @Environment(PopoverState.self) private var popover
    @Environment(ToastCenter.self) private var toasts
    @State private var processToKill: ProcessInfo?
    @State private var order = SystemMonitorService.GroupOrder.memory

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            rings
            network
            Divider()
            topApps
            Divider()
            PowerControls()
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .confirmationDialog(
            "Quit \(processToKill?.name ?? "process")?",
            isPresented: Binding(get: { processToKill != nil }, set: { if !$0 { processToKill = nil } }),
            titleVisibility: .visible
        ) {
            Button("Quit", role: .destructive) {
                if let process = processToKill { terminate(process) }
                processToKill = nil
            }
            Button("Cancel", role: .cancel) { processToKill = nil }
        } message: {
            Text("Asks the process to quit (SIGTERM). Unsaved work in it may be lost.")
        }
    }

    // MARK: Usage

    private var rings: some View {
        let snap = monitor.snapshot
        let cores = "\(Foundation.ProcessInfo.processInfo.activeProcessorCount) cores"
        return HStack(spacing: 6) {
            UsageRing(
                fraction: snap.cpuPercent / 100, label: "CPU",
                detail: cores + (snap.sensors.cpuTemperature.map { ", \(formatTemperature($0))" } ?? "")
            ) {
                popover.open(.systemMonitor)
            }
            UsageRing(fraction: snap.ramFraction, label: "Memory", detail: "\(formatBytes(snap.ramUsed)) of \(formatBytes(snap.ramTotal))") {
                popover.open(.systemMonitor)
            }
            UsageRing(
                fraction: snap.diskFraction, label: "Disk",
                detail: "\(formatBytes(max(0, snap.diskTotal - snap.diskUsed), style: .file)) free"
            ) {
                popover.open(.diskClean)
            }
        }
    }

    private var network: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Network").font(.callout.weight(.semibold))
                Text(monitor.localIP)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .accessibilityLabel("Local IP address \(monitor.localIP)")
                    .help("Local IP address")
            }
            Spacer()
            rate(monitor.snapshot.netIn, name: "Download", symbol: "arrow.down", color: Theme.download)
            rate(monitor.snapshot.netOut, name: "Upload", symbol: "arrow.up", color: Theme.upload)
        }
    }

    private func rate(_ value: Double, name: String, symbol: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(formatRate(value)).monospacedDigit()
        }
        .font(.callout)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(formatRate(value))")
    }

    // MARK: Apps

    private var topApps: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Top apps").font(.callout.weight(.semibold))
                Spacer()
                Picker("Sort apps by", selection: $order) {
                    ForEach(SystemMonitorService.GroupOrder.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            .padding(.bottom, 4)
            let groups = monitor.topGroups(Self.appCount, by: order)
            if groups.isEmpty {
                EmptyStateView(symbol: "hourglass", message: "Collecting process data…")
            }
            ForEach(groups) { group in
                GroupRow(group: group, order: order) {
                    // quitting a group means quitting its app process, not a helper
                    processToKill = monitor.snapshot.processes.first { $0.pid == group.rootPID } ?? group.members.first
                }
            }
            Button("All Processes") { popover.open(.systemMonitor) }
                .buttonStyle(.rondo)
                .font(.callout)
                .foregroundStyle(Color.accentColor)
                .padding(.leading, -6)
                .accessibilityHint("Opens the System Monitor window")
        }
    }

    private func terminate(_ process: ProcessInfo) {
        switch ProcessTerminator.terminate(pid: process.pid, name: process.name, expectedPath: process.path) {
        case .terminated: toasts.show("Asked \(process.name) to quit")
        case .refused(let message), .failed(let message): toasts.show(message, style: .error)
        }
    }
}

private struct GroupRow: View {
    let group: ProcessGroup
    let order: SystemMonitorService.GroupOrder
    let onQuit: () -> Void

    private var value: String {
        order == .memory ? formatBytes(group.ramBytes) : String(format: "%.0f%%", group.cpuPercent)
    }

    var body: some View {
        HStack(spacing: 8) {
            icon.frame(width: 20, height: 20).accessibilityHidden(true)
            Text(group.name).lineLimit(1).truncationMode(.middle)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(.secondary)
            Button(action: onQuit) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).frame(width: 22, height: 22)
            }
            .buttonStyle(.rondoIcon)
            .disabled(group.isSystem)
            .accessibilityLabel("Quit \(group.name)")
            .help(group.isSystem ? "System processes can't be quit here" : "Quit \(group.name)")
        }
        .font(.callout)
        .frame(height: 30)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(group.name), \(value)")
    }

    @ViewBuilder
    private var icon: some View {
        if let path = group.iconPath {
            Image(nsImage: IconCache.icon(forFile: path)).resizable()
        } else {
            Image(systemName: "gearshape.2.fill").foregroundStyle(.secondary)
        }
    }
}
