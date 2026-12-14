import Testing
import IWMCore

private let theme = Config.default.borders
private let custom = BorderTheme(
    active: Colour(r: 1, g: 2, b: 3), inactive: Colour(r: 4, g: 5, b: 6), resize: Colour(r: 7, g: 8, b: 9), width: 4)

private func plan(
    _ bordered: Set<WindowID>, active: WindowID?, resize: Bool = false, hidden: Set<WindowID> = [],
    theme: BorderTheme = theme
) -> [WindowID: Colour] {
    BorderPlan.colours(bordered: bordered, active: active, resizeMode: resize, hidden: hidden, theme: theme)
}

@Suite struct BorderPlanTests {
    @Test func theActiveWindowGetsTheActiveColourAndOthersInactive() {
        #expect(plan([1, 2, 3], active: 2) == [1: theme.inactive, 2: theme.active, 3: theme.inactive])
    }

    @Test func resizeModeColoursTheActiveWindowWithTheResizeColour() {
        #expect(plan([1, 2], active: 1, resize: true) == [1: theme.resize, 2: theme.inactive])
    }

    @Test func theColoursComeFromTheGivenTheme() {
        #expect(plan([1, 2], active: 1, theme: custom) == [1: custom.active, 2: custom.inactive])
        #expect(plan([1, 2], active: 1, resize: true, theme: custom) == [1: custom.resize, 2: custom.inactive])
    }

    @Test func anActiveWindowThatIsNotBorderedLeavesEveryBorderInactive() {
        #expect(plan([1, 2], active: 9) == [1: theme.inactive, 2: theme.inactive])
    }

    @Test func anActiveWindowThatIsNotBorderedGetsNoEntryInResizeMode() {
        #expect(plan([1], active: 9, resize: true) == [1: theme.inactive])
    }

    @Test func noActiveWindowLeavesEveryBorderInactive() {
        #expect(plan([1, 2], active: nil) == [1: theme.inactive, 2: theme.inactive])
    }

    @Test func hiddenWindowsHaveNoEntry() {
        #expect(plan([1, 2, 3], active: 1, hidden: [3]) == [1: theme.active, 2: theme.inactive])
    }

    @Test func aHiddenActiveWindowHasNoEntryAndOthersStayInactive() {
        #expect(plan([1, 2], active: 1, hidden: [1]) == [2: theme.inactive])
    }

    @Test func aHiddenWindowThatIsNotBorderedGetsNoEntry() {
        #expect(plan([1], active: 1, hidden: [7]) == [1: theme.active])
    }

    @Test func noBorderedWindowsGiveAnEmptyPlan() {
        #expect(plan([], active: 1).isEmpty)
    }
}
