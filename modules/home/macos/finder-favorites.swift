@preconcurrency import CoreServices
import Foundation

private struct FavoritesError: LocalizedError {
  let errorDescription: String?

  init(_ message: String) {
    errorDescription = message
  }
}

private func report(_ message: String) {
  FileHandle.standardError.write(Data("finder-favorites: \(message)\n".utf8))
}

private func canonicalPath(_ url: URL) -> String {
  url.resolvingSymlinksInPath().path
}

private struct Row {
  let item: LSSharedFileListItem
  /// Nil when the target is gone or its volume is not mounted.
  let url: URL?

  /// Nil also for rows without a file URL, such as AirDrop.
  var path: String? { url.flatMap { $0.isFileURL ? canonicalPath($0) : nil } }
}

/// Makes Finder's Favorites exactly the directories given as arguments, in order.
// Apple deprecated LSSharedFileList without a replacement.
@available(macOS, deprecated: 10.11)
@main
private struct FinderFavorites {
  let list: LSSharedFileList

  static func main() {
    do {
      let wanted = try directories(CommandLine.arguments.dropFirst())
      let name = kLSSharedFileListFavoriteItems.takeUnretainedValue()
      guard let list = LSSharedFileListCreate(nil, name, nil)?.takeRetainedValue() else {
        throw FavoritesError("could not open the Favorites list")
      }
      try FinderFavorites(list: list).apply(wanted)
    } catch {
      report(error.localizedDescription)
      exit(1)
    }
  }

  static func directories(_ arguments: ArraySlice<String>) throws -> [String] {
    var paths: [String] = []
    for argument in arguments {
      let path = canonicalPath(URL(fileURLWithPath: argument))
      var isDirectory: ObjCBool = false
      guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
        isDirectory.boolValue
      else { throw FavoritesError("\(argument) is not an existing directory") }
      guard !paths.contains(path) else {
        throw FavoritesError("\(argument) is listed twice (it resolves to \(path))")
      }
      paths.append(path)
    }
    return paths
  }

  func apply(_ wanted: [String]) throws {
    var kept: Set<String> = []
    for row in try rows() {
      if let path = row.path, wanted.contains(path), kept.insert(path).inserted { continue }
      try remove(row)
    }

    // Without folder access, macOS refuses to insert or move rows such as ~/Documents.
    // So wanted rows are never removed, and the others are placed around a refused one.
    // A refusal matters only if the final order is wrong.
    var refused: [String] = []
    for (index, path) in wanted.enumerated() {
      if try !place(path, after: wanted.prefix(index)) { refused.append(path) }
    }

    guard try rows().map(\.path) == wanted else {
      for path in refused {
        report("could not add or move \(path); macOS may be denying access to it")
      }
      throw FavoritesError("Favorites do not match the requested list after the update")
    }
  }

  /// Puts a directory directly after the last row in `earlier`. Returns false if macOS refuses.
  func place(_ path: String, after earlier: ArraySlice<String>) throws -> Bool {
    let rows = try rows()
    let previous = rows.lastIndex { $0.path.map(earlier.contains) ?? false }
    let position = previous.map { $0 + 1 } ?? 0
    if position < rows.count, rows[position].path == path { return true }

    // Inserting a listed URL moves its row. A row can name the directory through a
    // symlink, so reuse the row's own URL.
    let url = rows.first { $0.path == path }?.url ?? URL(fileURLWithPath: path, isDirectory: true)
    let insert = { (previous: LSSharedFileListItem) in
      LSSharedFileListInsertItemURL(list, previous, nil, nil, url as CFURL, nil, nil) != nil
    }
    // The "before first" constant is the raw pointer 0x1, not an object: retaining it crashes.
    return previous.map { insert(rows[$0].item) }
      ?? kLSSharedFileListItemBeforeFirst._withUnsafeGuaranteedRef(insert)
  }

  func rows() throws -> [Row] {
    guard
      let items = LSSharedFileListCopySnapshot(list, nil)?.takeRetainedValue()
        as? [LSSharedFileListItem]
    else { throw FavoritesError("could not read the Favorites list") }
    let flags = kLSSharedFileListNoUserInteraction | kLSSharedFileListDoNotMountVolumes
    return items.map { item in
      let url = LSSharedFileListItemCopyResolvedURL(item, UInt32(flags), nil)
      return Row(item: item, url: url?.takeRetainedValue() as URL?)
    }
  }

  func remove(_ row: Row) throws {
    let label =
      row.path ?? row.url?.absoluteString
      ?? LSSharedFileListItemCopyDisplayName(row.item).takeRetainedValue() as String
    guard LSSharedFileListItemRemove(list, row.item) == noErr else {
      throw FavoritesError("could not remove \(label)")
    }
    print("removed \(label) from Finder Favorites")
  }
}
