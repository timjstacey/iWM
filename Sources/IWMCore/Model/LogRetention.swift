import Foundation

/// A calendar date, as the log file names carry it.
public struct LogDay: Equatable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public static func < (lhs: LogDay, rhs: LogDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

/// The file to write and the files to delete.
public struct LogPlan: Equatable, Sendable {
    public let current: String
    public let delete: [String]

    public init(current: String, delete: [String]) {
        self.current = current
        self.delete = delete
    }
}

/// Decides which `iwm-YYYYMMDD.log` / `iwm-YYYYMMDD-N.log` file to write and which old ones to delete.
public struct LogRetention: Sendable {
    public let retentionDays: Int
    public let maxBytes: UInt64

    public init(retentionDays: Int = 7, maxBytes: UInt64 = 10_000_000) {
        self.retentionDays = retentionDays
        self.maxBytes = maxBytes
    }

    private struct Entry {
        let name: String
        let day: LogDay
        let part: Int
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    /// `files` maps each file name in the folder to its size in bytes.
    public func plan(files: [String: UInt64], today: LogDay) -> LogPlan {
        let entries = files.keys.compactMap(Self.parse)
        let current = currentName(entries: entries, sizes: files, today: today)
        let expired = entries.filter { age(of: $0.day, today: today) > retentionDays }
        let sorted = expired.sorted { ($0.day, $0.part) < ($1.day, $1.part) }
        return LogPlan(current: current, delete: sorted.map(\.name).filter { $0 != current })
    }

    private func currentName(entries: [Entry], sizes: [String: UInt64], today: LogDay) -> String {
        let todays = entries.filter { $0.day == today }
        guard let latest = todays.max(by: { $0.part < $1.part }) else {
            return Self.name(day: today, part: 1)
        }
        let size = sizes[latest.name] ?? 0
        return size >= maxBytes ? Self.name(day: today, part: latest.part + 1) : latest.name
    }

    /// Whole days from `day` to `today`; negative for a future date.
    private func age(of day: LogDay, today: LogDay) -> Int {
        guard let from = Self.date(day), let to = Self.date(today) else { return 0 }
        return Self.calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    private static func date(_ day: LogDay) -> Date? {
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
    }

    private static func name(day: LogDay, part: Int) -> String {
        let stamp = String(format: "%04d%02d%02d", day.year, day.month, day.day)
        return part == 1 ? "iwm-\(stamp).log" : "iwm-\(stamp)-\(part).log"
    }

    private static func parse(_ name: String) -> Entry? {
        guard name.hasPrefix("iwm-"), name.hasSuffix(".log") else { return nil }
        let body = name.dropFirst(4).dropLast(4)
        let pieces = body.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard let stamp = pieces.first, stamp.count == 8, stamp.allSatisfy(\.isASCIIDigit) else { return nil }
        guard let part = parsePart(pieces.count > 1 ? pieces[1] : nil) else { return nil }
        let digits = stamp.compactMap(\.wholeNumberValue)
        let day = LogDay(
            year: digits[0..<4].reduce(0) { $0 * 10 + $1 }, month: digits[4] * 10 + digits[5],
            day: digits[6] * 10 + digits[7])
        guard isValid(day) else { return nil }
        return Entry(name: name, day: day, part: part)
    }

    /// No suffix is part 1; a suffix must be a plain number of 2 or more.
    private static func parsePart(_ text: Substring?) -> Int? {
        guard let text else { return 1 }
        guard text.allSatisfy(\.isASCIIDigit), let part = Int(text), part >= 2, String(part) == text else {
            return nil
        }
        return part
    }

    private static func isValid(_ day: LogDay) -> Bool {
        guard let date = date(day) else { return false }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return parts.year == day.year && parts.month == day.month && parts.day == day.day
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
