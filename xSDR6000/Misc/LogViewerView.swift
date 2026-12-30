// Loads and filters log text for display in a scrollable AppKit text view.

import Foundation
import Observation
import SwiftUI

struct LogViewerView: View {
    @Bindable var model: LogViewerModel
    @AppStorage(AppPreferences.logLevel.key) private var level: LogViewerModel.Level = .debug
    let load: () -> Void
    let save: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            LogTextView(text: model.displayText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack {
                Button("Load", action: load)
                    .disabled(model.loading)
                Button("Save", action: save)
                    .disabled(model.loading || model.filtering || model.fileURL == nil)
                Spacer()
                Picker("Level", selection: $level) {
                    ForEach(LogViewerModel.Level.allCases, id: \.self) { level in
                        Text(level.rawValue).tag(level)
                    }
                }
                .fixedSize()
                Picker("Limit to", selection: $model.limit) {
                    ForEach(LogViewerModel.Limit.allCases, id: \.self) { limit in
                        Text(limit.rawValue).tag(limit)
                    }
                }
                .fixedSize()
                TextField("Filter", text: $model.query)
                    .frame(minWidth: 110, maxWidth: 250)
            }
        }
        .onChange(of: level, initial: true) { _, value in
            if model.level != value { model.level = value }
        }
        .padding(20)
        .frame(minWidth: 640, minHeight: 160)
        .alert("Log Viewer", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

private struct LogTextView: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        if let view = scroll.documentView as? NSTextView {
            view.isEditable = false
            view.isSelectable = true
            view.isRichText = false
            view.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
            view.layoutManager?.allowsNonContiguousLayout = true
            view.setAccessibilityLabel("Log entries")
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView, view.string != text else { return }
        view.string = text
    }
}

// MARK: - Log Viewer Model

@MainActor
@Observable
final class LogViewerModel {
    enum Level: String, CaseIterable, Sendable {
        case error = "Error", warning = "Warning", info = "Info", debug = "Debug"
    }

    enum Limit: String, CaseIterable, Sendable {
        case none = "None", prefix = "Prefix", contains = "Contains", excludes = "Excludes"
    }

    var level = Level.debug {
        didSet { refresh() }
    }
    var limit = Limit.none {
        didSet { refresh() }
    }
    var query = "" {
        didSet { refresh(debounce: true) }
    }
    private(set) var fileURL: URL?
    private(set) var displayText = ""
    private(set) var loading = false
    private(set) var filtering = false
    var errorMessage: String?

    @ObservationIgnored private var lines: [Substring] = []
    @ObservationIgnored private var filterTask: Task<Void, Never>?

    func load(_ url: URL) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let newLines = try await Task.detached(priority: .userInitiated) {
                try String(contentsOf: url, encoding: .utf8).split(whereSeparator: \.isNewline)
            }.value
            lines = newLines
            fileURL = url
            refresh()
        } catch {
            errorMessage = "Unable to load \(url.lastPathComponent).\n\(error.localizedDescription)"
        }
    }

    func save(_ url: URL, text: String) async {
        do {
            try await Task.detached(priority: .userInitiated) {
                try text.write(to: url, atomically: true, encoding: .utf8)
            }.value
        } catch {
            errorMessage = "Unable to save \(url.lastPathComponent).\n\(error.localizedDescription)"
        }
    }

    private func refresh(debounce: Bool = false) {
        filterTask?.cancel()
        filtering = true
        filterTask = Task { [weak self, lines, level, limit, query] in
            if debounce { try? await Task.sleep(for: .milliseconds(200)) }
            guard !Task.isCancelled else { return }
            let worker = Task.detached(priority: .userInitiated) {
                Self.filteredText(lines, level: level, limit: limit, query: query)
            }
            let text = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled else { return }
            self?.displayText = text
            self?.filtering = false
        }
    }

    nonisolated static func filteredText(_ lines: [Substring], level: Level,
                                         limit: Limit, query: String) -> String {
        var result = ""
        for line in lines {
            if Task.isCancelled { return "" }
            let matches: Bool
            switch level {
            case .debug: matches = true
            case .info: matches = line.contains(" [Info] ") || line.contains(" [Warning] ") || line.contains(" [Error] ")
            case .warning: matches = line.contains(" [Warning] ") || line.contains(" [Error] ")
            case .error: matches = line.contains(" [Error] ")
            }
            guard matches else { continue }
            if !query.isEmpty {
                switch limit {
                case .none: break
                case .prefix: guard line.hasPrefix(query) else { continue }
                case .contains: guard line.contains(query) else { continue }
                case .excludes: guard !line.contains(query) else { continue }
                }
            }
            if !result.isEmpty { result.append("\n") }
            result.append(contentsOf: line)
        }
        return result
    }
}
