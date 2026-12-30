// Manages supporting applications and their launch parameters and timing.

import SwiftUI
import UniformTypeIdentifiers

enum SupportingAppKeys {
    // RadioManager also uses these keys when launching supporting applications.
    static let kAppName = "appName"
    static let kEnabled = "enabled"
    static let kDelay = "delay"
    static let kInterval = "interval"
    static let kParameters = "parameters"
}

struct InfoPrefsView: View {
    @State private var model = InfoPrefsModel()
    @State private var choosingApp = false
    @State private var importError: String?
    let radioVersion: String
    @State private var selection: SupportingApp.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Supporting Apps").font(.headline)
            Table(model.apps, selection: $selection) {
                TableColumn("Name") { app in
                    TextField("Name", text: model.binding(app, \.name))
                }
                TableColumn("Enabled") { app in
                    Toggle("Enabled", isOn: model.binding(app, \.enabled)).labelsHidden()
                }.width(60)
                TableColumn("Delay") { app in
                    Toggle("Delay", isOn: model.binding(app, \.delay)).labelsHidden()
                }.width(50)
                TableColumn("Interval") { app in
                    TextField("Interval", value: model.binding(app, \.interval), format: .number.grouping(.never))
                }.width(65)
                TableColumn("Parameters") { app in
                    TextField("Parameters", text: model.binding(app, \.parameters))
                }
            }
            .textFieldStyle(.plain)
            HStack {
                Button("Add") { choosingApp = true }
                Button("Delete") {
                    model.apps.removeAll { $0.id == selection }
                    selection = nil
                }
                .disabled(selection == nil)
            }
            Divider()
            LabeledContent("xSDR6000 Version", value: AppLogger.sharedInstance.version.string)
            LabeledContent("Radio Version", value: radioVersion)
        }
        .fileImporter(isPresented: $choosingApp, allowedContentTypes: [.applicationBundle]) { result in
            switch result {
            case .success(let url):
                model.apps.append(SupportingApp(name: url.deletingPathExtension().lastPathComponent))
            case .failure(let error):
                importError = error.localizedDescription
            }
        }
        .fileDialogDefaultDirectory(URL.applicationDirectory)
        .alert("Unable to add application", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
    }
}

@MainActor
private struct SupportingApp: Identifiable {
    typealias Keys = SupportingAppKeys
    let id = UUID()
    private var original: [String: Any]
    var name: String
    var enabled: Bool
    var delay: Bool
    var interval: Int
    var parameters: String

    init(_ values: [String: Any]) {
        original = values
        name = values[Keys.kAppName] as? String ?? ""
        enabled = values[Keys.kEnabled] as? Bool ?? false
        delay = values[Keys.kDelay] as? Bool ?? false
        interval = values[Keys.kInterval] as? Int ?? 0
        parameters = values[Keys.kParameters] as? String ?? ""
    }

    init(name: String) {
        self.init([Keys.kAppName: name])
    }

    var dictionary: [String: Any] {
        var values = original
        values[Keys.kAppName] = name
        values[Keys.kEnabled] = enabled
        values[Keys.kDelay] = delay
        values[Keys.kInterval] = interval
        values[Keys.kParameters] = parameters
        return values
    }
}

@MainActor @Observable
private final class InfoPrefsModel {
    var apps = UserDefaults.standard[AppPreferences.supportingApps].map { SupportingApp($0) } {
        didSet { UserDefaults.standard[AppPreferences.supportingApps] = apps.map(\.dictionary) }
    }

    func binding<Value>(_ app: SupportingApp, _ key: WritableKeyPath<SupportingApp, Value>) -> Binding<Value> {
        Binding(get: {
            (self.apps.first { $0.id == app.id } ?? app)[keyPath: key]
        }, set: { value in
            guard let index = self.apps.firstIndex(where: { $0.id == app.id }) else { return }
            self.apps[index][keyPath: key] = value
        })
    }
}
