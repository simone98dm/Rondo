import Foundation

nonisolated enum StatusMetric: String, CaseIterable, Codable, Sendable, Identifiable {
    case cpu, ram, disk, net, temp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cpu: "CPU usage"
        case .ram: "Memory used"
        case .disk: "Disk used"
        case .net: "Network download"
        case .temp: "CPU temperature"
        }
    }

    var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .ram: "memorychip"
        case .disk: "internaldrive"
        case .net: "arrow.down"
        case .temp: "thermometer.variable"
        }
    }

    var shortLabel: String {
        switch self {
        case .cpu: "CPU"
        case .ram: "MEM"
        case .disk: "SSD"
        case .net: "NET"
        case .temp: "TMP"
        }
    }

    /// Widest value the metric shows; its slot is sized to this so the menu bar item never jitters.
    var widthTemplate: String {
        switch self {
        case .cpu, .disk: "100%"
        case .ram: "88.8GB"
        case .net: "888KB/s"
        case .temp: "188°C"
        }
    }
}

nonisolated enum StatusStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case iconValue, labelValue, compact, stacked

    var id: String { rawValue }

    var title: String {
        switch self {
        case .iconValue: "Icon and value"
        case .labelValue: "Label and value"
        case .compact: "Value only"
        case .stacked: "Stacked (two lines)"
        }
    }
}

nonisolated struct StatusSegment: Equatable, Sendable {
    let metric: StatusMetric
    let value: String
    let level: UsageLevel
    let spokenValue: String
}

/// Turns a snapshot into menu bar segments. Pure, so every combination is unit-tested.
nonisolated enum StatusBarFormatter {
    static let gigabyte = 1_073_741_824.0
    /// Temperature mapped to the usage thresholds: elevated ≥ 72 °C, critical ≥ 94 °C (65 % / 85 %).
    static let maxTemperature = 110.0

    static func segments(for snapshot: SystemSnapshot, metrics: [StatusMetric]) -> [StatusSegment] {
        metrics.map { segment(for: $0, snapshot: snapshot) }
    }

    static func segment(for metric: StatusMetric, snapshot: SystemSnapshot) -> StatusSegment {
        switch metric {
        case .cpu:
            let value = min(100, max(0, snapshot.cpuPercent))
            return StatusSegment(metric: .cpu, value: String(format: "%.0f%%", value),
                                 level: UsageLevel(fraction: value / 100),
                                 spokenValue: String(format: "CPU %.0f percent", value))
        case .ram:
            let used = Double(snapshot.ramUsed) / gigabyte
            let fraction = snapshot.ramTotal > 0 ? Double(snapshot.ramUsed) / Double(snapshot.ramTotal) : 0
            return StatusSegment(metric: .ram, value: String(format: "%.1fGB", used),
                                 level: UsageLevel(fraction: fraction),
                                 spokenValue: String(format: "memory %.1f gigabytes", used))
        case .disk:
            let fraction = snapshot.diskTotal > 0 ? Double(snapshot.diskUsed) / Double(snapshot.diskTotal) : 0
            return StatusSegment(metric: .disk, value: String(format: "%.0f%%", fraction * 100),
                                 level: UsageLevel(fraction: fraction),
                                 spokenValue: String(format: "disk %.0f percent used", fraction * 100))
        case .net:
            let rate = formatRate(snapshot.netIn)
            return StatusSegment(metric: .net, value: rate, level: .normal, spokenValue: "download \(rate)")
        case .temp:
            guard let celsius = snapshot.sensors.cpuTemperature else {
                return StatusSegment(metric: .temp, value: "–", level: .normal, spokenValue: "CPU temperature unavailable")
            }
            return StatusSegment(metric: .temp, value: formatTemperature(celsius),
                                 level: UsageLevel(fraction: celsius / maxTemperature),
                                 spokenValue: String(format: "CPU temperature %.0f degrees", celsius))
        }
    }

    static func accessibilityLabel(for segments: [StatusSegment]) -> String {
        guard !segments.isEmpty else { return "Rondo" }
        return "Rondo: " + segments.map(\.spokenValue).joined(separator: ", ")
    }
}
