import Foundation
import HoldfastClient
import HoldfastCore

// Calls a test service and prints the answer as JSON, or "no answer". Never installed.
// Usage: Caller <service name> <request> [value]
let arguments = CommandLine.arguments
guard arguments.count >= 3 else { print("ran"); exit(2) }
let client = Client(service: arguments[1]), value = arguments.count > 3 ? arguments[3] : ""

func show(_ answer: Answer?) {
    guard let answer else { print("no answer"); return }
    let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
    print(String(decoding: try! encoder.encode(answer), as: UTF8.self))
}

switch arguments[2] {
case "start": show(client.send(.start(seconds: Int(value)!)))
case "extend": show(client.send(.extend(seconds: Int(value)!)))
case "add": show(client.send(.add(value)))
case "remove": show(client.send(.remove(value)))
case "erase": show(client.send(.erase))
case "status": show(client.send(.status, timeout: 12))
case "undo-start": show(client.send(.undoStart))
case "undo-add": show(client.send(.undoAdd))
case "request-exit": show(client.send(.requestExit))
case "cancel-exit": show(client.send(.cancelExit))
case "confirm-exit": show(client.send(.confirmExit(value)))
case "bad": sendBadMessages()
default: exit(2)
}

/// 1,000 messages that no good caller would send, from a fixed seed.
func sendBadMessages() {
    var state: UInt64 = 9
    func next(_ limit: Int) -> Int { state = state &* 6364136223846793005 &+ 1442695040888963407; return Int(state >> 33) % limit }
    let huge = String(repeating: "a", count: 10_000_000)
    let texts = ["/etc/passwd", "../../../etc/hosts", "$(touch /tmp/holdfast-was-here)", "`touch /tmp/holdfast-was-here`", "a.com\n0.0.0.0 b.com",
                 "a.com\r\nb.com", "\0", "", "; rm x", "*.com", "a.com # holdfast", "# END HOLDFAST", "%s%n%x", "{\"sites\":[]}"]
    let numbers = [0, -1, 59, 43_201, Int.max, Int.min, 1 << 40, -7200]
    for index in 0..<1000 {
        switch index % 5 {
        case 0: _ = client.send(.add(texts[next(texts.count)]), timeout: 3)
        case 1: _ = client.send(.start(seconds: numbers[next(numbers.count)]), timeout: 3)
        case 2: _ = client.send(.extend(seconds: numbers[next(numbers.count)]), timeout: 3)
        case 3 where index % 100 == 3: _ = client.send(.add(huge), timeout: 3); _ = client.send(.confirmExit(huge), timeout: 3)
        case 3 where index % 100 == 13: _ = client.send(.confirmExit(texts[next(texts.count)]), timeout: 3); _ = client.send(.undoAdd, timeout: 3)
        case 3: _ = client.send(.remove(texts[next(texts.count)]), timeout: 3)
        default: sendRaw(next)
        }
    }
    print("sent")
}

/// Messages below the level of the command list: random contents, wrong types and commands that do not exist.
func sendRaw(_ next: (Int) -> Int) {
    let connection = xpc_connection_create_mach_service(arguments[1], nil, 0)
    xpc_connection_set_event_handler(connection) { _ in }
    xpc_connection_resume(connection)
    let message = xpc_dictionary_create(nil, nil, 0)
    let bytes = (0..<next(400)).map { _ in UInt8(next(256)) }
    xpc_dictionary_set_data(message, ["root", "f", "proxynum", "x"][next(4)], bytes, bytes.count)
    xpc_dictionary_set_int64(message, "f", Int64(next(1000)))
    xpc_dictionary_set_string(message, ["replysig", "command", "sel"][next(3)], ["stop", "v24@?0@8", "runShell:", "x"][next(4)])
    xpc_connection_send_message(connection, message)
    xpc_connection_send_barrier(connection) { xpc_connection_cancel(connection) }
}
