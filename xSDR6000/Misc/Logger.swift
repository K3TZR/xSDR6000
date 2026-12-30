// Routes application messages to the logging system and manages rotating log files.

import Foundation
import OSLog
import xLib6000

final class AppLogger: LogHandler, Sendable {
    static let sharedInstance = AppLogger()
    static let kLogFile = AppDelegate.kAppName + ".log"
    static let subsystem = Bundle.main.bundleIdentifier ?? "net.k3tzr.xSDR6000"

    let version = Version()
    private let files = RotatingLogFile(url: URL.logs.appendingPathComponent(kLogFile))
    private let application = Logger(subsystem: subsystem, category: "Application")
    private let radio = Logger(subsystem: subsystem, category: "Radio")
    private let smartLink = Logger(subsystem: subsystem, category: "SmartLink")
    private let audio = Logger(subsystem: subsystem, category: "Audio")
    private let panadapter = Logger(subsystem: subsystem, category: "Panadapter")
    private let waterfall = Logger(subsystem: subsystem, category: "Waterfall")

    private init() {
        let info = Bundle.main.infoDictionary
        let release = info?["CFBundleShortVersionString"] as? String ?? version.string
        let build = info?["CFBundleVersion"] as? String ?? "unknown"
        let details = "\(AppDelegate.kAppName) \(release) (\(build)), \(ProcessInfo.processInfo.operatingSystemVersionString)"
        application.notice("\(details, privacy: .public)")
        files.append(details, level: .info)
    }

    private func logger(for file: StaticString) -> Logger {
        let source = String(describing: file)
        if source.contains("Wan") || source.contains("SmartLink") { return smartLink }
        if source.contains("Audio") { return audio }
        if source.contains("Waterfall") { return waterfall }
        if source.contains("Panadapter") || source.contains("Panafall") { return panadapter }
        if source.contains("Radio") || source.contains("ApiPackage") { return radio }
        return application
    }

    func logMessage(_ msg: String, _ level: MessageLevel, _ function: StaticString,
                    _ file: StaticString, _ line: Int) {
        let log = logger(for: file)
        // LogHandler supplies a preformatted string, so individual fields cannot be redacted here.
        switch level {
        case .verbose, .debug: log.debug("\(msg, privacy: .private)")
        case .info: log.info("\(msg, privacy: .private)")
        case .warning: log.warning("\(msg, privacy: .private)")
        case .error: log.error("\(msg, privacy: .private)")
        case .severe: log.fault("\(msg, privacy: .private)")
        }
        files.append(msg, level: level)
    }

    func flush() {
        files.flush()
    }
}

// The serial queue owns the formatter, file handle, and byte count.
final class RotatingLogFile: @unchecked Sendable {
    private let queue = DispatchQueue(label: "xSDR6000.fileLog", qos: .utility)
    private let diagnostics = Logger(subsystem: AppLogger.subsystem, category: "LogFile")
    private let url: URL
    private let maxBytes: UInt64
    private let formatter = DateFormatter()
    private var handle: FileHandle?
    private var size: UInt64 = 0

    init(url: URL, maxBytes: UInt64 = 20_000_000) {
        self.url = url
        self.maxBytes = maxBytes
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss:SSS"
    }

    func append(_ message: String, level: MessageLevel) {
        let date = Date()
        queue.async { [self] in
            // Keep the viewer's existing severity filters compatible with severe events.
            let label = level == .severe ? "Error" : String(describing: level).capitalized
            let detail = level == .severe ? "[Severe] " : ""
            let data = Data("\(formatter.string(from: date)) [\(label)] \(detail)\(message)\n".utf8)
            do {
                if handle == nil { try open() }
                if size > 0 && size + UInt64(data.count) > maxBytes {
                    try rotate()
                    try open()
                }
                try handle?.write(contentsOf: data)
                size += UInt64(data.count)
            } catch {
                handle = nil
                diagnostics.error("Log write failed: \(error.localizedDescription)")
            }
        }
    }

    func flush() {
        queue.sync {}
    }

    private func open() throws {
        let manager = FileManager.default
        if !manager.fileExists(atPath: url.path) {
            try Data().write(to: url, options: .withoutOverwriting)
        }
        let file = try FileHandle(forWritingTo: url)
        size = try file.seekToEnd()
        handle = file
    }

    private func rotate() throws {
        try handle?.close()
        handle = nil
        let manager = FileManager.default
        func archive(_ index: Int) -> URL {
            url.deletingPathExtension().appendingPathExtension("\(index).log")
        }
        // Keep the current file and four older files, all selectable in the viewer.
        if manager.fileExists(atPath: archive(4).path) {
            try manager.removeItem(at: archive(4))
        }
        for index in (1...3).reversed() where manager.fileExists(atPath: archive(index).path) {
            try manager.moveItem(at: archive(index), to: archive(index + 1))
        }
        try manager.moveItem(at: url, to: archive(1))
    }
}
