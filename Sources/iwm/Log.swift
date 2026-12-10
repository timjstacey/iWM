import Foundation

/// Prints one log line prefixed with the local time as HH:mm:ss.SSS.
func log(_ message: String) {
    var tv = timeval()
    gettimeofday(&tv, nil)
    var seconds = tv.tv_sec
    var parts = tm()
    localtime_r(&seconds, &parts)
    let stamp = String(
        format: "%02d:%02d:%02d.%03d", parts.tm_hour, parts.tm_min, parts.tm_sec, tv.tv_usec / 1000)
    print("\(stamp) \(message)")
}
