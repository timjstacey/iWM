import Testing
import IWMCore

private let today = LogDay(year: 2026, month: 12, day: 15)
private let retention = LogRetention()

private func files(_ names: [String], size: UInt64 = 100) -> [String: UInt64] {
    Dictionary(uniqueKeysWithValues: names.map { ($0, size) })
}

@Suite struct LogRetentionTests {
    @Test func defaultInitValues() {
        #expect(retention.retentionDays == 7)
        #expect(retention.maxBytes == 10_000_000)
    }

    @Test func emptyFolderWritesTodaysFirstPart() {
        let plan = retention.plan(files: [:], today: today)
        #expect(plan == LogPlan(current: "iwm-20261215.log", delete: []))
    }

    @Test func todaysFileUnderCapIsReused() {
        let plan = retention.plan(files: ["iwm-20261215.log": 9_999_999], today: today)
        #expect(plan.current == "iwm-20261215.log")
    }

    @Test func todaysFileExactlyAtCapRollsToPartTwo() {
        let plan = retention.plan(files: ["iwm-20261215.log": 10_000_000], today: today)
        #expect(plan.current == "iwm-20261215-2.log")
    }

    @Test func partTwoUnderCapIsReused() {
        let plan = retention.plan(
            files: ["iwm-20261215.log": 10_000_000, "iwm-20261215-2.log": 5], today: today)
        #expect(plan.current == "iwm-20261215-2.log")
    }

    @Test func partTwoAtCapRollsToPartThree() {
        let plan = retention.plan(
            files: ["iwm-20261215.log": 10_000_000, "iwm-20261215-2.log": 10_000_000], today: today)
        #expect(plan.current == "iwm-20261215-3.log")
    }

    @Test func gapsUseHighestPart() {
        let plan = retention.plan(
            files: ["iwm-20261215.log": 10_000_000, "iwm-20261215-3.log": 7], today: today)
        #expect(plan.current == "iwm-20261215-3.log")
    }

    @Test func gapsRollFromHighestPart() {
        let plan = retention.plan(
            files: ["iwm-20261215.log": 1, "iwm-20261215-3.log": 10_000_000], today: today)
        #expect(plan.current == "iwm-20261215-4.log")
    }

    @Test func partTenIsHigherThanPartNine() {
        let plan = retention.plan(
            files: files(["iwm-20261215-9.log", "iwm-20261215-10.log"]), today: today)
        #expect(plan.current == "iwm-20261215-10.log")
    }

    @Test func yesterdayOnlyStartsNewFileAndIsKept() {
        let plan = retention.plan(files: ["iwm-20261214.log": 10_000_000], today: today)
        #expect(plan == LogPlan(current: "iwm-20261215.log", delete: []))
    }

    @Test(arguments: [
        ("iwm-20261208.log", false),
        ("iwm-20261207.log", true),
        ("iwm-20261207-2.log", true),
        ("iwm-20261208-2.log", false),
    ])
    func sevenDayBoundary(name: String, deleted: Bool) {
        let plan = retention.plan(files: files([name]), today: today)
        #expect(plan.delete.contains(name) == deleted)
    }

    @Test(arguments: [
        (LogDay(year: 2026, month: 12, day: 5), "iwm-20261127.log", true),
        (LogDay(year: 2026, month: 12, day: 5), "iwm-20261128.log", false),
        (LogDay(year: 2027, month: 1, day: 3), "iwm-20261226.log", true),
        (LogDay(year: 2027, month: 1, day: 3), "iwm-20261227.log", false),
        (LogDay(year: 2028, month: 3, day: 7), "iwm-20280228.log", true),
        (LogDay(year: 2028, month: 3, day: 7), "iwm-20280229.log", false),
        (LogDay(year: 2028, month: 3, day: 8), "iwm-20280229.log", true),
        (LogDay(year: 2028, month: 3, day: 8), "iwm-20280301.log", false),
        (LogDay(year: 2027, month: 3, day: 8), "iwm-20270228.log", true),
        (LogDay(year: 2027, month: 3, day: 7), "iwm-20270228.log", false),
    ])
    func calendarBoundaries(now: LogDay, name: String, deleted: Bool) {
        let plan = retention.plan(files: files([name]), today: now)
        #expect(plan.delete.contains(name) == deleted)
    }

    @Test func deleteListIsSortedAscending() {
        let old = ["iwm-20261101-2.log", "iwm-20261001.log", "iwm-20261101.log", "iwm-20260101.log"]
        let plan = retention.plan(files: files(old), today: today)
        #expect(plan.delete == ["iwm-20260101.log", "iwm-20261001.log", "iwm-20261101.log", "iwm-20261101-2.log"])
    }

    @Test func deleteNeverContainsCurrent() {
        let plan = retention.plan(
            files: files(["iwm-20261215.log", "iwm-20261215-2.log", "iwm-20261101.log"]), today: today)
        #expect(!plan.delete.contains(plan.current))
    }

    @Test func customRetentionDays() {
        let short = LogRetention(retentionDays: 2)
        let plan = short.plan(
            files: files(["iwm-20261212.log", "iwm-20261213.log"]), today: today)
        #expect(plan.delete == ["iwm-20261212.log"])
    }

    @Test func zeroRetentionDaysKeepsOnlyToday() {
        let none = LogRetention(retentionDays: 0)
        let plan = none.plan(files: files(["iwm-20261214.log", "iwm-20261215.log"]), today: today)
        #expect(plan == LogPlan(current: "iwm-20261215.log", delete: ["iwm-20261214.log"]))
    }

    @Test func customMaxBytes() {
        let small = LogRetention(maxBytes: 50)
        #expect(small.maxBytes == 50)
        let plan = small.plan(files: ["iwm-20261215.log": 50], today: today)
        #expect(plan.current == "iwm-20261215-2.log")
    }

    @Test func customMaxBytesJustUnderCapIsReused() {
        let small = LogRetention(maxBytes: 50)
        let plan = small.plan(files: ["iwm-20261215.log": 49], today: today)
        #expect(plan.current == "iwm-20261215.log")
    }

    @Test(arguments: [
        "iwm-20261332.log",
        "iwm-20261300.log",
        "iwm-20270229.log",
        "iwm-20261215-1.log",
        "iwm-20261215-0.log",
        "iwm-20261215-x.log",
        "iwm-20261215-.log",
        "iwm-20261215.txt",
        "iwm-20261215.log.bak",
        "iwm-2026121.log",
        "iwm.log",
        "other.log",
        "xiwm-20261215.log",
    ])
    func ignoredNamesAreNeverChosen(name: String) {
        let plan = retention.plan(files: [name: 99_999_999], today: today)
        #expect(plan.current == "iwm-20261215.log")
    }

    @Test(arguments: [
        "iwm-20240101-1.log",
        "iwm-20240132.log",
        "iwm-20270229.log",
        "iwm-20240101.log.bak",
        "iwm.log",
        "notes.txt",
        "iwm-20240101-x.log",
    ])
    func ignoredNamesAreNeverDeleted(name: String) {
        let plan = retention.plan(files: files([name]), today: today)
        #expect(plan.delete.isEmpty)
    }

    @Test func futureDatedFilesAreKeptAndNotChosen() {
        let plan = retention.plan(
            files: files(["iwm-20261216.log", "iwm-20270101-2.log"]), today: today)
        #expect(plan == LogPlan(current: "iwm-20261215.log", delete: []))
    }

    @Test func logDayOrdersByDate() {
        #expect(LogDay(year: 2026, month: 12, day: 31) < LogDay(year: 2027, month: 1, day: 1))
        #expect(LogDay(year: 2026, month: 2, day: 28) < LogDay(year: 2026, month: 3, day: 1))
        #expect(LogDay(year: 2026, month: 5, day: 2) > LogDay(year: 2026, month: 5, day: 1))
    }
}
