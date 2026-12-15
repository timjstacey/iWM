import AppKit
import ApplicationServices

setvbuf(stdout, nil, _IOLBF, 0)
LogFile.startIfDetached()

let arguments = CommandLine.arguments.dropFirst()
if arguments.contains("--print-trust") {
    print("axTrusted=\(AXIsProcessTrusted())")
    exit(0)
}

// SIGTERM quits through NSApp.terminate, so applicationWillTerminate runs.
signal(SIGTERM, SIG_IGN)
let terminateSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
terminateSource.setEventHandler {
    log("SIGTERM: quitting")
    NSApp.terminate(nil)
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
