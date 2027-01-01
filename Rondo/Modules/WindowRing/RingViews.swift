import SwiftUI

/// The radial menu: 8 wedges (halves and quarters) around a cancel hub, and an outer band with the
/// zones reached by pushing further.
struct RingView: View {
    private static let gap: CGFloat = 3

    @Environment(WindowRingService.self) private var ring

    var body: some View {
        let hub = ring.hubRadius, edge = ring.outerRadius
        ZStack {
            ForEach(RingLogic.Direction.allCases, id: \.rawValue) { direction in
                wedge(direction.zone, at: direction.angle, from: hub + Self.gap, to: edge - Self.gap / 2)
                if direction.hasOuterZone {
                    wedge(direction.outerZone, at: direction.angle, from: edge + Self.gap / 2, to: edge + WindowRingService.bandWidth)
                }
            }
            hubLabel
        }
        .frame(width: ring.panelSide, height: ring.panelSide)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Window ring")
        .accessibilityValue(ring.highlightedZone?.displayName ?? "Cancel")
    }

    private var hubLabel: some View {
        VStack(spacing: 2) {
            if let zone = ring.highlightedZone {
                Text(zone.displayName).font(.system(size: 13, weight: .bold))
                Text("Center cancels").font(.system(size: 10)).foregroundStyle(.secondary)
            } else {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold))
                Text("Cancel").font(.system(size: 12, weight: .semibold))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(width: ring.hubRadius * 2 - 10)
        .frame(width: ring.hubRadius * 2, height: ring.hubRadius * 2)
        .background(.regularMaterial, in: Circle())
    }

    private func wedge(_ zone: WindowZone, at angle: CGFloat, from inner: CGFloat, to outer: CGFloat) -> some View {
        let isOn = ring.highlightedZone == zone
        let radius = (inner + outer) / 2
        let shape = WedgeShape(angle: angle, sweep: .pi / 4, inner: inner, outer: outer)
        return ZStack {
            shape.fill(.regularMaterial)
            shape.fill(isOn ? Color.accentColor : Color.primary.opacity(0.1))
            shape.stroke(Color.primary.opacity(0.2), lineWidth: 1)
            ZoneGlyph(zone: zone)
                .foregroundStyle(isOn ? Color.white : .primary)
                .offset(x: cos(angle) * radius, y: -sin(angle) * radius)
        }
    }
}

/// Annular sector centered on `angle` (radians, counter-clockwise, y up).
private struct WedgeShape: Shape {
    let angle: CGFloat
    let sweep: CGFloat
    let inner: CGFloat
    let outer: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        // SwiftUI's y grows downward, so negate angles
        let start = Angle(radians: -(angle + sweep / 2) + 0.02)
        let end = Angle(radians: -(angle - sweep / 2) - 0.02)
        var path = Path()
        path.addArc(center: center, radius: outer, startAngle: start, endAngle: end, clockwise: false)
        path.addArc(center: center, radius: inner, startAngle: end, endAngle: start, clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// Translucent outline of where the window will land.
struct RingPreviewView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(Color.accentColor.opacity(0.18))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accentColor, lineWidth: 3))
            .padding(6)
            .accessibilityHidden(true)
    }
}
