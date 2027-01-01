import SwiftUI

/// What the menu bar shows, plus the options behind the Now tab's power controls.
struct NowPane: View {
    @Environment(AppSettings.self) private var settings
    @Environment(SystemMonitorService.self) private var monitor
    @Environment(PreventSleepService.self) private var preventSleep
    @Environment(KeyboardCleaningService.self) private var keyboardCleaning

    var body: some View {
        @Bindable var settings = settings
        @Bindable var monitor = monitor
        @Bindable var preventSleep = preventSleep
        @Bindable var keyboardCleaning = keyboardCleaning
        Form {
            Section("Menu bar") {
                StatusPreview(settings: settings, snapshot: monitor.snapshot)
            }

            Section {
                List {
                    ForEach(settings.statusOrder) { metric in
                        Toggle(isOn: Binding(get: { settings.isShown(metric) }, set: { settings.setShown(metric, $0) })) {
                            Label(metric.title, systemImage: metric.symbol)
                        }
                    }
                    .onMove(perform: settings.moveMetric)
                }
            } header: {
                Text("Stats")
            } footer: {
                Text("Drag to change the order.")
            }

            Section {
                Picker("Style", selection: $settings.statusStyle) {
                    ForEach(StatusStyle.allCases) { Text($0.title).tag($0) }
                }
                .accessibilityLabel("Style")
                Toggle(isOn: $settings.tintsHighUsage) {
                    Text("Highlight high usage")
                    Text("Shows a stat in orange above 65 % and red above 85 %.")
                }
                .accessibilityLabel("Highlight high usage")
                Picker("Update stats every", selection: $monitor.interval) {
                    ForEach(SystemMonitorService.intervals, id: \.self) { Text("\(Int($0)) s").tag($0) }
                }
                .accessibilityLabel("Update stats every")
            } footer: {
                Text("Process lists and sensors are only read while the popover or System Monitor window is open.")
            }

            Section {
                Picker("Keep awake", selection: $preventSleep.keepsDisplayAwake) {
                    Text("Mac and display").tag(true)
                    Text("Mac only (display may sleep)").tag(false)
                }
                .accessibilityLabel("Keep awake")
            } header: {
                Text("Stay awake")
            } footer: {
                Text("Choose how long in the popover. It always turns off when Rondo quits.")
            }

            Section {
                Picker("Turn the keyboard back on after", selection: $keyboardCleaning.autoExitSeconds) {
                    ForEach(KeyboardCleaningService.autoExitChoices, id: \.self) { seconds in
                        Text(seconds < 60 ? "\(seconds) seconds" : "\(seconds / 60) minute\(seconds == 60 ? "" : "s")").tag(seconds)
                    }
                }
                .accessibilityLabel("Turn the keyboard back on after")
            } header: {
                Text("Keyboard cleaning")
            } footer: {
                Text("While it's locked, every key is ignored until you click Done.")
            }
        }
        .formStyle(.grouped)
    }
}

/// Live rendering of the menu bar item with the current options, on both menu bar appearances.
private struct StatusPreview: View {
    let settings: AppSettings
    let snapshot: SystemSnapshot

    var body: some View {
        HStack(spacing: 12) {
            preview(.aqua, background: Color(white: 0.93))
            preview(.darkAqua, background: Color(white: 0.16))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            StatusBarFormatter.accessibilityLabel(
                for: StatusBarFormatter.segments(for: snapshot, metrics: settings.visibleMetrics)))
    }

    private func preview(_ name: NSAppearance.Name, background: Color) -> some View {
        let appearance = NSAppearance(named: name)!
        let image = StatusBarRenderer.image(
            segments: StatusBarFormatter.segments(for: snapshot, metrics: settings.visibleMetrics),
            style: settings.statusStyle, icon: NSImage(named: "MenuIcon"),
            tinted: settings.tintsHighUsage, appearance: appearance
        )
        return Image(nsImage: image)
            .renderingMode(image.isTemplate ? .template : .original)
            .foregroundStyle(name == .darkAqua ? Color.white : Color.black)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(background, in: RoundedRectangle(cornerRadius: 6))
    }
}
