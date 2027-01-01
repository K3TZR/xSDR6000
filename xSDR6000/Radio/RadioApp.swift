// Defines application windows and commands and connects session events to window behavior.

import SwiftUI
import xLib6000

@main
struct RadioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window(AppDelegate.kAppName, id: "MainWindow") {
            RadioView(model: delegate.radio)
        }
        .defaultSize(width: 945, height: 300)
        .commands {
            RadioCommands(model: delegate.radio)
            ToolbarCommands()
        }

        Window("Profiles", id: "ProfilesWindow") {
            ProfilesView()
        }
        .commandsRemoved()
        .defaultSize(width: 480, height: 320)
        .windowResizability(.contentMinSize)
        .windowLevel(.floating)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window("xSDR6000 Help", id: "xSDR6000HelpWindow") {
            HelpView()
        }
        .commandsRemoved()
        .defaultSize(width: 720, height: 700)
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window("Log Viewer", id: "LogViewerWindow") {
            LogViewerWindow()
        }
        .defaultSize(width: 850, height: 300)
        .defaultLaunchBehavior(.suppressed)

        WindowGroup("xMini", id: "MiniWindow", for: UUID.self) { $key in
            MiniWindow(key: key, windows: delegate.radio.miniWindows)
        }
        .commandsRemoved()
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .windowLevel(.floating)
        .windowResizability(.contentSize)

        Settings {
            PreferencesView()
        }
        .defaultSize(width: 800, height: 460)
        .windowResizability(.contentMinSize)
        .windowLevel(.floating)
        .restorationBehavior(.disabled)
    }
}

@MainActor @Observable
final class RadioWindowModel: RadioSessionPresenter {
    let toolbar = RadioToolbarModel()
    let account = SmartLinkModel()
    let layout = RadioLayout()
    private let audio = AudioCoordinator()
    private(set) var session: RadioSessionModel?
    private(set) var miniWindows: MiniWindowModel?
    private weak var window: NSWindow?

    func attach(to window: NSWindow) {
        guard self.window !== window else { return }
        self.window = window
        window.isRestorable = false
        window.setFrameAutosaveName("MainWindow")
        miniWindows = MiniWindowModel(window: window)
        guard session == nil else { return }
        NSColorPanel.setPickerMask(.wheelModeMask)
        let session = RadioSessionModel(manager: RadioManager(delegate: account), toolbar: toolbar)
        self.session = session
        account.session = session
        session.presentation.account = account
        session.presenter = self
        toolbar.toggleConnection = { [weak session] in session?.toggleConnection() }
        toolbar.changeAudio = { [weak audio] in audio?.setActive($0) }
        toolbar.changeSide = { [weak self] in self?.setSidePreference($0) }
        session.presentation.showStartup()
        session.start()
    }

    func shutdown() {
        guard let session else { return }
        AppLogger.sharedInstance.logMessage("Application closed by user", .info, #function, #file, #line)
        session.disconnect()
        audio.detach()
        AppLogger.sharedInstance.flush()
    }

    func sessionReady() {
        layout.setSideVisible(toolbar.sideViewOpen)
        if toolbar.macAudioActive { audio.setActive(true) }
    }

    func sessionClosed() {
        layout.setSideVisible(false)
        audio.detach()
        miniWindows?.closeMiniWindows()
    }

    func setSidePreference(_ visible: Bool) {
        toolbar.sideViewOpen = visible
        layout.setSideVisible(visible)
    }

    func nextSlice() {
        guard let radio = toolbar.controls?.radio, let active = radio.findActiveSlice() else { return }
        let slices = radio.slices.values.sorted { $0.frequency < $1.frequency }
        guard let index = slices.firstIndex(of: active), slices.count > 1 else { return }
        active.active = false
        slices[(index + 1) % slices.count].active = true
    }

    func stepFrequency(increasing: Bool) {
        guard let radio = toolbar.controls?.radio, let slice = radio.findActiveSlice() else { return }
        let delta = increasing ? slice.step : -slice.step
        slice.frequency += delta
        radio.panadapters[slice.panadapterId]?.center += delta
    }
}

private struct RadioCommands: Commands {
    @AppStorage(AppPreferences.markersEnabled.key) private var markersEnabled = AppPreferences.markersEnabled.defaultValue
    @Environment(\.openWindow) private var openWindow
    let model: RadioWindowModel
    private var toolbar: RadioToolbarModel { model.toolbar }

    var body: some Commands {
        CommandGroup(before: .appSettings) {
            Button("Radio Selection") { model.session?.showPicker() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
        }
        CommandGroup(after: .appSettings) {
            Button("Profiles") { openWindow(id: "ProfilesWindow") }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(!toolbar.isConnected)
            Button("Log Viewer") { openWindow(id: "LogViewerWindow") }
                .keyboardShortcut("l", modifiers: [.command, .shift])
        }
        CommandMenu("Radio") {
            Toggle("SmartLink enabled", isOn: Binding(
                get: { model.account.smartLinkEnabled }, set: model.account.setEnabled))
            Divider()
            Group {
                Button("New Pan") { toolbar.addPanadapter() }.keyboardShortcut("p")
                Toggle("Tnf On/Off", isOn: Binding(
                    get: { toolbar.controls?.tnfsEnabled.value ?? false }, set: toolbar.setTnfsEnabled))
                    .keyboardShortcut("t")
                Toggle("Markers On/Off", isOn: $markersEnabled)
                    .keyboardShortcut("m")
                Toggle("Side View On/Off", isOn: Binding(
                    get: { toolbar.sideViewOpen }, set: model.setSidePreference))
                    .keyboardShortcut("s")
                Button("Next Slice") { model.nextSlice() }.keyboardShortcut("n")
                Button("Toggle TX") { RadioSessionModel.toggleTransmit() }.keyboardShortcut("x")
                Button("Decr frequency") { model.stepFrequency(increasing: false) }.keyboardShortcut(.leftArrow)
                Button("Incr frequency") { model.stepFrequency(increasing: true) }.keyboardShortcut(.rightArrow)
            }
            .disabled(!toolbar.isConnected)
        }
        CommandGroup(before: .toolbar) {
            Toggle("xMini", isOn: Binding(
                get: { model.miniWindows?.isShowing == true },
                set: { model.miniWindows?.setShowing($0, openWindow: openWindow) }))
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(!toolbar.isConnected)
        }
        CommandGroup(replacing: .help) {
            Button("xSDR6000 Help") { openWindow(id: "xSDR6000HelpWindow") }
                .keyboardShortcut("?")
        }
    }
}
