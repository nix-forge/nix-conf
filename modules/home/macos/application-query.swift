import AppKit

struct RunningBundle: Encodable {
  let pid: pid_t
  let path: String
}

struct BundleInventory: Encodable {
  let available: [String]
  var running: [RunningBundle] = []
}

let workspace = NSWorkspace.shared
var inventory: [String: BundleInventory] = [:]
for identifier in CommandLine.arguments.dropFirst() {
  let urls = workspace.urlsForApplications(withBundleIdentifier: identifier)
  inventory[identifier] = BundleInventory(available: urls.map(\.path))
}

for application in workspace.runningApplications {
  if let identifier = application.bundleIdentifier, let url = application.bundleURL {
    inventory[identifier]?.running.append(
      RunningBundle(pid: application.processIdentifier, path: url.path))
  }
}

let output = try JSONEncoder().encode(inventory)
try FileHandle.standardOutput.write(contentsOf: output)
