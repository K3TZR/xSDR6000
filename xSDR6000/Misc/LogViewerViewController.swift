import SwiftUI
import UniformTypeIdentifiers

final class LogViewerViewController: NSViewController {
    private let model = LogViewerModel()
    private let frameName = "LogViewerWindow"

    override func viewDidLoad() {
        super.viewDidLoad()
        let content = LogViewerView(model: model, load: { [weak self] in
            self?.openLog()
        }, save: { [weak self] in
            self?.saveLog()
        })
        let host = NSHostingView(rootView: content)
        host.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.topAnchor.constraint(equalTo: view.topAnchor),
            host.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        Logger.sharedInstance.logMessage("Log Viewer opened", .debug, #function, #file, #line)
        Task { [model] in
            await model.load(URL.logs.appendingPathComponent(Logger.kLogFile))
        }
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        view.window?.setFrameUsingName(frameName)
        view.window?.level = .floating
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        view.window?.saveFrame(usingName: frameName)
    }

    private func openLog() {
        guard let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.directoryURL = URL.logs
        if let type = UTType(filenameExtension: "log") {
            panel.allowedContentTypes = [type]
        }
        panel.beginSheetModal(for: window) { [model] response in
            guard response == .OK, let url = panel.url else { return }
            Task { await model.load(url) }
        }
    }

    private func saveLog() {
        guard let window = view.window else { return }
        let panel = NSSavePanel()
        panel.directoryURL = .desktopDirectory
        panel.nameFieldStringValue = model.fileURL?.lastPathComponent ?? Logger.kLogFile
        if let type = UTType(filenameExtension: "log") {
            panel.allowedContentTypes = [type]
        }
        panel.beginSheetModal(for: window) { [model, text = model.displayText] response in
            guard response == .OK, let url = panel.url else { return }
            Task { await model.save(url, text: text) }
        }
    }
}
