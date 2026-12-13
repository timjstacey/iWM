import Foundation
import IWMCore

// Test-only replay of the 05 recordings: maps TSV rows to `(time, WindowEvent)` as in the phase 09
// plan's table. Times are seconds (the TSV has milliseconds).

struct FixtureRow {
    let time: Double
    let source: String
    let kind: String
    let pid: Int32
    let wid: UInt32
    let detail: String
}

struct TimedEvent {
    let time: Double
    let event: WindowEvent
}

private struct FixtureError: Error { let message: String }

func loadFixture(_ name: String) throws -> [FixtureRow] {
    guard let url = Bundle.module.url(forResource: name, withExtension: "tsv", subdirectory: "Fixtures") else {
        throw FixtureError(message: "missing fixture \(name)")
    }
    let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").dropFirst()
    return try lines.map { try parseRow(String($0)) }
}

private func parseRow(_ line: String) throws -> FixtureRow {
    let f = line.split(separator: "\t", maxSplits: 5, omittingEmptySubsequences: false).map(String.init)
    guard f.count == 6, let ms = Double(f[0]), let pid = Int32(f[3]), let wid = UInt32(f[4]) else {
        throw FixtureError(message: "bad row: \(line)")
    }
    return FixtureRow(time: ms / 1000, source: f[1], kind: f[2], pid: pid, wid: wid, detail: f[5])
}

/// Maps the rows, in time order, to events. `displayOfSpace` resolves the display of a 1329 row.
func replay(_ rows: [FixtureRow], displayOfSpace: [UInt64: String] = [:]) -> [TimedEvent] {
    var pids: [UInt32: Int32] = [:]
    for row in rows where row.wid != 0 && row.pid != 0 { pids[row.wid] = row.pid }
    let mapped = rows.enumerated().compactMap { index, row in
        event(for: row, pids: pids, displayOfSpace: displayOfSpace).map { (row.time, index, $0) }
    }
    return mapped.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map { TimedEvent(time: $0.0, event: $0.2) }
}

/// Puts `extra` into the replay at its time (after rows with an equal time).
func merged(_ events: [TimedEvent], with extra: [TimedEvent]) -> [TimedEvent] {
    let all = events + extra
    return all.enumerated().sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }.map(\.element)
}

private func event(for row: FixtureRow, pids: [UInt32: Int32], displayOfSpace: [UInt64: String]) -> WindowEvent? {
    let wid = WindowID(row.wid)
    switch row.source {
    case "ax": return axEvent(row, wid: wid)
    case "axinfo": return row.wid == 0 ? nil : described(row, wid: wid)
    case "slsc": return skyLightEvent(row, wid: wid, pids: pids, displayOfSpace: displayOfSpace)
    case "cgdisp": return row.detail.contains("flags=begin") ? .displayReconfigurationBegan : .displayReconfigurationEnded
    case "nsapp": return row.kind == "screen-params" ? .displayReconfigurationEnded : nil
    case "nsws": return appEvent(row)
    default: return nil
    }
}

private func axEvent(_ row: FixtureRow, wid: WindowID) -> WindowEvent? {
    guard row.wid != 0 else { return nil }
    switch row.kind {
    case "created": return .appeared(wid, pid: row.pid, space: nil)
    case "destroyed": return .gone(wid)
    case "moved": return .moved(wid, frame: nil)
    case "resized": return .resized(wid, frame: nil)
    case "focused", "main": return .focused(wid)
    case "title": return .titleChanged(wid, "")
    case "minimized": return .minimised(wid)
    case "deminimized": return .restored(wid)
    default: return nil
    }
}

private func skyLightEvent(
    _ row: FixtureRow, wid: WindowID, pids: [UInt32: Int32], displayOfSpace: [UInt64: String]
) -> WindowEvent? {
    switch row.kind {
    case "space-win-created": return spaceID(row).map { .joinedSpace(wid, pid: pids[row.wid], space: $0) }
    case "space-win-destroyed": return spaceID(row).map { .leftSpace(wid, space: $0) }
    case "win-closed": return .gone(wid)
    case "win-ordered-out": return .orderedOut(wid)
    case "win-ordered-in": return .orderedIn(wid)
    case "win-moved": return .moved(wid, frame: nil)
    case "win-resized": return .resized(wid, frame: nil)
    case "c1327": return .transitionBegan(UInt32(littleEndian: payload(row), at: 0, count: 4))
    case "c1328": return .transitionEnded(UInt32(littleEndian: payload(row), at: 0, count: 4))
    case "c1329": return activeSpaceEvent(row, displayOfSpace: displayOfSpace)
    case "c1512", "c100", "c101": return .displayReconfigurationBegan
    default: return nil
    }
}

private func activeSpaceEvent(_ row: FixtureRow, displayOfSpace: [UInt64: String]) -> WindowEvent? {
    let bytes = payload(row)
    guard bytes.count >= 9, bytes[8] == 1 else { return nil }   // flag is the byte at 8; 9...11 are padding
    let space = UInt64(littleEndian: bytes, at: 0, count: 8)
    guard let display = displayOfSpace[space] else { return nil }
    return .activeSpaceChanged(display: display, space: space)
}

private func appEvent(_ row: FixtureRow) -> WindowEvent? {
    switch row.kind {
    case "launch": return .appLaunched(pid: row.pid, bundleID: nil, name: row.detail)
    case "terminate": return .appTerminated(pid: row.pid)
    case "activate": return .appActivated(pid: row.pid)
    case "hide": return .appHidden(pid: row.pid)
    case "unhide": return .appShown(pid: row.pid)
    default: return nil
    }
}

/// `space=83` to 83.
private func spaceID(_ row: FixtureRow) -> UInt64? {
    guard row.detail.hasPrefix("space=") else { return nil }
    return UInt64(row.detail.dropFirst("space=".count))
}

/// The hex payload of `len=12 5c00...` as bytes.
private func payload(_ row: FixtureRow) -> [UInt8] {
    guard let hex = row.detail.split(separator: " ").last, row.detail.hasPrefix("len=") else { return [] }
    let digits = Array(hex)
    return stride(from: 0, to: digits.count - 1, by: 2).compactMap { UInt8(String(digits[$0...$0 + 1]), radix: 16) }
}

/// `AXWindow/AXStandardWindow zoom "title"`, `-/- nozoom ""` (`-` is nil).
private func described(_ row: FixtureRow, wid: WindowID) -> WindowEvent? {
    guard let quote = row.detail.firstIndex(of: "\"") else { return nil }
    let head = row.detail[..<quote].split(separator: " ")
    guard head.count == 2 else { return nil }
    let roles = head[0].split(separator: "/", omittingEmptySubsequences: false).map(String.init)
    guard roles.count == 2 else { return nil }
    let title = String(row.detail[row.detail.index(after: quote)...].dropLast())
    let facts = WindowFacts(
        role: roles[0] == "-" ? nil : roles[0], subrole: roles[1] == "-" ? nil : roles[1],
        hasZoomButton: head[1] == "zoom", title: title)
    return .described(wid, facts)
}

private extension FixedWidthInteger {
    /// Little-endian integer from `count` bytes at `offset`.
    init(littleEndian bytes: [UInt8], at offset: Int, count: Int) {
        self = 0
        guard bytes.count >= offset + count else { return }
        for i in 0..<count { self |= Self(bytes[offset + i]) << (8 * i) }
    }
}
