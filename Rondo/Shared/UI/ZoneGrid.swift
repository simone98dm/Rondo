import SwiftUI

/// A small screen with the zone filled in, drawn from the zone's real geometry so ⅓ and ⅔ look different.
struct ZoneGlyph: View {
    let zone: WindowZone
    var size = CGSize(width: 26, height: 18)

    var body: some View {
        let filled = zone.frame(in: CGRect(origin: .zero, size: size))
        let outline = RoundedRectangle(cornerRadius: 4)
        ZStack(alignment: .topLeading) {
            Rectangle()
                .frame(width: filled.width, height: filled.height)
                .offset(x: filled.minX, y: size.height - filled.maxY)  // AppKit's y grows upward
            outline.strokeBorder(lineWidth: 1.5)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipShape(outline)
        .accessibilityHidden(true)
    }
}

/// Every window zone as a button. The popover snaps with it; Settings picks the zone to give a shortcut.
struct ZoneGrid: View {
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    let selection: WindowZone
    /// Shortcut shown under each zone; nil hides the line.
    var caption: ((WindowZone) -> String)?
    let onSelect: (WindowZone) -> Void

    var body: some View {
        LazyVGrid(columns: Self.columns, spacing: 6) {
            ForEach(WindowZone.allCases, id: \.rawValue) { zone in
                let isSelected = zone == selection
                Button {
                    onSelect(zone)
                } label: {
                    VStack(spacing: 5) {
                        ZoneGlyph(zone: zone)
                        if let caption {
                            Text(caption(zone)).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: caption == nil ? 36 : 52)
                    .foregroundStyle(isSelected ? Color.white : .primary)
                    .background(isSelected ? Color.accentColor : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
                }
                .buttonStyle(.rondoTile)
                .accessibilityLabel(zone.displayName)
                .accessibilityValue(caption?(zone) ?? "")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .help(zone.displayName)
            }
        }
    }
}
