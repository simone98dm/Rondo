import SwiftUI

/// Popover Windows tab: snap the window that was in front, give the zone a shortcut, and see the two gestures.
struct WindowManagerView: View {
    @Environment(WindowManagerService.self) private var service
    @Environment(WindowRingService.self) private var ring
    @Environment(TabSwitchService.self) private var switcher
    @Environment(PopoverState.self) private var popover
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var zone = WindowZone.leftHalf

    private static let previewHeight: CGFloat = 176

    var body: some View {
        if service.isPermissionGranted {
            VStack(alignment: .leading, spacing: 12) {
                target
                preview
                ZoneGrid(selection: zone) { choice in
                    zone = choice
                    service.snapCapturedWindow(to: choice)
                }
                ZoneShortcutRow(zone: zone)
                Divider()
                gesture("Window Ring", detail: ring.isRingEnabled ? "Hold \(ring.triggerDisplay) and move" : nil)
                gesture("Window Switcher", detail: switcherHint)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        } else {
            PermissionView()
        }
    }

    private var target: some View {
        Group {
            if let name = service.snapTarget?.appName {
                Text("\(Text(name).fontWeight(.semibold)) moves to \(zone.displayName)")
            } else {
                Text("Bring a window to the front, then open Rondo to move it.").foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .lineLimit(1)
        .minimumScaleFactor(0.9)
    }

    private var preview: some View {
        GeometryReader { proxy in
            let frame = zone.frame(in: CGRect(origin: .zero, size: proxy.size))
            RoundedRectangle(cornerRadius: 7)
                .fill(.background)
                .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                .padding(3)
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: proxy.size.height - frame.maxY)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: zone)
        }
        .padding(5)
        .frame(height: Self.previewHeight)
        .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }

    private var switcherHint: String? {
        guard switcher.isEnabled, let hotkey = switcher.hotkey else { return nil }
        return "\(hotkey.displayString), then Tab"
    }

    /// How to use a gesture, or a way to turn it on (`detail` nil).
    private func gesture(_ title: String, detail: String?) -> some View {
        HStack {
            Text(title).font(.callout.weight(.semibold))
            Spacer()
            if let detail {
                Text(detail).font(.callout).foregroundStyle(.secondary)
            } else {
                Button("Set Up…") { popover.open(.settings(.windows)) }
                    .accessibilityLabel("Set up \(title)")
                    .pointerStyle(.link)
            }
        }
        .frame(minHeight: 22)
    }
}

/// Recorder for one zone's shortcut, shared by the popover and Settings.
struct ZoneShortcutRow: View {
    @Environment(WindowManagerService.self) private var service
    @Environment(ToastCenter.self) private var toasts
    let zone: WindowZone

    var body: some View {
        HStack {
            Text("Shortcut for \(zone.displayName)")
            Spacer()
            ShortcutRecorder(
                binding: service.shortcuts[zone.rawValue],
                actionName: zone.displayName,
                conflict: { service.conflictingZone(for: $0, excluding: zone)?.displayName },
                hasConflict: service.shortcuts[zone.rawValue].flatMap { service.conflictingZone(for: $0, excluding: zone) } != nil
            ) { binding in
                service.setShortcut(binding, for: zone)
                toasts.show(binding.map { "\(zone.displayName): \($0.displayString)" } ?? "\(zone.displayName) shortcut cleared")
            }
            .id(zone)  // a recording in progress belongs to the zone it started on
        }
        .font(.callout)
    }
}
