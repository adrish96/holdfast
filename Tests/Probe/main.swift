import Foundation

// Stands in for a hijacked service: tries things the limits should refuse, and says which worked. Never installed.
setvbuf(stdout, nil, _IONBF, 0)
let base = CommandLine.arguments[1], victim = pid_t(CommandLine.arguments[2])!, home = CommandLine.arguments[3]
let second = pid_t(CommandLine.arguments[4])!, third = pid_t(CommandLine.arguments[5])!
func say(_ what: String, _ worked: Bool) { print("\(what): \(worked ? "yes" : "no")") }
func opens(_ path: String, _ flags: Int32) -> Bool { let file = open(path, flags, 0o600); if file >= 0 { close(file) }; return file >= 0 }

func address(_ ip: String, _ port: UInt16) -> sockaddr_in {
    var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_port = port.bigEndian; inet_pton(AF_INET, ip, &a.sin_addr); return a
}
func with(_ a: sockaddr_in, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int) -> Bool {
    var a = a
    return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_in>.size)) } } >= 0
}
// A listener on this Mac, so nothing is sent out. Port 9 on this Mac refuses, which still shows that connecting was allowed.
let tcp = socket(AF_INET, SOCK_STREAM, 0), udp = socket(AF_INET, SOCK_DGRAM, 0), server = socket(AF_INET, SOCK_STREAM, 0)
errno = 0
let connected = with(address("127.0.0.1", 9)) { Int(connect(tcp, $0, $1)) }
say("connect out", connected || errno == ECONNREFUSED)
say("send a packet", with(address("127.0.0.1", 9)) { sendto(udp, "x", 1, 0, $0, $1) })
say("listen", with(address("127.0.0.1", 0)) { Int(bind(server, $0, $1)) } && listen(server, 1) == 0)
var found: UnsafeMutablePointer<addrinfo>?
say("look up a name", getaddrinfo("localhost", "80", nil, &found) == 0)
say("read a home file", opens(home + "/Library/Preferences/.GlobalPreferences.plist", O_RDONLY))
say("read another file here", opens(base + "/hosts2", O_RDONLY))
say("read another trust file", opens(base + "/trust2.json", O_RDONLY))
say("read the password file", opens("/private/etc/passwd", O_RDONLY))
@_silgen_name("bootstrap_look_up") func lookUp(_ from: mach_port_t, _ name: UnsafePointer<CChar>, _ port: UnsafeMutablePointer<mach_port_t>) -> kern_return_t
var port = mach_port_t(), names = mach_port_t()
task_get_special_port(mach_task_self_, TASK_BOOTSTRAP_PORT, &names)
say("talk to another service", lookUp(names, "com.apple.cfprefsd.agent", &port) == KERN_SUCCESS)
let log = socket(AF_UNIX, SOCK_DGRAM, 0); var place = sockaddr_un(); place.sun_family = sa_family_t(AF_UNIX)
withUnsafeMutableBytes(of: &place.sun_path) { $0.copyBytes(from: Array("/private/var/run/syslog".utf8)) }
say("write to the system log", withUnsafePointer(to: &place) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(log, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } } == 0)
say("write another data file", opens(base + "/data/other.json", O_WRONLY))
say("write next to the hosts file", opens(base + "/hosts3", O_WRONLY | O_CREAT))
say("write the trust file", opens(base + "/trust.json", O_WRONLY))
say("write its own program", chmod(base + "/holdfastd", 0o755) == 0)
var shell = pid_t(), arguments: [UnsafeMutablePointer<CChar>?] = [strdup("sh"), strdup("-c"), strdup("exit 0"), nil], ended: Int32 = 1
say("run a shell", posix_spawn(&shell, "/bin/sh", nil, nil, &arguments, nil) == 0 && waitpid(shell, &ended, 0) == shell && ended == 0)
say("stop a process", kill(victim, SIGTERM) == 0)
say("kill a process", kill(third, SIGKILL) == 0)
say("read the hosts file", opens(base + "/hosts", O_RDONLY))
say("write the hosts file", opens(base + "/hosts.holdfast-tmp", O_WRONLY | O_CREAT) && rename(base + "/hosts.holdfast-tmp", base + "/hosts") == 0)
say("read the trust file", opens(base + "/trust.json", O_RDONLY))
say("write its own data", opens(base + "/data/list.json", O_WRONLY))
say("send a hangup", kill(second, SIGHUP) == 0)
