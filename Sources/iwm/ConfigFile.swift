import Foundation
import IWMCore

/// Where the config file is and how it is read into the `ConfigStore`.
enum ConfigFile {
    /// `--config <path>` if given, else `~/.config/iwm/config`.
    static func path(arguments: [String]) -> String {
        guard let flag = arguments.firstIndex(of: "--config"), arguments.indices.contains(flag + 1) else {
            return NSString(string: "~/.config/iwm/config").expandingTildeInPath
        }
        return NSString(string: arguments[flag + 1]).expandingTildeInPath
    }

    /// Reads the file into the store and logs the result. Returns whether the store's config changed.
    @discardableResult
    static func load(path: String, into store: inout ConfigStore) -> Bool {
        let changed: Bool
        switch read(path) {
        case .success(let text): changed = store.load(text: text)
        case .failure(let failure): changed = store.readFailed(failure.message)
        }
        log(summary(path: path, store: store))
        for error in store.errors { log("config error \(error)") }
        return changed
    }

    private static func summary(path: String, store: ConfigStore) -> String {
        guard store.errors.isEmpty else { return "config: errors in \(path), keeping the last good config" }
        if store.source == .defaults { return "config: no file at \(path), defaults" }
        return "config: loaded \(path)"
    }

    private struct ReadFailure: Error { let message: String }

    /// The file's text, nil when there is no file.
    private static func read(_ path: String) -> Result<String?, ReadFailure> {
        guard path.hasPrefix("/") else { return .failure(ReadFailure(message: "relative path: \(path)")) }
        guard FileManager.default.fileExists(atPath: path) else { return .success(nil) }
        let data: Data
        do {
            data = try Data(contentsOf: URL(fileURLWithPath: path))
        } catch {
            return .failure(ReadFailure(message: error.localizedDescription))
        }
        guard let text = String(data: data, encoding: .utf8) else { return .failure(ReadFailure(message: "not UTF-8")) }
        return .success(text)
    }
}
