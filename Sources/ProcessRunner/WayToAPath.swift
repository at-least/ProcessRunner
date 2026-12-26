import Foundation

/// A path as the system goes along it, folder by folder, for a refusal that names where that way ends. Each place is one of the names
/// between its slashes.
struct WayToAPath {
  /// The system follows no more links on one way.
  static let mostLinks = 40

  private let root: String
  private let names: [String]
  /// By which a path names a folder, whatever is there. It is no name, so none of the places tells it.
  private let endsInASlash: Bool

  init(_ path: String) {
    root = path.bytesBegin(with: "/") ? "/" : ""
    names = path.parts(betweenBytesOf: "/").filter { !$0.isEmpty }
    endsInASlash = path.bytesEnd(with: "/")
  }

  var places: Range<Int> { names.indices }

  func path(upTo place: Int) -> String { root + names[...place].joined(separator: "/") }

  /// The whole path with what the link there names in its place, which ends in a "/" where the path does. Nil where no link is.
  func following(theLinkAt place: Int) -> String? {
    guard
      let named = try? FileManager.default.destinationOfSymbolicLink(atPath: path(upTo: place))
    else { return nil }
    let itsFolder = root + names[..<place].joined(separator: "/")
    let followed =
      ([asReadHere(named, in: itsFolder.isEmpty ? nil : itsFolder)] + names[(place + 1)...])
      .joined(separator: "/")
    return endsInASlash && !followed.bytesEnd(with: "/") ? followed + "/" : followed
  }
}

/// The first folder on the way to the path that this process may not enter, as this process reads it. Where a link leads through one, it
/// is that of what the link names, as ls -ld shows the link alone. Where a path that is not from the root cannot be read at its first name
/// already, it is the folder that this process runs in. Nil where none is found, as each may be entered by now, and where it is that last
/// one and the system gives no path of it, which `isReadInAClosedFolderWithNoPath` tells.
func firstClosedFolder(on path: String) -> String? {
  var path = path
  for _ in 0..<WayToAPath.mostLinks {
    let way = WayToAPath(path)
    let closed = way.places.first { place in
      let upToIt = way.path(upTo: place)
      // a link through a closed folder
      if fileStatus(upToIt) == nil { return true }
      // what is looked for, and no folder to be entered
      if place == way.places.last { return false }
      return unsafe access(upToIt, X_OK) != 0
    }
    guard let closed else { return nil }
    guard let followed = way.following(theLinkAt: closed) else {
      let folder = way.path(upTo: closed)
      if fileStatus(folder) != nil { return folder }
      if errno != EACCES || closed != way.places.first || path.bytesBegin(with: "/") { return nil }
      let here = FileManager.default.currentDirectoryPath
      return here.isEmpty ? nil : here
    }
    path = followed
  }
  return nil
}
