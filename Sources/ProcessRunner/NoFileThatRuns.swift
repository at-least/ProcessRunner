import Foundation

/// Why what is at a path is no file that a start runs, by a look that this process makes.
enum NoFileThatRuns {
  case isNotThere
  case hasAFileInThePlaceOfAFolder
  case linksToWhatIsNotThere
  case isAFolder
  case isADeviceAPipeOrASocket
  case mayNotBeRunByThisProcess
  /// With the first folder that this process may not enter on the way there, as this process reads its path.
  case isBehindAClosedFolder(String)
  /// With the system's number of its error.
  case cannotBeLookedAt(Int32)

  /// Nil for a file that this process may run.
  init?(at path: String) {
    guard let status = fileStatus(path) else {
      let error = errno
      var link = stat()
      switch error {
      case ENOENT where unsafe lstat(path, &link) == 0,
        ENOTDIR where unsafe lstat(path, &link) == 0:
        self = .linksToWhatIsNotThere
      case ENOENT: self = .isNotThere
      case ENOTDIR: self = .hasAFileInThePlaceOfAFolder
      case EACCES:
        // none is found where the folder was opened since
        self =
          firstClosedFolder(on: path).map { .isBehindAClosedFolder($0) } ?? .cannotBeLookedAt(error)
      default: self = .cannotBeLookedAt(error)
      }
      return
    }
    switch status.st_mode & S_IFMT {
    case S_IFREG where FileManager.default.isExecutableFile(atPath: path): return nil
    case S_IFREG: self = .mayNotBeRunByThisProcess
    case S_IFDIR: self = .isAFolder
    default: self = .isADeviceAPipeOrASocket
    }
  }

  /// Behind the name of the file. `path` is as `fromTheRoot` gives it, and `another` says what to give in its place.
  func said(of path: String, orGive another: String) -> String {
    switch self {
    case .isNotThere: "is not there: \(another)"
    case .hasAFileInThePlaceOfAFolder:
      "cannot be there, as a file stands where that path has a folder: \(another)"
    case .linksToWhatIsNotThere: "is a link to what is not there: make that, or \(another)"
    case .isAFolder: "is a folder, not a file: \(another)"
    case .isADeviceAPipeOrASocket:
      "is a device, a pipe or a socket, not a file that runs: \(another)"
    case .mayNotBeRunByThisProcess:
      "is a file that this process may not run: \(lettingThisProcessRun([path])); or \(another)"
    case .isBehindAClosedFolder(let folder):
      "cannot be looked at, as \(whoMayEnter(folder)), or \(another)"
    case .cannotBeLookedAt(let error):
      "cannot be looked at: \(unsafe String(cString: strerror(error))): \(another)"
    }
  }

  /// Whether `said(of:orGive:)` gives a command that names the path, or a folder of it, which is run where that is read.
  var isSaidWithACommand: Bool {
    switch self {
    case .mayNotBeRunByThisProcess, .isBehindAClosedFolder: true
    case .isNotThere, .hasAFileInThePlaceOfAFolder, .linksToWhatIsNotThere, .isAFolder,
      .isADeviceAPipeOrASocket, .cannotBeLookedAt:
      false
    }
  }
}

private func whoMayEnter(_ folder: String) -> String {
  let folder = fromTheRoot(folder)
  return
    "this process may not enter \(folder): give it the right to (ls -ld \(quotedForAShell(folder)) shows who has it)"
}

/// The files are regular ones that this process may not run. Which of the causes it is of is not looked at: a file on such a disk
/// may lack the right too.
///
/// By a+x, as +x alone gives the right to those alone whom the umask of the shell leaves it to.
func lettingThisProcessRun(_ files: [String]) -> String {
  let (it, its) = files.count == 1 ? ("it", "its") : ("them", "their")
  return
    "chmod a+x \(files.map(quotedForAShell).joined(separator: " ")), run as \(its) owner or as root, lets this process run \(it), "
    + "unless \(its) disk is mounted to run nothing (noexec) or another rule of the system's refuses \(it), as an access list or one "
    + "of SELinux"
}
