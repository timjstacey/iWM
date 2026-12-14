import Testing
import CoreGraphics
import IWMCore

// Shared by RegistryTests and WindowEventFixtureTests.

let laptopUUID = "LAPTOP-UUID"
let dellUUID = "10C63F6F-E513-6225-0857-D6964E3302DB"

func laptopKey(_ space: UInt64) -> SpaceKey { SpaceKey(display: laptopUUID, space: space) }
func dellKey(_ space: UInt64) -> SpaceKey { SpaceKey(display: dellUUID, space: space) }

/// Laptop Spaces 1, 83 and a full-screen Space 90; Dell Spaces 72, 68. Both start on their first Space.
let initialTopology: [DisplaySpaces] = [
    DisplaySpaces(display: laptopUUID, current: 1, spaces: [1, 83, 90], fullScreen: [90]),
    DisplaySpaces(display: dellUUID, current: 72, spaces: [72, 68]),
]

let dellViewport = Viewport(frame: CGRect(x: 1440, y: 25, width: 1920, height: 1055), gap: 16)

/// A registry that has read `topology` (default: `initialTopology`).
func registry(topology: [DisplaySpaces] = initialTopology, admission: Admission = Admission()) -> Registry {
    var registry = Registry(admission: admission)
    _ = registry.apply(.spacesRead(topology))
    return registry
}

/// Creates the window through `appeared` and, when `facts` is given, describes it. Returns all intents.
@discardableResult
func addWindow(
    _ registry: inout Registry, _ wid: WindowID, pid: Int32 = 100, space: UInt64? = 1,
    facts: WindowFacts? = WindowFacts()
) -> [LayoutIntent] {
    let created = registry.apply(.appeared(wid, pid: pid, space: space))
    guard let facts else { return created }
    return created + registry.apply(.described(wid, facts))
}

/// Applies the events in order and returns every intent, in order.
@discardableResult
func applyAll(_ registry: inout Registry, _ events: [WindowEvent]) -> [LayoutIntent] {
    var intents: [LayoutIntent] = []
    for event in events { intents += registry.apply(event) }
    return intents
}

/// Workspaces with both display viewports, ready for `apply(_:)`.
func workspacesWithBothDisplays() -> Workspaces {
    var ws = Workspaces()
    ws.setViewport(laptopViewport, for: laptopUUID)
    ws.setViewport(dellViewport, for: dellUUID)
    return ws
}

/// The insert and remove intents that name the window.
func windowIntents(_ intents: [LayoutIntent], _ wid: WindowID) -> [LayoutIntent] {
    intents.filter {
        switch $0 {
        case .insert(let id, _), .remove(let id), .append(let id, _): return id == wid
        case .replace(let old, with: let new): return old == wid || new == wid
        case .setActiveSpace, .removeSpace: return false
        }
    }
}
