import AppKit
import ApplicationServices
import os

/// What an AX notification says happened to a window.
enum AXKind {
    case created, destroyed, focused, main, moved, resized, title, minimised, restored

    fileprivate static let appNotifications: [String: AXKind] = [
        kAXWindowCreatedNotification: .created, kAXFocusedWindowChangedNotification: .focused,
        kAXMainWindowChangedNotification: .main, kAXWindowMovedNotification: .moved,
        kAXWindowResizedNotification: .resized, kAXTitleChangedNotification: .title,
    ]
    fileprivate static let windowNotifications: [String: AXKind] = [
        kAXUIElementDestroyedNotification: .destroyed, kAXWindowMiniaturizedNotification: .minimised,
        kAXWindowDeminiaturizedNotification: .restored,
    ]
}

/// A raw observation from any source, before the Tracker turns it into `WindowEvent`s.
enum RawSignal {
    case skyLight(SkyLightSignal)
    case ax(AXKind, pid: Int32, element: AXUIElement)
    case appLaunched(NSRunningApplication)
    case appTerminated(pid: Int32)
    case appActivated(pid: Int32)
    case appHidden(pid: Int32)
    case appShown(pid: Int32)
    /// The app's AX observer is installed (first try or a retry); its current windows can be enumerated.
    case observerReady(pid: Int32)
    case activeSpaceDidChange
    case displayBegan
    case displayEnded
}

/// The one instance the C callbacks deliver to.
@MainActor private var sharedObserver: AppObserver?

/// Delivers on the main actor: in place when already on the main thread, else by a hop. The
/// SkyLight and CGDisplay callbacks were never proven to run on the main thread (05 didn't check).
private func deliverOnMain(_ make: @escaping @Sendable @MainActor () -> RawSignal) {
    if Thread.isMainThread {
        MainActor.assumeIsolated { sharedObserver?.deliver(make()) }
    } else {
        DispatchQueue.main.async { MainActor.assumeIsolated { sharedObserver?.deliver(make()) } }
    }
}

private let skyLightProc: SkyLight.NotifyProc = { type, data, length, _, _ in
    guard let signal = SkyLightSignal(type: type, data: data, length: length) else { return }
    if !Thread.isMainThread { offMainOnce() }
    deliverOnMain { .skyLight(signal) }
}

/// Logs once if a SkyLight callback arrives off the main thread (a hand-run finding for 10).
private let offMainSeen = OSAllocatedUnfairLock(initialState: false)
private func offMainOnce() {
    if offMainSeen.withLock({ let seen = $0; $0 = true; return seen }) == false {
        log("skylight callback off the main thread: hopping")
    }
}

private let axProc: AXObserverCallback = { _, element, notification, refcon in
    let pid = Int32(Int(bitPattern: refcon))
    let name = notification as String
    guard let kind = AXKind.appNotifications[name] ?? AXKind.windowNotifications[name] else { return }
    // The observer runs on the main run loop, so the element never leaves the main thread.
    nonisolated(unsafe) let window = element
    MainActor.assumeIsolated { sharedObserver?.deliver(.ax(kind, pid: pid, element: window)) }
}

private let displayProc: CGDisplayReconfigurationCallBack = { _, flags, _ in
    let began = flags.contains(.beginConfigurationFlag)
    deliverOnMain { began ? .displayBegan : .displayEnded }
}

/// Registers every event source and turns each callback into a `RawSignal` on the main actor.
@MainActor final class AppObserver {
    private let skyLight: SkyLight?
    private let handler: (RawSignal) -> Void
    private var observers: [Int32: AXObserver] = [:]
    private var tokens: [NSObjectProtocol] = []

    /// A regular app other than iWM itself.
    static func isManaged(_ app: NSRunningApplication) -> Bool {
        app.activationPolicy == .regular && app.processIdentifier != getpid()
    }

    init(skyLight: SkyLight?, handler: @escaping (RawSignal) -> Void) {
        self.skyLight = skyLight
        self.handler = handler
    }

    func start() {
        sharedObserver = self
        registerSkyLight()
        observeWorkspace()
        observeDisplays()
    }

    /// Adds the app-level AX notifications (retried while the app starts up), then watches its windows.
    func observe(_ app: NSRunningApplication, attempt: Int = 0) {
        let pid = app.processIdentifier
        guard observers[pid] == nil, Self.isManaged(app) else { return }
        let refcon = UnsafeMutableRawPointer(bitPattern: Int(pid))
        var created: AXObserver?
        guard AXObserverCreate(pid, axProc, &created) == .success, let observer = created else {
            return retry(app, attempt: attempt)
        }
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 1.0)
        let added = AXKind.appNotifications.keys.filter {
            AXObserverAddNotification(observer, element, $0 as CFString, refcon) == .success
        }
        guard !added.isEmpty else { return retry(app, attempt: attempt) }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        observers[pid] = observer
        for window in AXWindow.windows(of: pid) { watch(window, pid: pid) }
        deliver(.observerReady(pid: pid))
    }

    func isObserving(pid: Int32) -> Bool { observers[pid] != nil }

    /// Adds the per-window notifications; a no-op until the app's observer exists.
    func watch(_ window: AXUIElement, pid: Int32) {
        guard let observer = observers[pid] else { return }
        let refcon = UnsafeMutableRawPointer(bitPattern: Int(pid))
        for name in AXKind.windowNotifications.keys {
            _ = AXObserverAddNotification(observer, window, name as CFString, refcon)
        }
    }

    func stopObserving(pid: Int32) {
        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    fileprivate func deliver(_ signal: RawSignal) {
        handler(signal)
    }

    private func retry(_ app: NSRunningApplication, attempt: Int) {
        guard attempt < 10 else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            observe(app, attempt: attempt + 1)
        }
    }

    private func registerSkyLight() {
        guard let skyLight else { return }
        let refused = SkyLightSignal.codes.filter { !skyLight.register($0, proc: skyLightProc) }
        if !refused.isEmpty { log("skylight refused codes \(refused)") }
    }

    private func observeWorkspace() {
        let center = NSWorkspace.shared.notificationCenter
        forward(center, NSWorkspace.didLaunchApplicationNotification) { .appLaunched($0) }
        forward(center, NSWorkspace.didTerminateApplicationNotification, onlyManaged: false) {
            .appTerminated(pid: $0.processIdentifier)
        }
        forward(center, NSWorkspace.didActivateApplicationNotification, onlyManaged: false) {
            .appActivated(pid: $0.processIdentifier)
        }
        forward(center, NSWorkspace.didHideApplicationNotification) { .appHidden(pid: $0.processIdentifier) }
        forward(center, NSWorkspace.didUnhideApplicationNotification, onlyManaged: false) {
            .appShown(pid: $0.processIdentifier)
        }
        tokens.append(center.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.deliver(.activeSpaceDidChange) }
        })
    }

    private func forward(
        _ center: NotificationCenter, _ name: Notification.Name, onlyManaged: Bool = true,
        signal: @escaping @MainActor (NSRunningApplication) -> RawSignal
    ) {
        tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated {
                guard !onlyManaged || Self.isManaged(app) else { return }
                self?.deliver(signal(app))
            }
        })
    }

    private func observeDisplays() {
        CGDisplayRegisterReconfigurationCallback(displayProc, nil)
        tokens.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.deliver(.displayEnded) }
        })
    }
}
