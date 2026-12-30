// R006: compare the continuous clock with real time across sleep.
// usage: clock start FILE | clock check FILE | clock boot
import Foundation
func secs(_ t: UInt64) -> Double {
    var tb = mach_timebase_info_data_t(); mach_timebase_info(&tb)
    return Double(t) * Double(tb.numer) / Double(tb.denom) / 1e9
}
func now() -> [Double] { [Date().timeIntervalSince1970, secs(mach_continuous_time()), secs(mach_absolute_time())] }
let a = CommandLine.arguments
switch a.count > 1 ? a[1] : "" {
case "start":
    try! JSONEncoder().encode(now()).write(to: URL(fileURLWithPath: a[2])); print("started", Date())
case "check":
    let s = try! JSONDecoder().decode([Double].self, from: Data(contentsOf: URL(fileURLWithPath: a[2]))), n = now()
    let wall = n[0]-s[0], cont = n[1]-s[1], awake = n[2]-s[2]
    print(String(format: "real %.3f s | continuous %.3f s | awake-only %.3f s | asleep %.1f s | continuous error %.3f s", wall, cont, awake, cont-awake, cont-wall))
case "boot":
    // utmpx holds the wall time written at boot, independent of the kernel's later estimate.
    setutxent(); var boot = 0.0
    while let u = getutxent() { if u.pointee.ut_type == Int16(BOOT_TIME) { boot = max(boot, Double(u.pointee.ut_tv.tv_sec)) } }
    let n = now()
    print(String(format: "since boot record: real %.0f s | continuous %.0f s | awake-only %.0f s | error %.1f s", n[0]-boot, n[1], n[2], n[1]-(n[0]-boot)))
default: print("usage: clock start FILE | check FILE | boot"); exit(2)
}
