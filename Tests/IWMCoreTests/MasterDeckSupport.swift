import CoreGraphics
import IWMCore

// Shared by the master-deck and stack-limit tests.

/// A master-deck tile built by inserting the windows in order: the first is the master, the rest
/// are the deck, and the last inserted is focused and in front.
func masterDeckOf(_ ids: [WindowID]) -> Tile {
    var tile = Tile(layout: .masterDeck)
    for id in ids { tile.insert(id) }
    return tile
}

/// `masterDeckOf(ids)` after focusing each of `focusing` in turn.
func masterDeckOf(_ ids: [WindowID], focusing: [WindowID]) -> Tile {
    var tile = masterDeckOf(ids)
    for id in focusing { tile.focus(id) }
    return tile
}

/// From master-stack, two presses of cycle-layout: master-deck, then the deck.
func cycleToDeck(_ ws: inout Workspaces, on display: String) {
    ws.cycleLayout(on: display)
    ws.cycleLayout(on: display)
}

/// Display "A", Space 1 on `viewport`, new tiles in `layout`, the windows inserted in order.
func layoutWorkspaces(_ layout: LayoutKind, _ viewport: Viewport, _ ids: [WindowID]) -> Workspaces {
    var ws = Workspaces()
    ws.defaultLayout = layout
    ws.setViewport(viewport, for: "A")
    ws.setActiveSpace(1, on: "A")
    for id in ids { ws.insert(id, into: SpaceKey(display: "A", space: 1)) }
    return ws
}
