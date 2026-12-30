// Handles file selection for opening logs and saving the contents of the viewer.

import SwiftUI
import UniformTypeIdentifiers

struct LogViewerWindow: View {
    private final class Host {
        weak var window: NSWindow?
    }

    @State private var host = Host()
    @State private var model = LogViewerModel()

    var body: some View {
        LogViewerView(model: model, load: openLog, save: saveLog)
            .background(WindowAttachment { window in
                host.window = window
                window.level = .floating
                window.setFrameAutosaveName("LogViewerWindow")
            })
            .task {
                guard model.fileURL == nil else { return }
                AppLogger.sharedInstance.logMessage("Log Viewer opened", .debug, #function, #file, #line)
                await model.load(URL.logs.appendingPathComponent(AppLogger.kLogFile))
            }
    }

    private func openLog() {
        guard let window = host.window else { return }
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
        guard let window = host.window else { return }
        let panel = NSSavePanel()
        panel.directoryURL = .desktopDirectory
        panel.nameFieldStringValue = model.fileURL?.lastPathComponent ?? AppLogger.kLogFile
        if let type = UTType(filenameExtension: "log") {
            panel.allowedContentTypes = [type]
        }
        panel.beginSheetModal(for: window) { [model, text = model.displayText] response in
            guard response == .OK, let url = panel.url else { return }
            Task { await model.save(url, text: text) }
        }
    }
}
