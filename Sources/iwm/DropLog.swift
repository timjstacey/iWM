import IWMCore

extension DragKind {
    /// The log words for a drag: `none`, `move` or `resize left bottom`.
    var logText: String {
        switch self {
        case .none: return "none"
        case .move: return "move"
        case .resize(let edges):
            let named: [(Edges, String)] = [(.left, "left"), (.right, "right"), (.top, "top"), (.bottom, "bottom")]
            return (["resize"] + named.filter { edges.contains($0.0) }.map(\.1)).joined(separator: " ")
        }
    }
}
