import Testing
import IWMCore

/// After a Space switch, iWM focuses the arriving Space's tile window unless macOS already focused a
/// window there.
@Suite struct SpaceFocusTests {
    @Test func macFocusLeftOnAnotherSpaceGivesTheTileWindow() {
        #expect(SpaceFocus.target(tileFocused: 7, macFocused: 3, macFocusedSpace: 96,
                                  macFocusedOnAllSpaces: false, activeSpace: 1) == 7)
    }

    @Test func noMacFocusGivesTheTileWindow() {
        #expect(SpaceFocus.target(tileFocused: 7, macFocused: nil, macFocusedSpace: nil,
                                  macFocusedOnAllSpaces: false, activeSpace: 1) == 7)
    }

    @Test func macFocusOnTheArrivingSpaceIsLeftAlone() {
        #expect(SpaceFocus.target(tileFocused: 7, macFocused: 3, macFocusedSpace: 1,
                                  macFocusedOnAllSpaces: false, activeSpace: 1) == nil)
    }

    @Test func macFocusOnAnAllDesktopsWindowIsLeftAlone() {
        #expect(SpaceFocus.target(tileFocused: 7, macFocused: 3, macFocusedSpace: 96,
                                  macFocusedOnAllSpaces: true, activeSpace: 1) == nil)
    }

    @Test func anEmptyTileFocusesNothing() {
        #expect(SpaceFocus.target(tileFocused: nil, macFocused: 3, macFocusedSpace: 96,
                                  macFocusedOnAllSpaces: false, activeSpace: 1) == nil)
    }

    @Test func macFocusUnknownSpaceGivesTheTileWindow() {
        #expect(SpaceFocus.target(tileFocused: 7, macFocused: 3, macFocusedSpace: nil,
                                  macFocusedOnAllSpaces: false, activeSpace: 1) == 7)
    }
}
