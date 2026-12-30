import Darwin
import Foundation

/// The Mac's clocks. Tests replace them.
struct Clock {
    /// The time shown on screen. The user can change it.
    var wall: () -> Double = {
        var now = timeval()
        gettimeofday(&now, nil)
        return Double(now.tv_sec) + Double(now.tv_usec) / 1e6
    }
    /// Keeps counting through sleep, and nobody can change it. Not CLOCK_MONOTONIC, which follows time corrections.
    var continuous: () -> Double = { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }
    /// Different after every restart.
    var boot: () -> String = {
        var text = [UInt8](repeating: 0, count: 64), size = 64
        guard sysctlbyname("kern.bootsessionuuid", &text, &size, nil, 0) == 0 else { return "" }
        return String(decoding: text.prefix { $0 != 0 }, as: UTF8.self)
    }
}

/// Asks macOS's name service to forget old answers. It also watches the hosts file itself, so failing here is harmless.
func clearNameCache() {
    var query: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0], size = 0
    guard sysctl(&query, 3, nil, &size, nil, 0) == 0 else { return }
    var processes = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride + 50)
    size = processes.count * MemoryLayout<kinfo_proc>.stride
    guard sysctl(&query, 3, &processes, &size, nil, 0) == 0 else { return }
    for process in processes.prefix(size / MemoryLayout<kinfo_proc>.stride) where process.kp_eproc.e_ucred.cr_uid == 65 {
        let name = withUnsafeBytes(of: process.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        if name == "mDNSResponder" { kill(process.kp_proc.p_pid, SIGHUP) }
    }
}
