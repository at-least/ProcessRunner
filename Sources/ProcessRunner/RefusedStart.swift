import Foundation

/// A start that the system refused: it gives one error for the program, for the files it is given and for the folder it
/// starts in, and does not say which of them it means.
struct RefusedStart {
  let words: [String]
  /// As the system was given it, which reads it in `folder` where it is not from the root.
  let program: String
  let folder: String?
  let steps: [StepOfAStart]
  /// The system's number of its error.
  let error: Int32

  private var start: String {
    "cannot start \(Running.firstWords(of: words))\(folder.map { " in \($0)" } ?? "")"
  }

  private var systemsWords: String { unsafe String(cString: strerror(error)) }

  private func refusalOfNoFileLeftToOpen() -> Refused? {
    mendOfNoFileLeftToOpen(error).map {
      Refused("\(start): \(systemsWords): no file is left to open. \($0), before this start")
    }
  }

  /// Where it is known which file could not be opened.
  func refusal(toOpen file: FileOfAStart) -> Refused {
    refusalOfNoFileLeftToOpen()
      ?? Refused("\(start) or open \(file.path): \(systemsWords): \(causeAndMend(in: file))")
  }

  func refusal() -> Refused {
    if let refused = refusalOfNoFileLeftToOpen() { return refused }
    // refused as no process could be made, so that the start opened no file: a look, made as one can be again, would make
    // those that are not there
    let isOfNoStep = [EAGAIN, ENOMEM].contains(error)
    switch isOfNoStep ? .theProgram : causeOfAStartRefused(with: error, of: steps) {
    case .step(.opens(let file)): return refusal(toOpen: file)
    case .step(.enters(let folder)):
      let path = fromTheRoot(folder)
      let look = "ls -ld \(quotedForAShell(path))"
      let mend =
        error == EACCES
        ? "give it the right to (\(look) shows who has it)" : "look at it with \(look)"
      return Refused(
        "\(start): \(systemsWords): it is the folder it is to start in that this process cannot enter: \(mend), or, "
          + "\(inTheCodeOfThisCall) give in: another folder\(whereTheCommandsAreRun(path))")
    case .emptyingItOrTheProgram(let file):
      return Refused(
        "\(start) or open \(file.path): \(systemsWords): \(bothCausesAndTheirMends(ofEmptying: file))"
      )
    case .theProgram:
      // the mend of these holds no command
      let holdsNone = isOfNoStep || error == E2BIG
      return Refused(
        "\(start): \(systemsWords): \(causeAndMendInTheProgram())"
          + (holdsNone ? "" : whereTheCommandsAreRun(fromTheRoot(program, in: folder))))
    }
  }

  /// For a program that was found and may be run, where the look for the cause was refused at no file as the start was. It may
  /// have stopped before one that is not there: what is said where the cause is not known names each file of the caller's
  /// that is written to.
  private func causeAndMendInTheProgram() -> String {
    let path = fromTheRoot(program, in: folder)
    // from the root, as who runs a command is in another folder than the program starts in, or than this process is in.
    // Where that one has no path, `whereTheCommandsAreRun` says so after them
    let file = quotedForAShell(path)
    // by its bytes: in a locale of UTF-8 the cat -v of macOS prints a byte order mark, and any other letter that takes no
    // room, as it is, and nobody sees it
    let shownByItsBytes = "head -n 1 \(file) | LC_ALL=C cat -v shows"
    let interpreter = "the interpreter that its first line names, which \(shownByItsBytes)"
    switch error {
    case ENOENT:
      return
        "the program is there, but not what the system runs it by. Of a script that is \(interpreter) (a ^M after the "
        + "name is of a line end of Windows, and makes it another name): install that one, or mend the line. Of any other "
        + "program it is the loader it was built for: get the program that was built for this system"
    case EACCES:
      return
        "this process may run the program, but not what the system runs it by. Of a script that is \(interpreter): name "
        + "a program there that this process may run. Of any other program what mends it is not known here: look for a "
        + "rule of the system's that keeps it from running, as one of SELinux or AppArmor"
    case ENOEXEC:
      // which reads it in the folder that the program starts in
      let forTheInterpreter = (path.bytesBegin(with: "/") ? path : program).takenForNoOption
      return
        "the system can run neither the file nor what its first line names, which \(shownByItsBytes). Where "
        + "it is a script, #! has to be the first two bytes of that line (M-oM-;M-? before them is a byte order mark, to "
        + "be taken out), and after them the path of a program of this system, as in #!/bin/sh, on a line no longer than "
        + "the system reads (255 bytes on Linux); or give the interpreter as the first word and \(forTheInterpreter) as "
        + "the second. Where it is a program, it was built for another system or is not whole, which file \(file) shows: "
        + "get the one for this system"
    case E2BIG:
      return
        "its words and its variables are longer than the system takes, all together or one of them alone: give it less, "
        + "as by a file that it reads"
    case EAGAIN:
      return
        // by no `bash -c`, which would need one more process where none can be made: a shell that is open needs none
        "a limit of processes is reached, that of this user (ulimit -u shows it in a bash or a zsh that is open; the sh of "
        + "Debian and Ubuntu does not know it), that of the service or the container this process runs in, or the whole "
        + "system's: end some that run, or raise the limit"
    case ENOMEM:
      return
        "the system has too little memory for one more process: end what holds much of it, or start the program where "
        + "there is more"
    #if os(Linux)
      // macOS starts a program whose file is held
      case ETXTBSY: return causesOfABusyFile(file)
    #endif
    default:
      let written = steps.compactMap { step in
        // the library's own are gone as this is read
        if case .opens(let file) = step, file.use != .input, !file.isOfThisLibrary {
          quotedForAShell(fromTheRoot(file.path))
        } else {
          nil
        }
      }
      let andTheFiles =
        written.isEmpty
        ? "" : ", at whether \(written.joined(separator: " and ")) may be emptied and written"
      return
        "what mends it is not known here. Look at the program with ls -l \(file) and file \(file)\(andTheFiles), and at "
        + "what the system's manual says of this error (man 2 execve)"
    }
  }

  private func bothCausesAndTheirMends(ofEmptying file: FileOfAStart) -> String {
    let (its, itsProgram) = (fromTheRoot(file.path), fromTheRoot(program, in: folder))
    let (written, run) = (quotedForAShell(its), quotedForAShell(itsProgram))
    return
      "it has one of two causes, and which one is not known here. Either the file of its \(file.use.rawValue) may be opened "
      + "and not be emptied, as one that may only be appended to (\(showingThatItIsAppendedTo(written)) for it): "
      + "\(inTheCodeOfThisCall) give \(file.use.rawValue): another file. Or the system refused the program, and something has written to that file since this "
      + "start emptied it: look at the program with ls -l \(run) and file \(run), at what the system's manual says of this "
      + "error (man 2 execve), and at who writes to the file with \(showingWhoHolds(written))"
      + (file.path.descriptorItNames == nil
        ? ""
        : ". Where these commands are run, \(written) names another file than in the program: give them the path of the file that "
          + "the program has there")
      + whereTheCommandsAreRun(its) + whereTheCommandsAreRun(itsProgram)
  }

  private func causeAndMend(in file: FileOfAStart) -> String {
    let its = "it is the file of its \(file.use.rawValue) that cannot be opened"
    if file.isOfThisLibrary {
      return
        "\(its), which this library makes in the temporary folder: \(lookAtTheTemporaryFolder())"
    }
    if error == ENOENT, !file.path.isEmpty, !file.path.isOfAFolderAsItsLinksName,
      let read = readInAFolderWithNoPath(
        fromTheRoot(file.path),
        whereThatIsThere: "make what is missing of \(file.path), or of the path it links to",
        givenAs: file.use.rawValue)
    {
      return "\(its): its path \(read)"
    }
    return "\(its): \(file.mendWhereTheCallerNamesIt(of: error))"
  }
}

extension FileOfAStart {
  /// What is wrong of it too, where that is known.
  fileprivate func mendWhereTheCallerNamesIt(of error: Int32) -> String {
    let another = "give \(use.rawValue): another file"
    // where who runs a tool that is built on this library can mend it too, or where it is no fault of the path that was given
    let orInTheCall = "or, \(inTheCodeOfThisCall) \(another)"
    // the default of an input, so its caller may have named no file
    if use == .input, path.bytesAre("/dev/null"), fileStatus(path) == nil {
      return
        "this process finds no /dev/null, which a program reads that is given nothing to read: \(makingDevNull(inThePlaceOfAFile: false))"
    }
    #if os(Linux)
      // the program has no descriptor from 3 up as its files are opened, and the one that a file is to be is closed just
      // before that
      if error == ENOENT, let named = path.descriptorItNames {
        let mend =
          use != .input && named == use.descriptor
          ? "write \(use.rawValue): .ofThisProcess for this process's own"
          : "give \(use.rawValue): the path of the file itself"
        return "that names descriptor \(named), which is closed in the program by then: \(mend)"
      }
    #endif
    #if canImport(Darwin)
      // it opens the descriptor again, and only for what that is open for: nobody's rights to a file are asked
      if error == EACCES, let named = path.descriptorItNames {
        return
          "that names descriptor \(named), which is open in the program by then, but not for \(use == .input ? "reading" : "writing"): "
          + another
      }
    #endif
    let fromRoot = fromTheRoot(path)
    let file = quotedForAShell(fromRoot)
    switch error {
    case ENOENT where path.isEmpty: return "the path is empty: \(another)"
    case EISDIR,
      ENOENT where path.isOfAFolderAsItsLinksName:
      return "that path is one of a folder, not of a file: \(another)"
    case ENOENT where use == .input:
      return "no file is at that path: write it before this start, \(orInTheCall)"
    case ENOENT:
      let named = withWhatItsLinksName(path)
      #if os(Linux)
        // no folder is to be made there
        if named.isNoNameOfADescriptor {
          return "no descriptor has such a name: \(inTheCodeOfThisCall) \(another)"
        }
      #endif
      let toMake = named.folder
      return
        "a folder of that path, or of the one it links to, is not there: make it before this start, as by mkdir -p "
        + "\(quotedForAShell(toMake)), \(orInTheCall)"
    case EACCES where isReadInAClosedFolderWithNoPath(path):
      return mayNotEnterItsOwnFolderWithTheMends(
        "or, \(inTheCodeOfThisCall) give \(use.rawValue): a path from the root")
    case EACCES:
      // the file cannot be looked at then, so nothing is known of its own rights
      if let closed = firstClosedFolder(on: path) {
        return "\(mayNotEnter(closed)), \(orInTheCall)\(whereTheCommandsAreRun(fromRoot))"
      }
      return
        "this process may not \(use == .input ? "read it" : "write it, or make it in its folder"): give it the right to "
        + "(ls -ld \(quotedForAShell(fromRoot.folder)) \(file) shows who has it), \(orInTheCall)"
        + whereTheCommandsAreRun(fromRoot)
    case ENOTDIR: return "a file stands where that path has a folder: \(another)"
    case ETXTBSY:
      return
        "that is a program that runs, which \(showingWhoHolds(file)) shows: end that program first, "
        + "\(orInTheCall)\(whereTheCommandsAreRun(fromRoot))"
    default:
      return
        "what mends it is not known here: look at it with ls -ld \(file), \(orInTheCall)"
        + whereTheCommandsAreRun(fromRoot)
    }
  }
}

extension String {
  /// That of who opens the path, as /dev/stdout names one. Nil where the path names none.
  var descriptorItNames: Int32? {
    let byName = [("/dev/stdin", Int32(0)), ("/dev/stdout", 1), ("/dev/stderr", 2)]
      .first { bytesAre($0.0) }
    return byName?.1 ?? nameInAFolderOfDescriptors?.numberOfADescriptor
  }

  /// What stands behind the folder that has a file for each descriptor. Nil for a path that is not below that.
  private var nameInAFolderOfDescriptors: String? {
    ["/dev/fd/", "/proc/self/fd/"].first { bytesBegin(with: $0) }
      .map { String(decoding: utf8.dropFirst($0.utf8.count), as: UTF8.self) }
  }

  #if os(Linux)
    /// Whether it is a name in that folder itself that no descriptor has.
    fileprivate var isNoNameOfADescriptor: Bool {
      guard let name = nameInAFolderOfDescriptors, !name.utf8.contains(UInt8(ascii: "/")) else {
        return false
      }
      return name.numberOfADescriptor == nil
    }
  #endif

  /// Of a name in the folder that has a file for each descriptor. Nil where the system has no file of that name: with a sign on neither,
  /// and on Linux for digits that begin with 0 and are more than that. macOS opens "01" as 1.
  private var numberOfADescriptor: Int32? {
    let digits = UInt8(ascii: "0")...UInt8(ascii: "9")
    guard utf8.allSatisfy(digits.contains) else { return nil }
    #if os(Linux)
      if bytesBegin(with: "0"), !bytesAre("0") { return nil }
    #endif
    return Int32(self)
  }
}

/// mknod makes nothing where a file stands.
func makingDevNull(inThePlaceOfAFile isAFileThere: Bool) -> String {
  #if canImport(Darwin)
    "where this process runs by chroot, give that the system's /dev; else start the system again, which makes it"
  #else
    "where this process runs in a container or by chroot, give that the system's /dev; else "
      + (isAFileThere
        ? "remove the file and make the device, as by rm /dev/null && mknod -m 666 /dev/null c 1 3"
        : "make it, as by mknod -m 666 /dev/null c 1 3")
      + " run as root"
  #endif
}

/// Of the folder in which this library makes one for what a program prints, where the program's caller names no file.
func lookAtTheTemporaryFolder() -> String {
  let temporary = FileManager.default.temporaryDirectory.path
  let folder = quotedForAShell(temporary)
  // a Mac's user has one folder, which Foundation gives whatever TMPDIR says
  #if canImport(Darwin)
    let orAnother =
      "or, \(inTheCodeOfThisCall) have the program print into files that you name: \(callingRun(intoOneFile: false))"
  #else
    let orAnother = "or name another one in the variable TMPDIR"
  #endif
  return
    "look at that one with ls -ld \(folder), at the room it has left with df -h \(folder) and df -i \(folder), at "
    + "whether something removes what is made in it, and at this process's umask; \(orAnother)"
    + whereTheCommandsAreRun(temporary)
}

/// The path from the root, with what a link in it names in its place where that is not there: a refusal names it, as mkdir makes
/// nothing by such a link. Each is looked at by the path as this process reads it.
func withWhatItsLinksName(_ path: String) -> String {
  var path = path
  for _ in 0..<WayToAPath.mostLinks {
    let way = WayToAPath(path)
    let toNothing = way.places.lazy.compactMap { place in
      fileStatus(way.path(upTo: place)) == nil ? way.following(theLinkAt: place) : nil
    }
    guard let followed = toNothing.first else { break }
    path = followed
  }
  return fromTheRoot(path)
}

extension String {
  /// Whether a path names a folder by its end, whatever is there: by a "/", or by a last name of "." or "..".
  fileprivate var isOfAFolder: Bool {
    ["/", "/.", "/.."].contains { bytesEnd(with: $0) } || bytesAre(".") || bytesAre("..")
  }

  /// Whether a path does so itself, or as `withWhatItsLinksName` gives it: no file can be made at either.
  fileprivate var isOfAFolderAsItsLinksName: Bool {
    isOfAFolder || withWhatItsLinksName(self).isOfAFolder
  }

  /// The one that a path is in.
  fileprivate var folder: String {
    URL(fileURLWithPath: self).deletingLastPathComponent().path
  }
}

#if canImport(Darwin)
  private func showingWhoHolds(_ file: String) -> String { "lsof \(file)" }
  private func showingThatItIsAppendedTo(_ file: String) -> String {
    "ls -lO \(file) shows uappnd or sappnd"
  }
#else
  /// A small system lacks the program, and no package has its name.
  private func showingWhoHolds(_ file: String) -> String {
    "fuser -v \(file) (of the package psmisc on Debian and Ubuntu)"
  }
  private func showingThatItIsAppendedTo(_ file: String) -> String {
    "lsattr \(file) shows an a"
  }
#endif

/// Nil where the system gives none, as for one that is not there. Of a path that names a descriptor of this process it is that
/// of the descriptor: by the name macOS gives the file's number with another device, so that it would be no file's.
func fileStatus(_ path: String) -> stat? {
  var found = stat()
  guard unsafe stat(path, &found) == 0 else { return nil }
  guard let named = path.descriptorItNames else { return found }
  return unsafe fstat(named, &found) == 0 ? found : nil
}

/// A link to one too. No folder, device, pipe or terminal is.
func isRegularFile(_ path: String) -> Bool {
  fileStatus(path).map { $0.st_mode & S_IFMT == S_IFREG } ?? false
}

/// By two paths, a link's too.
func isOneFile(_ first: String, _ second: String) -> Bool {
  guard let first = fileStatus(first), let second = fileStatus(second) else { return false }
  return first.st_dev == second.st_dev && first.st_ino == second.st_ino
}

#if os(Linux)
  /// What a refused start says after the system's "Text file busy", which names neither the file nor who holds it, and is
  /// easily taken for another program's start under way, which would soon be over: how the holder is seen, and each cause
  /// with what to do for it. It looks for no holder itself. `itsFile` is the program's, as a shell reads it.
  private func causesOfABusyFile(_ itsFile: String) -> String {
    "Linux starts no program while a process holds its file open for writing, or that of the interpreter which a "
      + "script's first line names. \(showingWhoHolds(itsFile)) "
      + "shows the process as long as it holds the file; where it shows none, run it as root, as another user's is "
      + "shown to root alone; where it shows root none either and the program is a script, give it the interpreter's "
      + "path; where it shows none for that either, no process holds it now: start again, and where that is refused "
      + "too, the holder is the process that starts it, or a program that one started, and ends with it. This "
      + "library does not know which process it is. The most "
      + "frequent first: the program that writes the file, or what that left running, has not ended: wait for its end "
      + "before this start. Or this process has the file open: close it before this start. Or a process that was made, by "
      + "another way than a start of this library, while this process had the file open for writing has it open too: in the "
      + "code of this process, have a program write the file, as in try run([\"cp\", from, to], output: …, errors: …), to a path where no file is, as "
      + "one that is there stays held as long as that process has it open"
  }
#endif

extension String {
  /// The path with "./" before one that begins with "-", which a program would take for its options: it names the same file, and
  /// as no path from the root begins so, it is one that is read in the folder that the program runs in.
  var takenForNoOption: String { bytesBegin(with: "-") ? "./\(self)" : self }
}

/// The path as a word of a command that a shell runs: as it is where the shell reads it as one, and in quotes where it would take it apart or
/// leave it out, as an empty one. As `takenForNoOption` has it.
func quotedForAShell(_ path: String) -> String {
  if path.isEmpty { return "''" }
  let path = path.takenForNoOption
  let isPlain = path.utf8.allSatisfy { byte in
    switch byte {
    case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
      UInt8(ascii: "0")...UInt8(ascii: "9"):
      true
    default: "/._-+:,@%=".utf8.contains(byte)
    }
  }
  return isPlain
    ? path : "'" + path.parts(betweenBytesOf: "'").joined(separator: #"'\''"#) + "'"
}

/// The path by which this process reads, in its own folder, what a program that starts in `folder` reads by `path`.
func asReadHere(_ path: String, in folder: String?) -> String {
  guard let folder, !path.bytesBegin(with: "/") else { return path }
  return "\(folder)/\(path)"
}

/// That path for the words of a refusal, whose reader is in another folder, and for `programOnPath`, whose caller may hand it
/// on to one. No file is looked at by it, as it may name nothing that this process finds where a folder above may not be
/// entered. Foundation gives no path of this process's folder where that was removed, where it is longer than some 1000
/// bytes, and on macOS also where it or a folder above it may not be entered: it stays as `asReadHere` gives it then, as / put
/// before it would name another file.
func fromTheRoot(_ path: String, in folder: String? = nil) -> String {
  let path = asReadHere(path, in: folder)
  let here = FileManager.default.currentDirectoryPath
  return path.bytesBegin(with: "/") || here.isEmpty ? path : "\(here)/\(path)"
}

/// Whether the path is read in the folder that this process runs in, where this process may not enter that one and the system gives no path
/// of it: on Linux as that is too long, on macOS of each such folder. Nothing in it can be looked at then, whatever the path names, and no
/// command can name the folder.
func isReadInAClosedFolderWithNoPath(_ path: String) -> Bool {
  if path.bytesBegin(with: "/") || !FileManager.default.currentDirectoryPath.isEmpty {
    return false
  }
  return fileStatus(".") == nil && errno == EACCES
}

/// What stands before a mend that names an argument or a call of this library, where the cause is not itself in the call: who runs a tool
/// that is built on this library reads the refusal too, and has no call to change. What that one can do stands before it.
let inTheCodeOfThisCall = "in the code of this call,"

/// What a refusal says of a path for which `isReadInAClosedFolderWithNoPath` holds. `orAnother` says what to give in its place, with the
/// "or" before it.
func mayNotEnterItsOwnFolderWithTheMends(_ orAnother: String) -> String {
  "\(mayNotEnterItsOwnFolder): \(givingTheRightToEnterThat), or \(startingInAnother), \(orAnother)"
}

let mayNotEnterItsOwnFolder =
  "this process may not enter the folder that it runs in, of which the system gives no path"
let givingTheRightToEnterThat = "give this process the right to enter that folder"
let startingInAnother = "start this process in another folder"

/// What a refusal says of a path that `fromTheRoot` could give no path from the root, and for which `isReadInAClosedFolderWithNoPath`
/// does not hold, as it names the causes that are left. Nil for a path from the root. `mend` is what is to be done where the folder it
/// is read in is there. It has to fit each cause of that refusal, and names the path, as "that path" would be taken for the folder's.
/// `argument` is that of the call which the path was given as, where it is no word.
func readInAFolderWithNoPath(
  _ path: String, whereThatIsThere mend: String, givenAs argument: String? = nil
) -> String? {
  if path.bytesBegin(with: "/") { return nil }
  return
    "is read in the folder that this process runs in, and the system gives no path of that folder, as it was removed, its "
    + "path is too long or, on macOS, a folder above it may not be entered. Where it was removed, start this process in a "
    + "folder that is there. Where it is still there, \(mend). Or, \(inTheCodeOfThisCall) give "
    + "\(argument.map { "\($0): " } ?? "")a path from the root"
}

/// Behind a mend of another cause whose commands name such a path: who runs them is in another folder. Nothing for a path from the root.
func whereTheCommandsAreRun(_ path: String) -> String {
  if path.bytesBegin(with: "/") { return "" }
  return
    ". The path \(path) is read in the folder that this process runs in, of which the system gives no path: run these "
    + "commands in that folder, once each folder above it may be entered"
}
