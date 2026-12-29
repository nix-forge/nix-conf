import Foundation
import Network

let arguments = CommandLine.arguments
guard arguments.count == 3, let number = UInt16(arguments[2]),
  let port = NWEndpoint.Port(rawValue: number)
else { exit(64) }
let connection = NWConnection(host: NWEndpoint.Host(arguments[1]), port: port, using: .tcp)

// Every callback is delivered on the main queue, so the state belongs to the main actor.
@MainActor enum Probe {
  static var lastState = "setup"
  static var lastReason = "unknown"
  static var completed = false

  static func finish(_ ok: Bool) {
    if completed { return }
    completed = true
    let result: [String: Any] = ["ok": ok, "state": lastState, "reason": lastReason]
    if let data = try? JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]),
      let output = String(data: data, encoding: .utf8)
    {
      print(output)
    }
    connection.cancel()
    exit(ok ? 0 : 2)
  }
}

connection.stateUpdateHandler = { @Sendable state in
  MainActor.assumeIsolated {
    Probe.lastState = String(describing: state)
    if let path = connection.currentPath {
      Probe.lastReason = String(describing: path.unsatisfiedReason)
    }
    switch state {
    case .ready: Probe.finish(true)
    case .failed: Probe.finish(false)
    default: break
    }
  }
}
connection.start(queue: .main)
DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
  MainActor.assumeIsolated { Probe.finish(false) }
}
// Unlike dispatchMain(), the run loop keeps main-queue callbacks on the main thread.
RunLoop.main.run()
