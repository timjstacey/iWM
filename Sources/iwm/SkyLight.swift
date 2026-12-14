import Foundation
import IWMCore

/// One decoded SkyLight connection notification. Offsets and codes are in docs/research/window-events.md.
enum SkyLightSignal {
    case windowClosed(UInt32)                // 804
    case windowCrossedDisplay(UInt32)        // 805
    case windowMoved(UInt32)                 // 806
    case windowResized(UInt32)               // 807
    case windowReordered(UInt32)             // 808
    case windowOrderedIn(UInt32)             // 815
    case windowOrderedOut(UInt32)            // 816
    case joinedSpace(wid: UInt32, space: UInt64)  // 1325
    case leftSpace(wid: UInt32, space: UInt64)    // 1326
    case transitionBegan(UInt32)             // 1327
    case transitionEnded(UInt32)             // 1328
    case spaceBecameActive(UInt64)           // 1329 with flag 1
    case displayReconfigurationBegan         // 1512, 100, 101

    /// Every code the Tracker listens for.
    static let codes: [UInt32] = [804, 805, 806, 807, 808, 815, 816, 1325, 1326, 1327, 1328, 1329, 1512, 100, 101]

    /// Nil for a code or a payload this decoder does not use (a short payload, a 1329 without the flag).
    init?(type: UInt32, data: UnsafeMutableRawPointer?, length: UInt32) {
        let payload = Payload(data: data, length: Int(length))
        switch type {
        case 804: self = .windowClosed(payload.u32(at: 0) ?? 0)
        case 805: self = .windowCrossedDisplay(payload.u32(at: 0) ?? 0)
        case 806: self = .windowMoved(payload.u32(at: 0) ?? 0)
        case 807: self = .windowResized(payload.u32(at: 0) ?? 0)
        case 808: self = .windowReordered(payload.u32(at: 0) ?? 0)
        case 815: self = .windowOrderedIn(payload.u32(at: 0) ?? 0)
        case 816: self = .windowOrderedOut(payload.u32(at: 0) ?? 0)
        case 1325, 1326:
            guard let space = payload.u64(at: 0), let wid = payload.u32(at: 8) else { return nil }
            self = type == 1325 ? .joinedSpace(wid: wid, space: space) : .leftSpace(wid: wid, space: space)
        case 1327, 1328:
            guard let id = payload.u32(at: 0) else { return nil }
            self = type == 1327 ? .transitionBegan(id) : .transitionEnded(id)
        case 1329:
            // The flag is one byte at 8; bytes 9...11 are padding.
            guard let space = payload.u64(at: 0), payload.u8(at: 8) == 1 else { return nil }
            self = .spaceBecameActive(space)
        case 1512, 100, 101: self = .displayReconfigurationBegan
        default: return nil
        }
    }
}

/// Little-endian reads from a notification payload, bounds-checked against its length.
private struct Payload {
    let data: UnsafeMutableRawPointer?
    let length: Int

    func u8(at offset: Int) -> UInt8? { read(at: offset) }
    func u32(at offset: Int) -> UInt32? { read(at: offset).map(UInt32.init(littleEndian:)) }
    func u64(at offset: Int) -> UInt64? { read(at: offset).map(UInt64.init(littleEndian:)) }

    private func read<T>(at offset: Int) -> T? {
        guard let data, length >= offset + MemoryLayout<T>.size else { return nil }
        return data.loadUnaligned(fromByteOffset: offset, as: T.self)
    }
}

/// The result of looking up the private SkyLight functions.
enum SkyLightLoad {
    case loaded(SkyLight)
    case missing([String])
}

/// The SkyLight functions iWM uses, looked up with dlsym. Declarations follow research/05-events.
struct SkyLight: Sendable {
    typealias NotifyProc = @convention(c) (UInt32, UnsafeMutableRawPointer?, UInt32, UnsafeMutableRawPointer?, Int32) -> Void

    private typealias MainConnection = @convention(c) () -> Int32
    private typealias RegisterNotify = @convention(c) (Int32, NotifyProc, UInt32, UnsafeMutableRawPointer?) -> Int32
    private typealias RequestNotifications = @convention(c) (Int32, UnsafePointer<UInt32>?, Int32) -> Int32
    private typealias CopyDisplaySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private typealias CopySpacesForWindows = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias GetWindowBounds = @convention(c) (Int32, UInt32, UnsafeMutablePointer<CGRect>) -> Int32

    /// The functions that read a window's corner radius (research/15-borders); all or none.
    private struct RadiusReader {
        typealias QueryWindows = @convention(c) (Int32, CFArray, UInt32) -> Unmanaged<CFTypeRef>?
        typealias CopyWindows = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
        typealias Advance = @convention(c) (CFTypeRef) -> Bool
        typealias GetWindowID = @convention(c) (CFTypeRef) -> UInt32
        typealias GetRadii = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?

        let query: QueryWindows
        let copyWindows: CopyWindows
        let advance: Advance
        let windowID: GetWindowID
        let radii: GetRadii
    }

    private static let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
    private static let names = [
        "SLSMainConnectionID", "SLSRegisterConnectionNotifyProc", "SLSRequestNotificationsForWindows",
        "SLSCopySpacesForWindows", "SLSCopyManagedDisplaySpaces",
    ]
    /// Mask for every Space of a window (as in 05).
    private static let allSpaces: Int32 = 7
    private static let fullScreenType = 4

    private let connection: Int32
    private let registerNotify: RegisterNotify
    private let requestNotifications: RequestNotifications
    private let copyDisplaySpaces: CopyDisplaySpaces
    private let copySpacesForWindows: CopySpacesForWindows
    /// Optional: a missing symbol leaves the borders to their fallbacks, never SkyLight `.missing`.
    private let getWindowBounds: GetWindowBounds?
    private let radiusReader: RadiusReader?

    static func load() -> SkyLightLoad {
        guard let handle = dlopen(path, RTLD_NOW) else { return .missing(names) }
        var missing: [String] = []
        func find<T>(_ name: String, as type: T.Type) -> T? {
            guard let symbol = dlsym(handle, name) else {
                missing.append(name)
                return nil
            }
            return unsafeBitCast(symbol, to: type)
        }
        let main = find("SLSMainConnectionID", as: MainConnection.self)
        let register = find("SLSRegisterConnectionNotifyProc", as: RegisterNotify.self)
        let request = find("SLSRequestNotificationsForWindows", as: RequestNotifications.self)
        let spaces = find("SLSCopySpacesForWindows", as: CopySpacesForWindows.self)
        let displays = find("SLSCopyManagedDisplaySpaces", as: CopyDisplaySpaces.self)
        guard let main, let register, let request, let spaces, let displays else { return .missing(missing) }
        return .loaded(SkyLight(
            connection: main(), registerNotify: register, requestNotifications: request,
            copyDisplaySpaces: displays, copySpacesForWindows: spaces,
            getWindowBounds: optional(handle, "SLSGetWindowBounds", as: GetWindowBounds.self),
            radiusReader: radiusReader(handle)))
    }

    private static func optional<T>(_ handle: UnsafeMutableRawPointer, _ name: String, as type: T.Type) -> T? {
        dlsym(handle, name).map { unsafeBitCast($0, to: type) }
    }

    private static func radiusReader(_ handle: UnsafeMutableRawPointer) -> RadiusReader? {
        guard let query = optional(handle, "SLSWindowQueryWindows", as: RadiusReader.QueryWindows.self),
            let copyWindows = optional(handle, "SLSWindowQueryResultCopyWindows", as: RadiusReader.CopyWindows.self),
            let advance = optional(handle, "SLSWindowIteratorAdvance", as: RadiusReader.Advance.self),
            let windowID = optional(handle, "SLSWindowIteratorGetWindowID", as: RadiusReader.GetWindowID.self),
            let radii = optional(handle, "SLSWindowIteratorGetResolvedCornerRadii", as: RadiusReader.GetRadii.self)
        else { return nil }
        return RadiusReader(query: query, copyWindows: copyWindows, advance: advance, windowID: windowID, radii: radii)
    }

    /// Registers `proc` for one code on the connection channel. False when SkyLight refuses.
    func register(_ code: UInt32, proc: NotifyProc) -> Bool {
        registerNotify(connection, proc, code, nil) == 0
    }

    /// Subscribes to per-window notifications (806, 807, …) for exactly these windows.
    func subscribe(to wids: [UInt32]) {
        _ = wids.withUnsafeBufferPointer { requestNotifications(connection, $0.baseAddress, Int32($0.count)) }
    }

    /// The window's Spaces, in the order SkyLight returns them.
    func spaces(of wid: UInt32) -> [UInt64] {
        let numbers = [NSNumber(value: wid)] as CFArray
        guard let result = copySpacesForWindows(connection, Self.allSpaces, numbers)?.takeRetainedValue() as? [NSNumber]
        else { return [] }
        return result.map(\.uint64Value)
    }

    /// The window's frame in top-left global coordinates; nil when the read or the symbol is missing.
    func bounds(of wid: UInt32) -> CGRect? {
        guard let getWindowBounds else { return nil }
        var rect = CGRect.zero
        return getWindowBounds(connection, wid, &rect) == 0 ? rect : nil
    }

    /// The window's first resolved corner radius; nil when the read or a symbol is missing. The
    /// results are "Get" functions that JankyBorders releases, so they are taken retained.
    func cornerRadius(of wid: UInt32) -> CGFloat? {
        guard let reader = radiusReader,
            let query = reader.query(connection, [wid] as CFArray, 0)?.takeRetainedValue(),
            let iterator = reader.copyWindows(query)?.takeRetainedValue(),
            reader.advance(iterator), reader.windowID(iterator) == wid,
            let radii = reader.radii(iterator)?.takeRetainedValue() as? [NSNumber], let first = radii.first
        else { return nil }
        return CGFloat(first.doubleValue)
    }

    /// Every display's Spaces; nil when the read fails.
    func topology() -> [DisplaySpaces]? {
        guard let result = copyDisplaySpaces(connection)?.takeRetainedValue() as? [[String: Any]] else { return nil }
        return result.compactMap(Self.displaySpaces)
    }

    private static func displaySpaces(_ entry: [String: Any]) -> DisplaySpaces? {
        guard let display = entry["Display Identifier"] as? String,
            let current = spaceID(entry["Current Space"] as? [String: Any])
        else { return nil }
        let spaces = (entry["Spaces"] as? [[String: Any]] ?? []).filter { spaceID($0) != nil }
        let fullScreen = spaces.filter { ($0["type"] as? NSNumber)?.intValue == fullScreenType }
        return DisplaySpaces(
            display: display, current: current, spaces: spaces.compactMap(spaceID),
            fullScreen: Set(fullScreen.compactMap(spaceID)))
    }

    private static func spaceID(_ space: [String: Any]?) -> UInt64? {
        (space?["id64"] as? NSNumber)?.uint64Value
    }
}
