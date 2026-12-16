import AppKit
import ApplicationServices
import IWMCore

setvbuf(stdout, nil, _IOLBF, 0)

let arguments = CommandLine.arguments.dropFirst()
if arguments.contains("--print-trust") {
    print("axTrusted=\(AXIsProcessTrusted())")
    exit(0)
}
if arguments.contains("--list-apps") {
    let apps = NSWorkspace.shared.runningApplications.filter { arguments.contains("--all") || $0.activationPolicy == .regular }
    for line in AppList.lines(apps.map { AppListEntry(bundleID: $0.bundleIdentifier, name: $0.localizedName) }) { print(line) }
    exit(0)
}
LogFile.startIfDetached()

// SIGTERM quits through NSApp.terminate, so applicationWillTerminate runs. The source runs off the
// main queue, so a hung main thread still exits: after 5 s exit(0) (iwm_quit in the scripts waits 10 s).
signal(SIGTERM, SIG_IGN)
let signalQueue = DispatchQueue(label: "iwm.sigterm")
let terminateSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: signalQueue)
// @Sendable: without it the closure inherits top-level main-actor isolation and Swift 6 traps
// when it runs on signalQueue.
terminateSource.setEventHandler { @Sendable in
    log("SIGTERM: quitting")
    DispatchQueue.main.async { MainActor.assumeIsolated { NSApp.terminate(nil) } }
    signalQueue.asyncAfter(deadline: .now() + 5) { exit(0) }
}
terminateSource.resume()

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let delegate = AppDelegate(
    hotkeyCheckEnabled: arguments.contains("--hotkey-check"), stateCheckEnabled: arguments.contains("--state-check"),
    tileCheckEnabled: arguments.contains("--tile-check"), displayCheckEnabled: arguments.contains("--display-check"),
    widthCheckEnabled: arguments.contains("--width-check"),
    borderCheckEnabled: arguments.contains("--border-check"), mouseCheckEnabled: arguments.contains("--mouse-check"),
    floatBorderCheckEnabled: arguments.contains("--float-border-check"), spaceCheckEnabled: arguments.contains("--space-check"),
    configCheckEnabled: arguments.contains("--config-check"), configPath: ConfigFile.path(arguments: Array(arguments)))
application.delegate = delegate
application.run()
