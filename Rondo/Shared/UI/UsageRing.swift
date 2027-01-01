import SwiftUI

/// Usage gauge shaped like Rondo's icon: an arc open at the bottom. One VoiceOver element with a value;
/// the level shows as colour plus text, never colour alone.
struct UsageRing: View {
    private static let lineWidth: CGFloat = 9
    /// Share of the circle the arc covers, and the angle where it starts (centers the gap at the bottom).
    private static let sweep = 0.78
    private static let startAngle = Angle.degrees(90 + 360 * (1 - sweep) / 2)

    let fraction: Double  // 0–1
    let label: String
    let detail: String
    var size: CGFloat = 92
    let action: () -> Void

    private var clamped: Double { min(1, max(0, fraction)) }
    private var level: UsageLevel { UsageLevel(fraction: clamped) }
    private var percent: Int { Int((clamped * 100).rounded()) }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                gauge
                HStack(spacing: 4) {
                    Text(label).font(.callout.weight(.semibold))
                    if let name = level.label {
                        Text(name).font(.callout.weight(.semibold)).foregroundStyle(Theme.color(for: level))
                    }
                }
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.rondoTile)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(label)
        .accessibilityValue("\(percent) percent\(level.label.map { ", \($0)" } ?? ""). \(detail)")
        .accessibilityHint("Shows details")
        .accessibilityAction(.default, action)
    }

    private var gauge: some View {
        // no easing on live updates: animating every sample doubled the popover's CPU
        ZStack {
            arc(1).stroke(Color.secondary.opacity(0.2), style: Self.stroke)
            arc(clamped).stroke(Theme.color(for: level), style: Self.stroke)
            Text("\(percent)%").font(.system(size: size * 0.23, weight: .bold).monospacedDigit())
        }
        .padding(Self.lineWidth / 2)
        .frame(width: size, height: size)
        .padding(.bottom, -size * 0.08)  // the open bottom leaves room for the label
    }

    private static let stroke = StrokeStyle(lineWidth: lineWidth, lineCap: .round)

    private func arc(_ value: Double) -> some Shape {
        Circle().trim(from: 0, to: Self.sweep * value).rotation(Self.startAngle)
    }
}
