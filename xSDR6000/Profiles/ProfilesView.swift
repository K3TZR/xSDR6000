import SwiftUI
import SwiftyUserDefaults
import xLib6000

final class ProfilesWindowController: NSWindowController, NSWindowDelegate {
    private let frameName = "ProfilesWindow"
    var onClose: (() -> Void)?

    init() {
        let content = NSHostingController(rootView: ProfilesView(model: ProfilesModel()))
        content.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 320),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false
        )
        super.init(window: window)
        window.title = "Profiles"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.level = .floating
        window.contentViewController = content
        window.contentMinSize = NSSize(width: 400, height: 270)
        window.delegate = self
        if !window.setFrameUsingName(frameName) { window.center() }
        Logger.sharedInstance.logMessage("Profiles window opened", .debug, #function, #file, #line)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func windowWillClose(_ notification: Notification) {
        window?.saveFrame(usingName: frameName)
        Logger.sharedInstance.logMessage("Profiles window closed", .debug, #function, #file, #line)
        onClose?()
    }
}

// MARK: - Profiles view

struct ProfilesView: View {
    @Bindable var model: ProfilesModel

    var body: some View {
        VStack(spacing: 12) {
            Picker("Profile type", selection: $model.group) {
                Text("Global").tag(Profile.Group.global)
                Text("Transmit").tag(Profile.Group.tx)
                Text("Microphone").tag(Profile.Group.mic)
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            List(model.names, id: \.self, selection: $model.selected) { name in
                HStack {
                    Text(verbatim: name)
                    Spacer()
                    if name == model.active {
                        Image(systemName: "checkmark").accessibilityLabel("Active profile")
                    }
                }
            }
            .listStyle(.bordered)
            .contextMenu(forSelectionType: String.self) { _ in
                EmptyView()
            } primaryAction: { names in
                if let name = names.first { model.perform(.load, name: name) }
            }
            .overlay {
                if model.names.isEmpty {
                    Text(model.available ? "No profiles" : "Profiles unavailable")
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                TextField("New profile name", text: $model.newName)
                    .disabled(!model.available || model.group == .global)
                    .onSubmit { model.perform(.create) }
                Button("Create") { model.perform(.create) }
                    .disabled(!model.canCreate)
            }
            HStack {
                Button("Load") { model.perform(.load) }
                Button("Reset") { model.perform(.reset) }
                    .disabled(model.group == .global)
                Spacer()
                Button("Delete", role: .destructive) { model.perform(.delete) }
            }
            .disabled(!model.canActOnSelection)
        }
        .padding(16)
        .frame(minWidth: 400, minHeight: 270)
    }
}

// MARK: - Profiles model

@MainActor @Observable
final class ProfilesModel: NSObject {
    enum Action: String {
        case load, create, reset, delete

        func command(for group: Profile.Group, name: String) -> String? {
            if group == .global && (self == .create || self == .reset) { return nil }
            // TX uses "tx" for loading and "transmit" for mutations.
            let type = group == .tx && self != .load ? "transmit" : group.rawValue
            let value = group == .global || self == .load ? name : name.replacingOccurrences(of: "*", with: "")
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !value.contains("\""), !value.contains(where: \.isNewline) else { return nil }
            return "profile \(type) \(rawValue) \"\(value)\""
        }
    }

    var group = Profile.Group(rawValue: Defaults.profileType.lowercased()) ?? .global {
        didSet {
            guard oldValue != group else { return }
            Defaults.profileType = group.rawValue
            connect(Api.sharedInstance.radio?.profiles[group.rawValue])
        }
    }
    var newName = ""
    var selected: String?
    private(set) var names: [String] = []
    private(set) var active = ""
    private var profile: Profile?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    var available: Bool { profile != nil }
    var canCreate: Bool { available && Action.create.command(for: group, name: newName) != nil }
    var canActOnSelection: Bool {
        newName.isEmpty && selected.map(names.contains) == true
    }

    override init() {
        super.init()
        NCtr.makeObserver(self, with: #selector(added), of: .profileHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(removed), of: .profileWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(disconnected), of: .radioWillBeRemoved)
        connect(Api.sharedInstance.radio?.profiles[group.rawValue])
    }

    private func connect(_ source: Profile?) {
        observations.removeAll()
        profile = source
        selected = nil
        newName = ""
        if let source {
            observations = [
                source.observe(\.list) { [weak self] _, _ in
                    DispatchQueue.main.async { self?.refresh() }
                },
                source.observe(\.selection) { [weak self] _, _ in
                    DispatchQueue.main.async { self?.refresh() }
                }
            ]
        }
        refresh()
    }

    private func refresh() {
        names = profile?.list ?? []
        active = profile?.selection ?? ""
        selected = names.contains(active) ? active : nil
    }

    @objc private func added(_ note: Notification) {
        guard let source = note.object as? Profile else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, source.id == group.rawValue, source !== profile,
                  Api.sharedInstance.radio?.profiles[source.id] === source else { return }
            connect(source)
        }
    }

    @objc private func removed(_ note: Notification) {
        guard let source = note.object as? Profile else { return }
        DispatchQueue.main.async { [weak self] in
            if self?.profile === source { self?.connect(nil) }
        }
    }

    @objc private func disconnected(_ note: Notification) {
        DispatchQueue.main.async { [weak self] in self?.connect(nil) }
    }

    func perform(_ action: Action, name: String? = nil) {
        guard let radio = Api.sharedInstance.radio, let profile,
              radio.profiles[group.rawValue] === profile else { return }

        // A highlighted row is a pending choice until Load or double-click.
        let target: String
        if action == .create {
            target = newName
        } else {
            guard newName.isEmpty, let choice = name ?? selected, profile.list.contains(choice) else { return }
            target = choice
        }
        guard let command = action.command(for: group, name: target) else { return }
        Logger.sharedInstance.logMessage(command, .debug, #function, #file, #line)
        radio.sendCommand(command)
        if action == .create { newName = "" }
    }
}
