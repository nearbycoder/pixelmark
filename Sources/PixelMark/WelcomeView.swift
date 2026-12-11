import AppKit
import SwiftUI

@MainActor
final class WelcomeWindowController {
    private var window: NSWindow?
    private var timer: Timer?

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: WelcomeView(onFinish: { [weak self] in self?.finish() }))
            hosting.sizingOptions = [.preferredContentSize]
            // With .fullSizeContentView, tracking the titlebar safe area loops resizing
            // (frame change -> safe area change -> new constraints) and AppKit aborts.
            hosting.safeAreaRegions = []
            let window = NSWindow(contentViewController: hosting)
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.title = "Welcome to PixelMark"
            self.window = window
        }
        AppState.shared.refreshPermission()
        window?.center()
        if AppCoordinator.isHarness {
            window?.orderBack(nil) // screenshots without stealing focus
        } else {
            NSApp.activate()
            window?.makeKeyAndOrderFront(nil)
        }

        // Pick up the permission as soon as it's granted in System Settings.
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                AppState.shared.refreshPermission()
                if self?.window?.isVisible != true { self?.timer?.invalidate() }
            }
        }
    }

    private func finish() {
        AppSettings.shared.hasOnboarded = true
        window?.close()
        timer?.invalidate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            AppCoordinator.shared?.startMeasuring()
        }
    }
}

struct WelcomeView: View {
    let onFinish: () -> Void

    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var state = AppState.shared
    @State private var askedForPermission = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                    .padding(.bottom, 6)
                Text("Welcome to PixelMark")
                    .font(.title2.weight(.semibold))
                Text("Press a shortcut from any app, then hover or drag to measure.")
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 36)
            .padding(.horizontal, 24)

            Form {
                Section {
                    LabeledContent {
                        permissionControl
                    } label: {
                        Text("Screen Recording")
                        Text("Used to read pixels and find edges. Nothing leaves your Mac.")
                    }
                    LabeledContent {
                        ShortcutRecorder(shortcut: $settings.measureShortcut, isUnavailable: state.shortcutUnavailable)
                    } label: {
                        Text("Shortcut")
                        Text("Press it again, or Esc, to finish.")
                    }
                    Toggle(isOn: Binding(get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 })) {
                        Text("Launch at login")
                        Text("PixelMark lives in the menu bar.")
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)

            Button(action: onFinish) {
                Text(state.hasScreenPermission ? "Start Measuring" : "Allow Screen Recording to Start")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(!state.hasScreenPermission && !DemoSnapshot.isEnabled)
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var permissionControl: some View {
        if state.hasScreenPermission {
            Label("Allowed", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else if askedForPermission {
            HStack {
                Button("Open Settings") { ScreenPermission.openSystemSettings() }
                Button("Relaunch") { ScreenPermission.relaunch() }
                    .help("macOS applies the permission after PixelMark restarts")
            }
        } else {
            Button("Allow…") {
                askedForPermission = true
                ScreenPermission.request()
            }
        }
    }
}
