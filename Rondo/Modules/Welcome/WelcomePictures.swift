import AppKit
import RondoCore
import SwiftUI

/// Feature pictures for the wizard, drawn by the real views with sample data so they never go stale.
enum WelcomePicture {
    static let height: CGFloat = 126
}

struct StatsPicture: View {
    var body: some View {
        HStack(spacing: 4) {
            UsageRing(fraction: 0.38, label: "CPU", detail: "10 cores", size: 76) {}
            UsageRing(fraction: 0.68, label: "Memory", detail: "10.8 of 16 GB", size: 76) {}
            UsageRing(fraction: 0.52, label: "Disk", detail: "240 GB free", size: 76) {}
        }
        .padding(.horizontal, 12)
    }
}

struct RingPicture: View {
    private static let scale: CGFloat = 0.32

    @State private var ring: WindowRingService = {
        // its own service and settings, so the picture never touches the real ring
        let defaults = UserDefaults(suiteName: "rondo.screenshots")!
        let ring = WindowRingService(defaults: defaults, eventTap: nil, windowManager: WindowManagerService(defaults: defaults))
        ring.highlightForScreenshot(.leftHalf)
        return ring
    }()

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.25, green: 0.35, blue: 0.6), Color(red: 0.45, green: 0.3, blue: 0.55)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            RingView()
                .environment(ring)
                .scaleEffect(Self.scale)
                .frame(width: ring.panelSide * Self.scale, height: ring.panelSide * Self.scale)
        }
        .environment(\.colorScheme, .dark)
    }
}

struct WheelPicture: View {
    private static let width: CGFloat = 270

    private static let image: NSImage = {
        let wheel = WheelView(frame: NSRect(origin: .zero, size: WheelView.size))
        let file = URL(fileURLWithPath: "/Sunset.png")
        wheel.configure(kind: .convert, items: DragMonitor.items(for: .convert, urls: [file]), files: [file])
        wheel.highlighted = 1
        return NSImage(size: WheelView.size, flipped: false) { _ in
            wheel.draw(wheel.bounds)
            return true
        }
    }()

    var body: some View {
        Image(nsImage: Self.image)
            .resizable()
            .frame(width: Self.width, height: Self.width * WheelView.size.height / WheelView.size.width)
            .padding(.top, 4)
            .frame(height: WelcomePicture.height, alignment: .top)  // the upper half, large enough to read
    }
}

struct DiskPicture: View {
    private static let slices = SizeSlice.top(
        [("Library", 61), ("Movies", 38), ("Developer", 27), ("Pictures", 21), ("Music", 12)].map { ($0.0, $0.0, Int64($0.1) << 30) })

    var body: some View {
        SizeDonut(slices: Self.slices, diameter: 104, showsPercent: false).padding(.horizontal, 16)
    }
}
