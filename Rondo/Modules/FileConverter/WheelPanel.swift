import AppKit
import RondoCore

struct WheelItem {
    let id: String
    let label: String
    let symbol: String
}

/// Transparent, non-activating panel that hosts the radial wheel at the cursor and receives the drop.
final class WheelPanel: NSPanel {
    let wheelView = WheelView(frame: NSRect(origin: .zero, size: WheelView.size))

    /// Middle of the wheel on screen (the legend sits below it, so it isn't the panel's middle).
    var wheelCenter: NSPoint { NSPoint(x: frame.minX + wheelView.center.x, y: frame.minY + wheelView.center.y) }

    init() {
        super.init(
            contentRect: NSRect(origin: .zero, size: WheelView.size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isReleasedWhenClosed = false
        contentView = wheelView
    }

    func show(kind: WheelKind, items: [WheelItem], files: [URL], at point: NSPoint) {
        wheelView.configure(kind: kind, items: items, files: files)
        let centered = NSRect(origin: NSPoint(x: point.x - wheelView.center.x, y: point.y - wheelView.center.y), size: WheelView.size)
        let screens = NSScreen.screens
        let screen = ScreenGeometry.screenIndex(containing: point, screens: screens.map(\.frame)).map { screens[$0].visibleFrame }
        // near an edge the wheel moves inward so every segment can be reached
        setFrameOrigin(ScreenGeometry.clamped(centered, to: screen ?? centered).origin)
        alphaValue = 1
        orderFrontRegardless()
    }

    func hide() {
        wheelView.highlighted = nil
        orderOut(nil)
    }
}

/// Draws the wheel and the key legend, and acts as the drag destination. Segment 0 at 12 o'clock, clockwise.
final class WheelView: NSView {
    static let maxSegments = 10
    static let diameter: CGFloat = 400
    static let legendHeight: CGFloat = 52
    static let size = NSSize(width: diameter, height: diameter + legendHeight)
    private static let backgroundOpacity: CGFloat = 0.94
    private(set) var items: [WheelItem] = []
    private(set) var kind: WheelKind = .convert
    private var fileName = ""
    var highlighted: Int? { didSet { if highlighted != oldValue { needsDisplay = true } } }
    /// Called with the chosen item (nil = hub/cancel) and the dropped files.
    var onDrop: ((WheelItem?, [URL], NSPoint) -> Void)?

    var geometry: WheelGeometry {
        WheelGeometry(count: items.count, innerRadius: 72, outerRadius: Self.diameter / 2 - 14)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(kind: WheelKind, items all: [WheelItem], files: [URL]) {
        self.kind = kind
        fileName = files.count == 1 ? files[0].lastPathComponent : "\(files.count) files"
        // Overflow goes behind a "More…" segment that opens the full list.
        items =
            all.count > Self.maxSegments
            ? Array(all.prefix(Self.maxSegments - 1)) + [WheelItem(id: "__more", label: "More…", symbol: "ellipsis.circle")]
            : all
        highlighted = nil
        needsDisplay = true
    }

    var center: NSPoint { NSPoint(x: Self.diameter / 2, y: Self.legendHeight + Self.diameter / 2) }

    func segment(at point: NSPoint) -> Int? {
        geometry.segment(at: CGPoint(x: point.x - center.x, y: point.y - center.y))
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let g = geometry
        let outer = g.outerRadius, inner = g.innerRadius
        let accent = NSColor.controlAccentColor
        let base = NSColor.windowBackgroundColor.withAlphaComponent(Self.backgroundOpacity)

        let shadow = NSShadow()
        shadow.shadowBlurRadius = 14
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        base.setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - outer, y: center.y - outer, width: outer * 2, height: outer * 2)).fill()
        NSGraphicsContext.restoreGraphicsState()

        for (i, item) in items.enumerated() {
            let mid = g.centerAngle(of: i)
            let startDeg = (mid + g.sweep / 2) * 180 / .pi, endDeg = (mid - g.sweep / 2) * 180 / .pi
            let wedge = NSBezierPath()
            wedge.appendArc(withCenter: center, radius: outer - 4, startAngle: startDeg, endAngle: endDeg, clockwise: true)
            wedge.appendArc(withCenter: center, radius: inner + 4, startAngle: endDeg, endAngle: startDeg, clockwise: false)
            wedge.close()
            if i == highlighted {
                accent.setFill()
                wedge.fill()
            }
            if items.count > 1 {
                NSColor.separatorColor.setStroke()
                let line = NSBezierPath()
                let a = mid + g.sweep / 2
                line.move(to: NSPoint(x: center.x + cos(a) * (inner + 4), y: center.y + sin(a) * (inner + 4)))
                line.line(to: NSPoint(x: center.x + cos(a) * (outer - 4), y: center.y + sin(a) * (outer - 4)))
                line.lineWidth = 0.5
                line.stroke()
            }
            drawLabel(
                item, at: NSPoint(x: center.x + cos(mid) * (inner + outer) / 2, y: center.y + sin(mid) * (inner + outer) / 2),
                selected: i == highlighted)
        }

        drawHub(radius: inner - 6)
        drawLegend()
    }

    /// Cancel target, with the file and the choice so far.
    private func drawHub(radius: CGFloat) {
        NSColor.controlBackgroundColor.setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)).fill()
        let choice = items.isEmpty ? "Nothing available" : highlighted.map { items[$0].label } ?? kind.title
        drawCentered(
            fileName, at: NSPoint(x: center.x, y: center.y + 27), font: .systemFont(ofSize: 11), color: .secondaryLabelColor,
            width: 96, lineBreak: .byTruncatingMiddle)
        drawCentered(choice, at: center, font: .systemFont(ofSize: 14, weight: .bold), color: .labelColor, width: 112)
        drawCentered("Center cancels", at: NSPoint(x: center.x, y: center.y - 28), font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
    }

    /// The three wheels and their keys, so the other two can be found from any of them.
    private func drawLegend() {
        let bar = NSRect(x: center.x - 165, y: 6, width: 330, height: 36)
        NSColor.windowBackgroundColor.withAlphaComponent(Self.backgroundOpacity).setFill()
        NSBezierPath(roundedRect: bar, xRadius: 12, yRadius: 12).fill()
        let width = bar.width / CGFloat(WheelKind.allCases.count)
        for (index, other) in WheelKind.allCases.enumerated() {
            let cell = NSRect(x: bar.minX + CGFloat(index) * width, y: bar.minY, width: width, height: bar.height).insetBy(dx: 4, dy: 4)
            if other == kind {
                NSColor.labelColor.setFill()
                NSBezierPath(roundedRect: cell, xRadius: 9, yRadius: 9).fill()
            }
            drawCentered(
                "\(ConverterSettings.shared.binding.keySymbols(for: other)) \(other.title)", at: NSPoint(x: cell.midX, y: cell.midY),
                font: .systemFont(ofSize: 13, weight: .semibold), color: other == kind ? .windowBackgroundColor : .labelColor, width: cell.width)
        }
    }

    private func drawLabel(_ item: WheelItem, at point: NSPoint, selected: Bool) {
        let color: NSColor = selected ? .white : .labelColor
        if let symbol = NSImage(systemSymbolName: item.symbol, accessibilityDescription: item.label)?
            .withSymbolConfiguration(.init(pointSize: 19, weight: .medium))
        {
            let tinted = symbol.tinted(color)
            tinted.draw(in: NSRect(x: point.x - tinted.size.width / 2, y: point.y + 4, width: tinted.size.width, height: tinted.size.height))
        }
        drawCentered(item.label, at: NSPoint(x: point.x, y: point.y - 14), font: .systemFont(ofSize: 12, weight: .semibold), color: color, width: 80)
    }

    /// Up to two lines within `width`, centered on `point`.
    private func drawCentered(
        _ text: String, at point: NSPoint, font: NSFont, color: NSColor, width: CGFloat = 90,
        lineBreak: NSLineBreakMode = .byWordWrapping
    ) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = lineBreak
        let attributed = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
        let height = min(attributed.boundingRect(with: NSSize(width: width, height: 60), options: [.usesLineFragmentOrigin]).height, font.pointSize * 2.6)
        attributed.draw(
            with: NSRect(x: point.x - width / 2, y: point.y - height / 2, width: width, height: height),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    // MARK: Drag destination

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        // The wheel opens under a still cursor and AppKit reports the entry late: keep any keyboard highlight.
        lastDragLocation = sender.draggingLocation
        if highlighted == nil { highlighted = segment(at: convert(sender.draggingLocation, from: nil)) }
        return .copy
    }

    private var lastDragLocation: NSPoint?

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        // Periodic updates repeat the same point; only real movement overrides a keyboard highlight.
        if sender.draggingLocation != lastDragLocation {
            lastDragLocation = sender.draggingLocation
            highlighted = segment(at: convert(sender.draggingLocation, from: nil))
        }
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { highlighted = nil; lastDragLocation = nil }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        let choice = segment(at: convert(sender.draggingLocation, from: nil)).map { items[$0] }
        let screenPoint = window?.convertPoint(toScreen: sender.draggingLocation) ?? NSEvent.mouseLocation
        highlighted = nil
        lastDragLocation = nil
        onDrop?(choice, urls, screenPoint)
        return choice != nil
    }
}

extension NSImage {
    func tinted(_ color: NSColor) -> NSImage {
        let image = copy() as! NSImage
        image.lockFocus()
        color.set()
        NSRect(origin: .zero, size: image.size).fill(using: .sourceAtop)
        image.unlockFocus()
        image.isTemplate = false
        return image
    }
}
