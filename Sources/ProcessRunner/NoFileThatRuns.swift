import Foundation

/// Why what is at a path is no file that a start runs, by a look that this process makes.
enum NoFileThatRuns {
  case isNotThere
  case hasAFileInThePlaceOfAFolder
  /// With the path that the link leads to, by as many more links as there are.
  case linksToWhatIsNotThere(String)
  /// With that path too, on whose way a file stands.
  case linksThroughAFile(String)
  case isAFolder
  case isADeviceAPipeOrASocket
  case mayNotBeRunByThisProcess
  /// With the first folder that this process may not enter on the way there, as this process reads its path.
  case isBehindAClosedFolder(String)
  /// As `isReadInAClosedFolderWithNoPath` tells.
  case isInAClosedFolderWithNoPath
  /// With the system's number of its error.
  case cannotBeLookedAt(Int32)

  /// Nil for a file that this process may run.
  init?(at path: String) {
    guard let status = fileStatus(path) else {
      let error = errno
      var link = stat()
      switch error {
      case ENOENT where unsafe lstat(path, &link) == 0:
        self = .linksToWhatIsNotThere(withWhatItsLinksName(path))
      case ENOTDIR where unsafe lstat(path, &link) == 0:
        self = .linksThroughAFile(withWhatItsLinksName(path))
      case ENOENT: self = .isNotThere
      case ENOTDIR: self = .hasAFileInThePlaceOfAFolder
      case EACCES where isReadInAClosedFolderWithNoPath(path): self = .isInAClosedFolderWithNoPath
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
    case .linksToWhatIsNotThere(let named): "\(isALink(toNothingAt: named)), or \(another)"
    case .linksThroughAFile(let named): "\(isALink(throughAFileTo: named)), or \(another)"
    case .isAFolder: "is a folder, not a file: \(another)"
    case .isADeviceAPipeOrASocket:
      "is a device, a pipe or a socket, not a file that runs: \(another)"
    case .mayNotBeRunByThisProcess:
      "is a file that this process may not run: \(lettingThisProcessRun([path])); or \(another)"
    case .isBehindAClosedFolder(let folder):
      "cannot be looked at, as \(mayNotEnter(folder)), or \(another)"
    // another path that is read in that folder would be refused as well
    case .isInAClosedFolderWithNoPath:
      "cannot be looked at, as \(mayNotEnterItsOwnFolderWithTheMends("or give the path from the root of a file that this process may run"))"
    case .cannotBeLookedAt(let error):
      "cannot be looked at: \(unsafe String(cString: strerror(error))): \(another)"
    }
  }

  /// Of a file for which a folder of the PATH was looked through: what hindered the look, or what stands there and names nothing. Of a
  /// closed folder no more than that is known, and most hold no such program: who gave this process the right to each would mostly open one
  /// for nothing. Nil where the folder holds no file of the name, and for one without the right to run, of which the refusal tells
  /// otherwise. The words for a folder, a pipe or a device of the name are left out, as nobody meant that as the program.
  func saidOnThePath(of path: String) -> String? {
    switch self {
    case .linksToWhatIsNotThere(let named): "\(path) \(isALink(toNothingAt: named))"
    case .linksThroughAFile(let named): "\(path) \(isALink(throughAFileTo: named))"
    case .isBehindAClosedFolder(let folder):
      "Whether the program is at \(path) is not known, as this process may not enter \(fromTheRoot(folder)) (ls -ld "
        + "\(quotedForAShell(fromTheRoot(folder))) shows who may): where it is there, give this process the right to enter that folder"
        + whereTheCommandsAreRun(path)
    case .isInAClosedFolderWithNoPath:
      "Whether the program is at \(path) is not known, as \(mayNotEnterItsOwnFolder): where it is there, \(givingTheRightToEnterThat). Or "
        + "\(startingInAnother), or give in the PATH the path from the root of a folder that holds the program"
    // no folder holds a file whose name is too long for the system
    case .cannotBeLookedAt(ENAMETOOLONG): nil
    case .cannotBeLookedAt(let error):
      "\(path) cannot be looked at: \(unsafe String(cString: strerror(error))): see what stands there (ls -ld \(quotedForAShell(path)) shows it)"
        + whereTheCommandsAreRun(path)
    case .isNotThere, .hasAFileInThePlaceOfAFolder, .isAFolder, .isADeviceAPipeOrASocket,
      .mayNotBeRunByThisProcess:
      nil
    }
  }

  /// Whether `said(of:orGive:)` gives a command that names the path, or a folder of it, which is run where that is read.
  var isSaidWithACommand: Bool {
    switch self {
    case .mayNotBeRunByThisProcess, .isBehindAClosedFolder: true
    case .isNotThere, .hasAFileInThePlaceOfAFolder, .linksToWhatIsNotThere, .linksThroughAFile,
      .isAFolder, .isADeviceAPipeOrASocket, .isInAClosedFolderWithNoPath, .cannotBeLookedAt:
      false
    }
  }
}

private func isALink(toNothingAt named: String) -> String {
  "is a link that leads to \(named), which is not there: make that"
}

/// Nothing can be made there as long as the file stands.
private func isALink(throughAFileTo named: String) -> String {
  "is a link that leads to \(named), which cannot be there, as a file stands where that path has a folder: have the link name another file"
}

/// What a refusal says of a path for which `firstClosedFolder` finds that folder, before what to give in the place of the path.
func mayNotEnter(_ folder: String) -> String {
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
