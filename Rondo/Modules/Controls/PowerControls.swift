import SwiftUI

/// Stay Awake (with its duration) and Keyboard Cleaning, at the bottom of the Now tab.
struct PowerControls: View {
    @Environment(PreventSleepService.self) private var preventSleep
    @Environment(KeyboardCleaningService.self) private var keyboardCleaning
    @Environment(ToastCenter.self) private var toasts

    private static let durations: [PreventSleepService.Duration] = [.fifteenMinutes, .oneHour, .twoHours, .untilTurnedOff]

    private var selection: Binding<PreventSleepService.Duration?> {
        Binding(get: { preventSleep.isEnabled ? preventSleep.duration : nil }, set: { preventSleep.stayAwake(for: $0) })
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                title(
                    "Stay awake", symbol: "cup.and.saucer",
                    detail: preventSleep.endsAt.map { "Until \($0.formatted(date: .omitted, time: .shortened))" })
                Spacer()
                Picker("Stay awake", selection: selection) {
                    Text("Off").tag(PreventSleepService.Duration?.none)
                    ForEach(Self.durations) { duration in
                        Text(duration.shortTitle)
                            .accessibilityLabel(duration.title)
                            .tag(PreventSleepService.Duration?.some(duration))
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .labelsHidden()
                .fixedSize()
            }
            HStack(spacing: 10) {
                title("Lock keyboard to clean it", symbol: "keyboard", detail: nil)
                Spacer()
                Button("Lock") {
                    if !keyboardCleaning.setEnabled(true) {
                        toasts.show("Keyboard Cleaning needs Accessibility access", style: .error)
                    }
                }
                .accessibilityLabel("Lock keyboard to clean it")
                .pointerStyle(.link)
            }
        }
    }

    private func title(_ text: String, symbol: String, detail: String?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(text).font(.callout.weight(.semibold)).fixedSize()
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}
