// Event-only reconciliation. Subscribe before the initial disk/process snapshot.
import AppKit
import CoreServices
import Foundation

let arguments = CommandLine.arguments
if arguments.count < 4 { exit(64) }
let directory = URL(fileURLWithPath: arguments[1]).standardizedFileURL.path
let protectedIDs = Set(try JSONDecoder().decode([String].self, from: Data(arguments[2].utf8)))
let executable = arguments[3]
let helperArguments = Array(arguments.dropFirst(4))
var pending: DispatchWorkItem?
var running = false
var dirty = false

@MainActor func startHelper() {
  if running {
    dirty = true
    return
  }
  running = true
  let process = Process()
  process.executableURL = URL(fileURLWithPath: executable)
  process.arguments = helperArguments
  process.terminationHandler = { @Sendable _ in
    DispatchQueue.main.async {
      running = false
      if dirty {
        dirty = false
        reconcile()
      }
    }
  }
  do { try process.run() } catch {
    running = false
    fputs("Application lifecycle helper failed: \(error)\n", stderr)
    exit(1)  // launchd owns bounded restarts.
  }
}

@MainActor func reconcile() {
  pending?.cancel()
  let task = DispatchWorkItem { startHelper() }
  pending = task
  DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(500), execute: task)
}

@MainActor func isManagedPath(_ path: String) -> Bool {
  let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
  return normalized == directory || normalized.hasPrefix(directory + "/")
}

let workspace = NSWorkspace.shared
@MainActor func managedProcesses() -> Set<pid_t> {
  Set(
    workspace.runningApplications.compactMap { app in
      let inManagedDirectory = app.bundleURL.map { isManagedPath($0.path) } ?? false
      // A competing copy of a protected app can launch outside our directory.
      let protectedIdentity = app.bundleIdentifier.map(protectedIDs.contains) ?? false
      return inManagedDirectory || protectedIdentity ? app.processIdentifier : nil
    })
}

var observedProcesses = Set<pid_t>()
let observation = workspace.observe(\.runningApplications, options: [.new]) { @Sendable _, _ in
  DispatchQueue.main.async {
    let current = managedProcesses()
    if current != observedProcesses {
      observedProcesses = current
      reconcile()
    }
  }
}
observedProcesses = managedProcesses()
let wake = workspace.notificationCenter.addObserver(
  forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
) { @Sendable _ in MainActor.assumeIsolated { reconcile() } }
let callback: FSEventStreamCallback = { _, _, count, paths, flags, _ in
  let entries = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
  let rescan = FSEventStreamEventFlags(
    kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)
  // The stream is scheduled on the main queue below.
  MainActor.assumeIsolated {
    for index in 0..<count {
      if flags[index] & rescan != 0 || isManagedPath(String(cString: entries[index])) {
        reconcile()
        return
      }
    }
  }
}
// Watch the stable parent, so replacing the managed app directory is observed.
guard
  let stream = FSEventStreamCreate(
    nil, callback, nil,
    [URL(fileURLWithPath: directory).deletingLastPathComponent().path] as CFArray,
    FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5,
    FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot)
  )
else { exit(1) }
FSEventStreamSetDispatchQueue(stream, .main)
guard FSEventStreamStart(stream) else {
  FSEventStreamInvalidate(stream)
  FSEventStreamRelease(stream)
  exit(1)
}
reconcile()
RunLoop.main.run()
FSEventStreamStop(stream)
FSEventStreamInvalidate(stream)
FSEventStreamRelease(stream)
workspace.notificationCenter.removeObserver(wake)
withExtendedLifetime(observation) {}
