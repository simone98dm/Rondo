import RondoCore
import SwiftUI

/// First-launch wizard: what Rondo is, what it does, the permissions it needs, and where to find it.
struct WelcomeView: View {
    static let size = CGSize(width: 720, height: 620)

    @Environment(WelcomeState.self) private var state
    let onFinish: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch state.step {
                case .welcome: WelcomeIntroStep()
                case .features: WelcomeFeaturesStep()
                case .permissions: WelcomePermissionsStep()
                case .finish: WelcomeFinishStep()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 32)
            .padding(.top, 36)
            Divider()
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private var footer: some View {
        ZStack {
            progress
            HStack {
                if state.step != .welcome {
                    Button("Back") { state.back() }
                        .keyboardShortcut("[", modifiers: .command)
                }
                Spacer()
                Button(state.step.forwardTitle) {
                    state.step == .finish ? onFinish() : state.next()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .pointerStyle(.link)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var progress: some View {
        HStack(spacing: 8) {
            ForEach(WelcomeState.Step.allCases, id: \.self) { step in
                Circle()
                    .fill(step == state.step ? Color.accentColor : Color.secondary.opacity(0.35))
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(state.step.rawValue + 1) of \(WelcomeState.Step.allCases.count)")
    }
}

private struct StepTitle: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
            Text(detail)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Steps

private struct WelcomeIntroStep: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: AppIcon.image)
                .resizable()
                .frame(width: 160, height: 160)
                .accessibilityHidden(true)
            Text("Welcome to Rondo").font(.system(size: 34, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text("Your Mac, at a glance and in order. System stats, window tiling and file conversion, one click away in the menu bar.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            Text("No account, no telemetry. Everything runs on your Mac.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

private struct WelcomePermissionsStep: View {
    @Environment(PermissionCenter.self) private var permissions

    var body: some View {
        VStack(spacing: 20) {
            StepTitle(
                title: "Choose what Rondo can do",
                detail: "Stats and the file wheels work right away. The features below need your permission.")
            VStack(spacing: 0) {
                PermissionStatusRow(
                    title: "Accessibility", detail: "Zones, Window Ring, window switcher and the keyboard lock",
                    isGranted: permissions.isAccessibilityGranted, pane: .accessibility
                )
                .padding(14)
                Divider()
                PermissionStatusRow(
                    title: "Screen Recording", detail: "Optional: live thumbnails in the window switcher. Without it you see app icons",
                    isGranted: permissions.isScreenRecordingGranted, pane: .screenRecording
                )
                .padding(14)
                Divider()
                PermissionStatusRow(
                    title: "Full Disk Access", detail: "Optional: lets Disk Clean read the Trash and other protected folders. Mole gets this access too",
                    isGranted: permissions.isFullDiskAccessGranted, pane: .fullDiskAccess
                )
                .padding(14)
            }
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
            Text(
                "Allow opens System Settings: turn on Rondo in the list, then come back here. If macOS asks to quit and reopen Rondo, setup continues from this step."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

private struct WelcomeFinishStep: View {
    @Environment(PermissionCenter.self) private var permissions
    @Environment(WindowRingService.self) private var ring
    @Environment(FileConverterController.self) private var converter

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)
                .accessibilityHidden(true)
            StepTitle(title: "You're all set", detail: "Three things to try first:")
            VStack(alignment: .leading, spacing: 16) {
                tip("Click the ring in the menu bar", "Stats, window zones and files are all there.") {
                    Image("MenuIcon").renderingMode(.template)
                }
                tip("Hold \(ring.triggerDisplay) and move the mouse", windowDetail) { Text(ring.triggerDisplay) }
                tip("Drag a file and tap \(convertKey)", "Drop it on a format to convert it.") { Text(convertKey) }
            }
            Text("Video, audio, WebP and Disk Clean use free helper apps: see Settings → Setup.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var convertKey: String { converter.settings.binding.keySymbols(for: .convert) }

    private var windowDetail: String {
        permissions.isAccessibilityGranted
            ? "The front window snaps to the zone you pick." : "Off until you allow Accessibility in Settings → Setup."
    }

    private func tip(_ title: String, _ detail: String, @ViewBuilder key: () -> some View) -> some View {
        HStack(spacing: 14) {
            key()
                .font(.title3.weight(.semibold))
                .frame(width: 52, height: 40)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct WelcomeFeaturesStep: View {
    private static let columns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]

    var body: some View {
        VStack(spacing: 18) {
            StepTitle(title: "What Rondo does", detail: "Four tools, one icon in the menu bar.")
            LazyVGrid(columns: Self.columns, spacing: 14) {
                card("See how your Mac is doing", "CPU, memory, disk, network and the heaviest apps.") { StatsPicture() }
                card("Arrange windows", "Hold two keys and move toward a zone, or click one in the menu.") { RingPicture() }
                card("Convert files while you drag", "Tap a key mid-drag and drop on a format, tool or action.") { WheelPicture() }
                card("Free up disk space", "See what takes room and clean it, always with a preview first.") { DiskPicture() }
            }
            Spacer(minLength: 0)
        }
    }

    private func card(_ title: String, _ detail: String, @ViewBuilder picture: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            picture()
                .frame(maxWidth: .infinity)
                .frame(height: WelcomePicture.height)
                .background(Color.accentColor.opacity(0.1))
                .clipped()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
            }
            .padding(10)
        }
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}
