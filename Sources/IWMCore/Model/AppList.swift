import Foundation

/// A running app, as `iwm --list-apps` sees it.
public struct AppListEntry: Equatable, Sendable {
    public var bundleID: String?
    public var name: String?

    public init(bundleID: String?, name: String?) {
        self.bundleID = bundleID
        self.name = name
    }
}

public enum AppList {
    /// One line per app that has a bundle ID: the ID padded with spaces to the longest ID plus two, then the
    /// name. Sorted by name, case-insensitively. An app without a name gets its bundle ID alone.
    public static func lines(_ apps: [AppListEntry]) -> [String] {
        let listed = apps.compactMap { app in app.bundleID.map { (id: $0, name: app.name) } }
        let width = (listed.map(\.id.count).max() ?? 0) + 2
        return listed
            .sorted { ($0.name ?? "").localizedCaseInsensitiveCompare($1.name ?? "") == .orderedAscending }
            .map { app in
                guard let name = app.name else { return app.id }
                return app.id + String(repeating: " ", count: width - app.id.count) + name
            }
    }
}
