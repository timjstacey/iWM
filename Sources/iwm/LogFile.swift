import Foundation
import IWMCore

/// When iWM starts detached (Login Item, `open`), stdout is /dev/null. Then fd 1 and 2 are pointed at
/// a daily file in ~/Library/Logs/iWM/, trimmed by `LogRetention`. A run with a real stdout is left alone.
@MainActor enum LogFile {
    private static let retention = LogRetention()
    private static var currentName: String?
    private static var timer: Timer?

    static func startIfDetached() {
        guard stdoutIsDevNull() else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            MainActor.assumeIsolated { refresh() }
        }
    }

    private static func stdoutIsDevNull() -> Bool {
        var out = stat()
        var null = stat()
        guard fstat(1, &out) == 0, stat("/dev/null", &null) == 0 else { return false }
        return out.st_rdev == null.st_rdev && (out.st_mode & S_IFMT) == (null.st_mode & S_IFMT)
    }

    private static func folder() -> String {
        NSHomeDirectory() + "/Library/Logs/iWM"
    }

    /// Trims old files, then switches to the planned file when it differs from the open one.
    private static func refresh() {
        let folder = folder()
        do {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        } catch {
            log("logFile: create \(folder) failed: \(error)")
            return
        }
        let plan = retention.plan(files: sizes(in: folder), today: today())
        for name in plan.delete { remove("\(folder)/\(name)") }
        guard plan.current != currentName else { return }
        open("\(folder)/\(plan.current)", name: plan.current)
    }

    private static func sizes(in folder: String) -> [String: UInt64] {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: folder)
        } catch {
            log("logFile: list \(folder) failed: \(error)")
            return [:]
        }
        var sizes: [String: UInt64] = [:]
        for name in names {
            var info = stat()
            guard stat("\(folder)/\(name)", &info) == 0 else { continue }
            sizes[name] = UInt64(info.st_size)
        }
        return sizes
    }

    private static func today() -> LogDay {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day], from: Date())
        return LogDay(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    private static func remove(_ path: String) {
        do {
            try FileManager.default.removeItem(atPath: path)
        } catch {
            log("logFile: delete \(path) failed: \(error)")
        }
    }

    private static func open(_ path: String, name: String) {
        let fd = Darwin.open(path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard fd >= 0 else {
            log("logFile: open \(path) failed: \(String(cString: strerror(errno)))")
            return
        }
        defer { close(fd) }
        guard dup2(fd, 1) >= 0, dup2(fd, 2) >= 0 else {
            log("logFile: dup2 \(path) failed: \(String(cString: strerror(errno)))")
            return
        }
        currentName = name
        log("log file: \(name), app: \(Bundle.main.bundlePath)")
    }
}
