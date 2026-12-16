import Testing
import IWMCore

// The API these tests assume (`iwm --list-apps`), to be implemented in IWMCore:
//
//   public struct AppListEntry: Equatable, Sendable {
//       public var bundleID: String?
//       public var name: String?
//       public init(bundleID: String?, name: String?)
//   }
//   public enum AppList {
//       /// One line per app that has a bundle ID: the ID padded with spaces to the longest ID plus two,
//       /// then the name. Sorted by name, case-insensitively. An app without a name gets its bundle ID
//       /// alone (no padding). Apps without a bundle ID are skipped.
//       public static func lines(_ apps: [AppListEntry]) -> [String]
//   }

private func entry(_ bundleID: String?, _ name: String?) -> AppListEntry {
    AppListEntry(bundleID: bundleID, name: name)
}

@Suite struct AppListTests {
    @Test func noAppsGiveNoLines() {
        #expect(AppList.lines([]) == [])
    }

    @Test func oneAppIsItsIDTwoSpacesAndItsName() {
        #expect(AppList.lines([entry("com.apple.finder", "Finder")]) == ["com.apple.finder  Finder"])
    }

    @Test func idsArePaddedToTheLongestIDPlusTwoSpaces() {
        let lines = AppList.lines([entry("a.b", "Alpha"), entry("com.longer.id", "Beta")])
        #expect(lines == ["a.b            Alpha", "com.longer.id  Beta"])
    }

    @Test func appsAreSortedByNameIgnoringCase() {
        let lines = AppList.lines([entry("c.c", "cherry"), entry("a.a", "Banana"), entry("b.b", "apple"), entry("d.d", "Date")])
        #expect(lines == ["b.b  apple", "a.a  Banana", "c.c  cherry", "d.d  Date"])
    }

    @Test func sortingIsByNameNotByID() {
        let lines = AppList.lines([entry("a.a", "Zed"), entry("z.z", "Ann")])
        #expect(lines == ["z.z  Ann", "a.a  Zed"])
    }

    @Test func anAppWithoutABundleIDIsSkipped() {
        let lines = AppList.lines([entry(nil, "Ghost"), entry("a.a", "Real")])
        #expect(lines == ["a.a  Real"])
    }

    @Test func aSkippedAppDoesNotWidenThePadding() {
        let lines = AppList.lines([entry(nil, "Ghost"), entry("a.a", "Real"), entry("bb.bb", "Zed")])
        #expect(lines == ["a.a    Real", "bb.bb  Zed"])
    }

    @Test func anAppWithoutANameIsItsBundleIDAlone() {
        #expect(AppList.lines([entry("com.x.y", nil)]) == ["com.x.y"])
    }

    @Test func anAppWithoutABundleIDAndNameIsSkipped() {
        #expect(AppList.lines([entry(nil, nil)]) == [])
    }

    @Test func aNamelessAppStillCountsForThePadding() {
        let lines = AppList.lines([entry("a.a", "Alpha"), entry("long.id.here", nil)])
        #expect(lines.contains("a.a           Alpha"))
        #expect(lines.contains("long.id.here"))
        #expect(lines.count == 2)
    }
}
