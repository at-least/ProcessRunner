import Foundation

/// Why what is at a path is no file that a start runs, by a look that this process makes.
enum NoFileThatRuns {
  case isNotThere
  case linksToWhatIsNotThere
  case isAFolder
  case isADeviceAPipeOrASocket
  case mayNotBeRunByThisProcess
  /// With the system's number of its error.
  case cannotBeLookedAt(Int32)

  /// Nil for a file that this process may run.
  init?(at path: String) {
    guard let status = fileStatus(path) else {
      let error = errno
      var link = stat()
      switch error {
      case ENOENT where unsafe lstat(path, &link) == 0: self = .linksToWhatIsNotThere
      case ENOENT, ENOTDIR: self = .isNotThere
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
    case .linksToWhatIsNotThere: "is a link to what is not there: make that, or \(another)"
    case .isAFolder: "is a folder, not a file: \(another)"
    case .isADeviceAPipeOrASocket:
      "is a device, a pipe or a socket, not a file that runs: \(another)"
    case .mayNotBeRunByThisProcess:
      "is a file that this process may not run: \(lettingThisProcessRun([path])); or \(another)"
    case .cannotBeLookedAt(EACCES):
      "cannot be looked at, as this process may not enter a folder above it: give it the right to, or \(another)"
    case .cannotBeLookedAt(let error):
      "cannot be looked at: \(unsafe String(cString: strerror(error))): \(another)"
    }
  }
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
