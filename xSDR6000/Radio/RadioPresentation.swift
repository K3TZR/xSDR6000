// Sequences startup, login, and radio selection sheets so transitions wait for dismissal.

import SwiftUI

@MainActor @Observable
final class RadioPresentation {
    enum Sheet: Identifiable {
        case startup
        case login(Auth0Login)
        case picker(RadioPickerModel)
        case choice(Choice)

        var id: String {
            switch self {
            case .startup: "startup"
            case .login(let login): login.state
            case .picker: "picker"
            case .choice(let choice): choice.id.uuidString
            }
        }
    }

    struct Choice: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        let options: [String?]
        let warning: Bool
    }

    weak var account: SmartLinkModel?
    private(set) var sheet: Sheet?
    private var dismissing = false
    private var queued: [Sheet] = []
    private var afterDismissal: (() -> Void)?
    private var response: CheckedContinuation<Int?, Never>?
    private var choiceID: UUID?

    func showStartup() {
        if UserDefaults.standard[AppPreferences.showStartupMessage] { present(.startup) }
    }

    func showLogin(_ login: Auth0Login) {
        present(.login(login))
    }

    func showPicker() {
        guard let account else { return }
        if case .picker = sheet { return }
        let picker = RadioPickerModel(delegate: account)
        account.picker = picker
        present(.picker(picker))
    }

    private func present(_ next: Sheet) {
        if dismissing || sheet != nil {
            queued.append(next)
        } else {
            sheet = next
        }
    }

    func afterPickerDismissal(_ action: @escaping () -> Void) {
        guard case .picker = sheet else {
            action()
            return
        }
        afterDismissal = action
        dismiss()
    }

    func chooseConnectionAction(title: String, message: String, options: [String?], warning: Bool) async -> Int? {
        let choice = Choice(title: title, message: message, options: options, warning: warning)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else { continuation.resume(returning: nil); return }
                if let choiceID { cancel(choiceID) }
                choiceID = choice.id
                response = continuation
                present(.choice(choice))
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.cancel(choice.id) }
        }
    }

    private func cancel(_ id: UUID) {
        guard choiceID == id else { return }
        queued.removeAll { $0.id == id.uuidString }
        if case .choice = sheet { dismiss() } else { finish(nil) }
    }

    private func finish(_ index: Int?) {
        choiceID = nil
        response?.resume(returning: index)
        response = nil
    }

    func dismiss(_ index: Int? = nil) {
        guard let current = sheet else { return }
        dismissing = true
        sheet = nil
        if case .choice = current { finish(index) }
        if case .picker = current { account?.picker = nil }
        if case .login(let login) = current, login.showPickerOnDismiss { showPicker() }
    }

    // SwiftUI finishes removing the old sheet before another sheet or Auth0 can open.
    func didDismiss() {
        dismissing = false
        if !queued.isEmpty { sheet = queued.removeFirst() }
        let action = afterDismissal
        afterDismissal = nil
        action?()
    }
}

struct RadioSheets: ViewModifier {
    let presentation: RadioPresentation?

    func body(content: Content) -> some View {
        let sheetBinding = Binding(get: { presentation?.sheet }, set: { value in
            if value == nil { presentation?.dismiss() }
        })
        return content.sheet(item: sheetBinding, onDismiss: { presentation?.didDismiss() }, content: { sheet in
            switch sheet {
            case .startup:
                StartupMessage { presentation?.dismiss() }
            case .login(let login):
                Auth0LoginView(login: login) { presentation?.dismiss() }
            case .picker(let model):
                RadioPickerView(model: model) { presentation?.dismiss() }
            case .choice(let choice):
                VStack(spacing: 12) {
                    if choice.warning {
                        Image(systemName: "exclamationmark.triangle.fill").font(.largeTitle).foregroundStyle(.yellow)
                    }
                    Text(choice.title).font(.headline)
                    if !choice.message.isEmpty { Text(choice.message) }
                    ForEach(choice.options.indices, id: \.self) { index in
                        let option = choice.options[index]
                        Button(option ?? (choice.warning ? "Remote Control" : "---")) {
                            presentation?.dismiss(index)
                        }
                        .disabled(option == nil)
                        .keyboardShortcut(option == "Cancel" ? .cancelAction : option == "OK" ? .defaultAction : nil)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(24)
                .frame(width: 390)
            }
        })
    }
}

private struct StartupMessage: View {
    let close: () -> Void
    @State private var suppress = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Please help 👇").font(.headline)
            Text("""
        xSDR600 is starting to be useable for some even though it's far from complete.

        I want to focus on "stability" for the next few releases. I need feedback from users. If you see a bug or experience a crash, please take a minute to report it to:

        support@k3tzr.net

        If possible, include a copy of the log(s) found in:

        ~/Library/Application Support/net.k3tzr.xSDR6000/Logs/

        Thank you for your help! 👍
        """)
            HStack {
                Toggle("Don’t show this again", isOn: $suppress)
                Spacer()
                Button("OK") {
                    UserDefaults.standard[AppPreferences.showStartupMessage] = !suppress
                    close()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
    }
}
