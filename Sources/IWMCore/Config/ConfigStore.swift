/// The running config: the last good one, and what went wrong with the latest load.
public struct ConfigStore: Sendable {
    public enum Source: Equatable, Sendable {
        case defaults, file
    }

    public private(set) var config = Config.default
    public private(set) var errors: [ConfigError] = []
    public private(set) var source = Source.defaults

    public init() {}

    /// Loads the file's text (nil when there is no file). A text with errors changes nothing but
    /// `errors`. Returns whether `config` changed.
    @discardableResult
    public mutating func load(text: String?) -> Bool {
        guard let text else { return accept(.default, source: .defaults) }
        switch Config.load(text: text) {
        case .success(let loaded): return accept(loaded, source: .file)
        case .failure(let failure):
            errors = failure.errors
            return false
        }
    }

    /// The file exists but could not be read. Changes nothing but `errors`.
    @discardableResult
    public mutating func readFailed(_ message: String) -> Bool {
        errors = [ConfigError(line: 0, kind: .readFailed(message))]
        return false
    }

    private mutating func accept(_ loaded: Config, source: Source) -> Bool {
        let changed = loaded != config
        config = loaded
        self.source = source
        errors = []
        return changed
    }
}
