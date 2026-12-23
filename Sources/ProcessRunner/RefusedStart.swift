import Foundation

/// A start that the system refused: it gives one error for the program, for the files it is given and for the folder it
/// starts in, and does not say which of them it means.
struct RefusedStart {
  let words: [String]
  /// As the system was given it, which reads it in `folder` where it is not from the root.
  let program: String
  let folder: String?
  let input: String
  let output: OutputDestination
  let errors: OutputDestination
  /// The system's number of its error.
  let error: Int32

  /// Finds out which it was, by opening each file again as the start does, in its order: what fails with the same error is
  /// the cause. A file that the start did not come to is not looked at, as one before it is the cause then.
  func refusal() -> Refused {
    let start =
      "cannot start \(Running.firstWords(of: words))\(folder.map { " in \($0)" } ?? "")"
    let systemsWords = unsafe String(cString: strerror(error))
    if let mend = mendOfNoFileLeftToOpen(error) {
      return Refused(
        "\(start): \(systemsWords): no file is left to open. \(mend), before this start")
    }
    // no file gives these, and at the first two the start may have opened none: a look would make its files, and open a pipe
    // whose other end waits for the program
    if [EAGAIN, ENOMEM, E2BIG, ENOEXEC].contains(error) {
      return Refused("\(start): \(systemsWords): \(causeAndMendInTheProgram())")
    }
    for file in files {
      if let cause = file.causeInTheDescriptorItNames(of: error) {
        return Refused("\(start) or open \(file.path): \(systemsWords): \(cause)")
      }
      let itsError = file.errorOfOpening()
      if itsError == error {
        return Refused(
          "\(start) or open \(file.path): \(systemsWords): \(file.causeAndMend(of: error))")
      }
      if let mend = mendOfNoFileLeftToOpen(itsError) {
        let opened =
          filesOfTheCaller.isEmpty ? "" : " or open \(filesOfTheCaller.joined(separator: " "))"
        return Refused(
          "\(start)\(opened): \(systemsWords): which it was could not be looked for, as no file was left to open. "
            + "\(mend), and start it again: the refusal says it then")
      }
    }
    if let folder, errorOfEntering(folder) == error {
      let path = quotedForAShell(fromTheRoot(folder))
      let mend =
        error == EACCES
        ? "give it the right to (ls -ld \(path) shows who has it)"
        : "look at it with ls -ld \(path)"
      return Refused(
        "\(start): \(systemsWords): it is the folder it is to start in that this process cannot enter: \(mend), or name "
          + "another in in:")
    }
    return Refused("\(start): \(systemsWords): \(causeAndMendInTheProgram())")
  }

  /// In the order in which the start opens them.
  private var files: [FileOfAStart] {
    [FileOfAStart(use: .input, path: input)]
      + [(FileOfAStart.Use.output, output), (.errors, errors)].compactMap { use, destination in
        if case .file(let path) = destination { FileOfAStart(use: use, path: path) } else { nil }
      }
  }

  /// Without the one a program reads where its start names none.
  private var filesOfTheCaller: [String] {
    Set(files.map(\.path).filter { $0 != "/dev/null" }).sorted()
  }

  /// For a program that was found and may be run, given files that could be opened.
  private func causeAndMendInTheProgram() -> String {
    let path = fromTheRoot(program, in: folder)
    // from the root, as who runs a command is in another folder than the program starts in, or than this process is in
    let file = quotedForAShell(path)
    let interpreter =
      "the interpreter that its first line names, which head -n 1 \(file) | cat -v shows"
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
      return
        "it is neither a program of this system nor a script whose first line names its interpreter. Where it is a "
        + "script, write that line, as #!/bin/sh, or give the interpreter as the first word and \(file) as the second. "
        + "Where it is a program, it was built for another system or is not whole, which file \(file) shows: get the "
        + "one for this system"
    case E2BIG:
      return
        "its words and its variables are longer than the system takes, all together or one of them alone: give it less, "
        + "as by a file that it reads"
    case EAGAIN:
      return
        "a limit of processes is reached, that of this user (ulimit -u), that of the service or the container this "
        + "process runs in, or the whole system's: end some that run, or raise the limit"
    case ENOMEM:
      return
        "the system has too little memory for one more process: end what holds much of it, or start the program where "
        + "there is more"
    #if os(Linux)
      // macOS starts a program whose file is held
      case ETXTBSY:
        if let own = files.first(where: { $0.use != .input && isOneFile($0.path, path) }) {
          return
            "its \(own.use.rawValue) \(own.use == .output ? "goes" : "go") to the file of the program itself, which is held "
            + "open for writing by that as it is started: give another file in \(own.use.rawValue):"
        }
        return causesOfABusyFile(file)
    #endif
    default:
      let written = files.filter { $0.use != .input }.map { quotedForAShell(fromTheRoot($0.path)) }
      let andTheFiles =
        written.isEmpty
        ? "" : ", at whether \(written.joined(separator: " and ")) may be emptied and written"
      return
        "what mends it is not known here. Look at the program with ls -l \(file) and file \(file)\(andTheFiles), and at "
        + "what the system's manual says of this error (man 2 execve)"
    }
  }
}

/// A file that a program is given as it is started.
private struct FileOfAStart {
  /// Each named as the argument of the start is.
  enum Use: String {
    case input, output, errors

    var descriptor: Int32 {
      switch self {
      case .input: 0
      case .output: 1
      case .errors: 2
      }
    }
  }

  let use: Use
  let path: String

  /// As the start opens it, but it is not emptied, a pipe with a name is not waited for, and no terminal becomes this
  /// process's by it. 0 where it can be opened.
  func errorOfOpening() -> Int32 {
    let asTheStart = use == .input ? O_RDONLY : O_WRONLY | O_CREAT | O_APPEND
    let descriptor = unsafe open(path, asTheStart | O_NONBLOCK | O_NOCTTY | O_CLOEXEC, 0o644)
    if descriptor == -1 { return errno }
    close(descriptor)
    return 0
  }

  /// A path as /dev/stdout names a descriptor of who opens it. On Linux the program has none from 3 up as its files are
  /// opened, and the one that a file is to be is closed just before that, while this process still has it. Nil where that
  /// is not the cause.
  func causeInTheDescriptorItNames(of error: Int32) -> String? {
    #if os(Linux)
      let byName = ["/dev/stdin": Int32(0), "/dev/stdout": 1, "/dev/stderr": 2]
      let byNumber = ["/dev/fd/", "/proc/self/fd/"].first { path.hasPrefix($0) }
        .flatMap { Int32(path.dropFirst($0.count)) }
      guard error == ENOENT, let named = byName[path] ?? byNumber,
        named == use.descriptor || named >= 3
      else { return nil }
      let mend =
        use != .input && named == use.descriptor
        ? "write \(use.rawValue): .ofThisProcess for this process's own"
        : "give the path of the file itself in \(use.rawValue):"
      return
        "it is the file of its \(use.rawValue) that cannot be opened: that names descriptor \(named), which is closed in the "
        + "program by then: \(mend)"
    #else
      return nil
    #endif
  }

  func causeAndMend(of error: Int32) -> String {
    let fromRoot = fromTheRoot(path)
    let file = quotedForAShell(fromRoot)
    let itsFolder = quotedForAShell(
      URL(fileURLWithPath: fromRoot).deletingLastPathComponent().path)
    let another = "give another file in \(use.rawValue):"
    let mend =
      switch error {
      case ENOENT where path.isEmpty: "the path is empty: \(another)"
      case ENOENT where use == .input:
        "no file is at that path: write it before this start, or \(another)"
      case ENOENT:
        "a folder of that path, or of the one it links to, is not there: make it before this start, as by mkdir -p "
          + "\(itsFolder), or \(another)"
      case EACCES:
        "this process may not \(use == .input ? "read it" : "write it, or make it in its folder"): give it the right to "
          + "(ls -ld \(itsFolder) \(file) shows who has it), or \(another)"
      case EISDIR: "that is a folder: \(another)"
      case ENOTDIR: "a file stands where that path has a folder: \(another)"
      case ETXTBSY:
        "that is a program that runs, which \(showingWhoHoldsAFile) \(file) shows: \(another), or end the program that "
          + "runs first"
      default: "what mends it is not known here: look at it with ls -ld \(file), or \(another)"
      }
    return "it is the file of its \(use.rawValue) that cannot be opened: \(mend)"
  }
}

#if canImport(Darwin)
  private let showingWhoHoldsAFile = "lsof"
#else
  private let showingWhoHoldsAFile = "fuser -v"
#endif

/// The beginning of a sentence, as `closingFilesOrRaisingTheLimit` is. Nil for an error of another cause.
private func mendOfNoFileLeftToOpen(_ error: Int32) -> String? {
  switch error {
  case EMFILE: closingFilesOrRaisingTheLimit
  case ENFILE:
    "End programs that hold many files open, as it is the whole system that has none left, or raise its limit"
  default: nil
  }
}

/// 0 where it can be entered. By a look that needs the same right as to enter it, as to enter it would move the process.
private func errorOfEntering(_ folder: String) -> Int32 {
  var found = stat()
  return unsafe stat("\(folder)/.", &found) == 0 ? 0 : errno
}

/// Nil where the system gives none, as for one that is not there.
func fileStatus(_ path: String) -> stat? {
  var found = stat()
  return unsafe stat(path, &found) == 0 ? found : nil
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
      + "script's first line names. fuser -v \(itsFile) "
      + "shows the process as long as it holds the file; where it shows none, run it as root, as another user's is "
      + "shown to root alone; where it shows root none either and the program is a script, give it the interpreter's "
      + "path; where it shows none for that either, no process holds it now: start again, and where that is refused "
      + "too, the holder is the process that starts it, or a program that one started, and ends with it. This "
      + "library does not know which process it is. The most "
      + "frequent first: the program that writes the file, or what that left running, has not ended: wait for its end "
      + "before this start. Or this process has the file open: close it before this start. Or a process that was made, by "
      + "another way than a start of this library, while this process had the file open for writing has it open too: have "
      + "a program write the file, as in try run([\"cp\", from, to], output: …, errors: …), to a path where no file is, as "
      + "one that is there stays held as long as that process has it open"
  }
#endif

/// The path as it is where a shell reads it as one word, and in quotes where it would take it apart.
func quotedForAShell(_ path: String) -> String {
  let isPlain = path.allSatisfy {
    $0.isASCII && ($0.isLetter || $0.isNumber || "/._-+:,@%=".contains($0))
  }
  return isPlain ? path : "'" + path.replacing("'", with: #"'\''"#) + "'"
}

/// A path that is not from the root is read in `folder`, and that one, or with none the path, in this process's.
func fromTheRoot(
  _ path: String, in folder: String? = nil,
  from here: String = FileManager.default.currentDirectoryPath
) -> String {
  if path.hasPrefix("/") { return path }
  return "\(folder.map { fromTheRoot($0, from: here) } ?? here)/\(path)"
}
