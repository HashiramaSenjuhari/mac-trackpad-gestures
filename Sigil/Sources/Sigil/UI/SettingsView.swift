import SwiftUI
import AppKit
import ServiceManagement
import SigilCore

struct SettingsView: View {
    @EnvironmentObject var store: GestureStore
    @EnvironmentObject var engine: DrawingEngine

    @AppStorage("appearance") private var appearanceRaw: String = AppAppearance.dark.rawValue
    @AppStorage("trigger") private var triggerRaw: String = TriggerKey.option.rawValue
    @AppStorage("showOverlay") private var showOverlay: Bool = true
    @AppStorage("freezePointer") private var freezePointer: Bool = true
    @AppStorage("sensitivity") private var sensitivity: Double = 0.5
    @AppStorage("practice") private var practice: Bool = false
    @AppStorage("showInDock") private var showInDock: Bool = true

    @State private var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    @State private var loginError: String? = nil
    @State private var accessibility: Bool = Permissions.accessibility
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    private var triggerKey: TriggerKey { Theme.trigger(triggerRaw) }

    private var loginBinding: Binding<Bool> {
        Binding<Bool>(
            get: { launchAtLogin },
            set: { newValue in
                do {
                    if newValue {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                    launchAtLogin = newValue
                    loginError = nil
                } catch {
                    launchAtLogin = (SMAppService.mainApp.status == .enabled)
                    loginError = error.localizedDescription
                }
            }
        )
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let b = info?["CFBundleVersion"] as? String ?? "0"
        return "\(v) (\(b))"
    }

    var body: some View {
        Form {
            drawingSection
            behaviourSection
            permissionsSection
            privacySection
            aboutSection
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 680)
        .onReceive(timer) { _ in
            accessibility = Permissions.accessibility
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    // MARK: Sections

    private var drawingSection: some View {
        Section {
            Picker(selection: $triggerRaw) {
                ForEach(TriggerKey.allCases) { k in
                    Text(k.label).tag(k.rawValue)
                }
            } label: {
                tileLabel("Trigger key", "keyboard", .systemGray)
            }
            .help("Hold this key while drawing on the trackpad")
            if triggerKey == .fn {
                Text("Set System Settings ▸ Keyboard ▸ “Press 🌐 key to” ▸ Do Nothing, or macOS will react to the Fn key.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Toggle(isOn: $showOverlay) { tileLabel("Show ink overlay", "scribble", .systemBlue) }
            Toggle(isOn: $freezePointer) { tileLabel("Keep pointer still while drawing", "cursorarrow", .systemIndigo) }
            VStack(alignment: .leading, spacing: 4) {
                Slider(value: $sensitivity, in: 0...1) {
                    tileLabel("Matching", "slider.horizontal.3", .systemOrange)
                } minimumValueLabel: {
                    Text("Strict").font(.caption)
                } maximumValueLabel: {
                    Text("Relaxed").font(.caption)
                }
                Text("Strict needs a very close match. Relaxed accepts rougher drawings but may confuse similar shapes.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Toggle(isOn: $practice) { tileLabel("Practice mode", "graduationcap", .systemGreen) }
            Text("Practice mode recognises gestures and shows the result, but doesn’t run their actions.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } header: {
            Text("Drawing")
        }
    }

    private var behaviourSection: some View {
        Section {
            Toggle(isOn: loginBinding) { tileLabel("Open at login", "power", .systemGray) }
            if let e = loginError {
                Text(e).font(.footnote).foregroundStyle(.red)
            }
            Picker(selection: $appearanceRaw) {
                ForEach(AppAppearance.allCases) { a in
                    Text(a.title).tag(a.rawValue)
                }
            } label: {
                tileLabel("Appearance", "circle.lefthalf.filled", .systemGray)
            }
            .onChange(of: appearanceRaw) { _, newValue in
                AppAppearance.apply(AppAppearance(rawValue: newValue) ?? .dark)
            }
            Toggle(isOn: $showInDock) { tileLabel("Show in Dock", "dock.rectangle", .systemBlue) }
                .onChange(of: showInDock) { _, newValue in
                    NSApp.setActivationPolicy(newValue ? .regular : .accessory)
                    NSApp.activate(ignoringOtherApps: true)
                }
        } header: {
            Text("General")
        }
    }

    private var permissionsSection: some View {
        Section {
            HStack {
                tileLabel("Trackpad", "rectangle.and.hand.point.up.left", .systemTeal)
                Spacer()
                StatusPill(ok: engine.trackpadAvailable,
                           okText: "Available",
                           badText: "Not found")
            }
            HStack {
                tileLabel("Accessibility", "accessibility", .systemBlue)
                Spacer()
                if accessibility {
                    StatusPill(ok: true, okText: "Granted", badText: "")
                } else {
                    StatusPill(ok: false, okText: "", badText: "Not granted")
                    AccessibilityActions()
                }
            }
            Text("Accessibility is only needed for actions that press keyboard shortcuts. If it shows as on in System Settings but says Not granted here, use “Already on? Fix it”.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } header: {
            Text("Permissions")
        }
    }

    private var privacySection: some View {
        Section {
            Text("Everything stays on this Mac. Sigil makes no network connections, never runs shell commands, and records the trackpad only while you hold the trigger key.")
                .font(.callout)
            VStack(alignment: .leading, spacing: 4) {
                Text("Gesture data")
                Text(store.file.path)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
            Button("Show in Finder") { showDataInFinder() }
        } header: {
            Text("Privacy & Security")
        }
    }

    private var aboutSection: some View {
        Section {
            HStack {
                Text("Version")
                Spacer()
                Text(version).foregroundStyle(.secondary)
            }
        } header: {
            Text("About")
        }
    }

    private func tileLabel(_ title: String, _ symbol: String, _ color: NSColor) -> some View {
        Label {
            Text(title)
        } icon: {
            IconTile(symbol: symbol, color: Color(nsColor: color), size: 20)
        }
    }

    private func showDataInFinder() {
        if FileManager.default.fileExists(atPath: store.file.path) {
            NSWorkspace.shared.activateFileViewerSelecting([store.file])
        } else {
            NSWorkspace.shared.open(store.folder)
        }
    }
}

struct StatusPill: View {
    let ok: Bool
    let okText: String
    let badText: String

    var body: some View {
        let color: Color = ok ? Color.green : Color.red
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(ok ? okText : badText)
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
        }
    }
}
