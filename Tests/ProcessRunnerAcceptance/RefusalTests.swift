import Foundation
import ProcessRunner
import Testing

/// Written by a program, so that this process never holds the file open for writing: Linux would start it for nobody then.
private func makeFileThatRuns(_ path: String, holding text: String) throws {
  try run(
    ["sh", "-c", #"printf '%s' "$2" > "$1"; chmod +x "$1""#, "sh", path, text], output: nowhere,
    errors: .ofThisProcess)
}

/// What it throws, or nil where it throws nothing.
private func refusal(of work: () throws -> Void) -> String? {
  do { try work() } catch { return "\(error)" }
  return nil
}

/// The rights of files and folders hold for no root, as in a container.
private let isNotRoot = geteuid() != 0

/// As an array holds no value that cannot be copied. The program is let go of with it.
private final class Held {
  let program: Running
  init(_ program: consuming Running) { self.program = program }
}

/// In a process of its own, whose places no other test takes.
@Test func aStartWithEveryPlaceTakenSaysWhatFreesOne() async {
  await #expect(processExitsWith: .success) {
    var held: [Held] = []
    for _ in 0..<256 {
      // each has ended soon, and keeps its place all the same
      held.append(Held(try Running(["true"], output: .ofThisProcess, errors: .ofThisProcess)))
    }
    let refused = #expect(throws: Refused.self) {
      try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
    }
    #expect(
      refused?.description
        == "cannot start true: 256 programs are started and not waited for: wait for one of them, or let go of it, "
        + "before this start")
    held.removeLast()
    try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
  }
}

@Test func anInputThatIsNotThereIsNamedAsTheCauseAndNoOutputIsMadeForIt() throws {
  try inFolder { folder in
    let (input, output) = ("\(folder)/input", "\(folder)/none/output")
    let refused = refusal {
      _ = try Running(["true"], input: input, output: .file(output), errors: .ofThisProcess)
    }
    #expect(
      refused
        == "cannot start true or open \(input): No such file or directory: it is the file of its input that cannot be opened: no "
        + "file is at that path: write it before this start, or give another file in input:")
    let output2 = "\(folder)/output"
    #expect(
      refusal {
        _ = try Running(["true"], input: input, output: .file(output2), errors: .ofThisProcess)
      } == refused)
    #expect(!FileManager.default.fileExists(atPath: output2))
  }
}

/// Of the three files the last alone cannot be opened, and is the one named.
@Test func anOutputInAFolderThatIsNotThereIsNamedWithTheFolderToMake() throws {
  try inFolder { folder in
    let (output, errors) = ("\(folder)/output", "\(folder)/it's none/errors")
    let refused = refusal { try run(["true"], output: .file(output), errors: .file(errors)) }
    #expect(
      refused
        == "cannot start true or open \(errors): No such file or directory: it is the file of its errors that cannot be opened: a "
        + "folder of that path, or of the one it links to, is not there: make it before this start, as by mkdir -p "
        + #"'\#(folder)/it'\''s none', or give another file in errors:"#)
  }
}

@Test func anOutputThatIsAFolderOrLiesInAFileIsRefusedWithThatCause() throws {
  try inFolder { folder in
    #expect(
      refusal { try run(["true"], output: .file(folder), errors: .ofThisProcess) }
        == "cannot start true or open \(folder): Is a directory: it is the file of its output that cannot be opened: that is a folder: "
        + "give another file in output:")
    #expect(
      refusal { try run(["true"], output: .file(""), errors: .ofThisProcess) }
        == "cannot start true or open : No such file or directory: it is the file of its output that cannot be opened: the "
        + "path is empty: give another file in output:")
    let file = "\(folder)/file"
    try Data().write(to: URL(fileURLWithPath: file))
    #expect(
      refusal { try run(["true"], output: .file("\(file)/output"), errors: .ofThisProcess) }
        == "cannot start true or open \(file)/output: Not a directory: it is the file of its output that cannot be opened: a file "
        + "stands where that path has a folder: give another file in output:")
  }
}

@Test(.enabled(if: isNotRoot, "root may read and write every file"))
func aFileThatThisProcessMayNotOpenIsRefusedWithWhoMay() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    try Data().write(to: URL(fileURLWithPath: file))
    try #require(unsafe chmod(file, 0) == 0)
    let mend =
      "give it the right to (ls -ld \(folder) \(file) shows who has it), or give another file in"
    #expect(
      refusal {
        _ = try Running(["true"], input: file, output: .ofThisProcess, errors: .ofThisProcess)
      }
        == "cannot start true or open \(file): Permission denied: it is the file of its input that cannot be opened: this process may "
        + "not read it: \(mend) input:")
    #expect(
      refusal { try run(["true"], output: .file(file), errors: .ofThisProcess) }
        == "cannot start true or open \(file): Permission denied: it is the file of its output that cannot be opened: this process "
        + "may not write it, or make it in its folder: \(mend) output:")
  }
}

@Test(.enabled(if: isNotRoot, "root may enter every folder"))
func aFolderThatThisProcessMayNotEnterIsRefusedAsTheCause() throws {
  try inFolder { folder in
    let closed = "\(folder)/closed"
    try FileManager.default.createDirectory(atPath: closed, withIntermediateDirectories: false)
    try #require(unsafe chmod(closed, 0) == 0)
    // so that it can be removed with the folder it is in
    defer { unsafe chmod(closed, 0o700) }
    #expect(
      refusal {
        try run(["true"], in: closed, output: .file("\(folder)/output"), errors: .ofThisProcess)
      }
        == "cannot start true in \(closed): Permission denied: it is the folder it is to start in that this process cannot "
        + "enter: give it the right to (ls -ld \(closed) shows who has it), or name another in in:")
  }
}

/// The files it is given can be opened, so that none of them is named.
@Test func aScriptWhoseInterpreterIsNotThereIsRefusedWithThatCause() throws {
  try inFolder { folder in
    let tool = "\(folder)/tool"
    try makeFileThatRuns(tool, holding: "#!/no-such-folder-of-the-tests/sh\n")
    #expect(
      refusal {
        try run(["./tool"], in: folder, output: .file("\(folder)/output"), errors: nowhere)
      }
        == "cannot start ./tool in \(folder): No such file or directory: the program is there, but not what the system "
        + "runs it by. Of a script that is the interpreter that its first line names, which head -n 1 \(folder)/./tool "
        + "| cat -v shows (a ^M after the name is of a line end of Windows, and makes it another name): install that "
        + "one, or mend the line. Of any other program it is the loader it was built for: get the program that was "
        + "built for this system")
  }
}

@Test func aScriptWhoseInterpreterMayNotRunIsRefusedWithThatCause() throws {
  try inFolder { folder in
    let tool = "\(folder)/tool"
    try makeFileThatRuns(tool, holding: "#!\(folder)\n")
    #expect(
      refusal { try run([tool], output: nowhere, errors: nowhere) }
        == "cannot start \(tool): Permission denied: this process may run the program, but not what the system runs it by. "
        + "Of a script that is the interpreter that its first line names, which head -n 1 \(tool) | cat -v shows: name a "
        + "program there that this process may run. Of any other program what mends it is not known here: look for a "
        + "rule of the system's that keeps it from running, as one of SELinux or AppArmor")
  }
}

@Test func aFileThatIsNoProgramAndNamesNoInterpreterIsRefusedWithTheLineToWrite() throws {
  try inFolder { folder in
    let tool = "\(folder)/tool"
    try makeFileThatRuns(tool, holding: "echo ran\n")
    #expect(
      refusal { try run([tool], output: nowhere, errors: nowhere) }
        == "cannot start \(tool): Exec format error: it is neither a program of this system nor a script whose first line "
        + "names its interpreter. Where it is a script, write that line, as #!/bin/sh, or give the interpreter as the "
        + "first word and \(tool) as the second. Where it is a program, it was built for another system or is not whole, "
        + "which file \(tool) shows: get the one for this system")
  }
}

@Test func aStartOfMoreThanTheSystemTakesIsRefusedWithThatCause() {
  // longer than Linux takes for one, and than macOS takes for all
  let long = String(repeating: "a", count: 2_000_000)
  #expect(
    refusal {
      try run(
        ["true"], environment: .ofThisProcess(adding: ["A": long]), output: nowhere, errors: nowhere
      )
    }
      == "cannot start true: Argument list too long: its words and its variables are longer than the system takes, all "
      + "together or one of them alone: give it less, as by a file that it reads")
}

/// In a process of its own, as the limit is that of the process.
@Test(.enabled(if: isNotRoot, "no limit of processes holds for root"))
func aStartPastTheLimitOfProcessesIsRefusedWithThatCause() async {
  await #expect(processExitsWith: .success) {
    var limit = rlimit()
    #if canImport(Darwin)
      let ofProcesses = RLIMIT_NPROC
    #else
      let ofProcesses = __rlimit_resource_t(__RLIMIT_NPROC.rawValue)
    #endif
    unsafe getrlimit(ofProcesses, &limit)
    limit.rlim_cur = 1
    let (output, errors) = try inFolder { ("\($0).output", "\($0).errors") }
    try Data("before\n".utf8).write(to: URL(fileURLWithPath: output))
    defer { try? FileManager.default.removeItem(atPath: output) }
    unsafe setrlimit(ofProcesses, &limit)
    let refused = #expect(throws: Refused.self) {
      try run(["true"], output: .file(output), errors: .file(errors))
    }
    // it opened none of its files, and what looks for the cause after it does not either
    #expect(try String(contentsOfFile: output, encoding: .utf8) == "before\n")
    #expect(!FileManager.default.fileExists(atPath: errors))
    #expect(
      refused?.description
        == "cannot start true: Resource temporarily unavailable: a limit of processes is reached, that of this user "
        + "(ulimit -u), that of the service or the container this process runs in, or the whole system's: end some that "
        + "run, or raise the limit")
  }
}

#if os(Linux)
  /// Each can be opened by this process, and not by the program as it starts.
  @Test func aFileThatNamesADescriptorIsRefusedWithWhatToWriteInItsPlace() throws {
    let its = "No such file or directory: it is the file of its"
    let closed = "which is closed in the program by then:"
    #expect(
      refusal { try run(["true"], output: .file("/dev/stdout"), errors: .ofThisProcess) }
        == "cannot start true or open /dev/stdout: \(its) output that cannot be opened: that names descriptor 1, \(closed) "
        + "write output: .ofThisProcess for this process's own")
    #expect(
      refusal {
        _ = try Running(
          ["true"], input: "/dev/stdin", output: .ofThisProcess, errors: .ofThisProcess)
      }
        == "cannot start true or open /dev/stdin: \(its) input that cannot be opened: that names descriptor 0, \(closed) "
        + "give the path of the file itself in input:")
    let held = unsafe open("/dev/null", O_WRONLY)
    try #require(held > 2)
    defer { close(held) }
    #expect(
      refusal { try run(["true"], output: .ofThisProcess, errors: .file("/dev/fd/\(held)")) }
        == "cannot start true or open /dev/fd/\(held): \(its) errors that cannot be opened: that names descriptor \(held), "
        + "\(closed) give the path of the file itself in errors:")
  }

  /// Each names the other as its interpreter.
  @Test func aStartRefusedForACauseThatIsNotKnownSaysSoAndWhatToLookAt() throws {
    try inFolder { folder in
      let (tool, other) = ("\(folder)/tool", "\(folder)/other")
      let output = "\(folder)/output"
      try makeFileThatRuns(tool, holding: "#!\(other)\n")
      try makeFileThatRuns(other, holding: "#!\(tool)\n")
      #expect(
        refusal { try run([tool], output: .file(output), errors: .ofThisProcess) }
          == "cannot start \(tool): Too many levels of symbolic links: what mends it is not known here. Look at the "
          + "program with ls -l \(tool) and file \(tool), at whether \(output) may be emptied and written, and at what "
          + "the system's manual says of this error (man 2 execve)")
    }
  }

  /// In a process of its own, as the limit is that of the process.
  @Test func aStartThatCannotBePreparedSaysWhatToLookAt() async {
    await #expect(processExitsWith: .success) {
      let ofFiles = __rlimit_resource_t(RLIMIT_NOFILE.rawValue)
      var limit = rlimit()
      unsafe getrlimit(ofFiles, &limit)
      let before = limit.rlim_cur
      limit.rlim_cur = 3
      unsafe setrlimit(ofFiles, &limit)
      let refused = #expect(throws: Refused.self) {
        try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
      }
      limit.rlim_cur = before
      unsafe setrlimit(ofFiles, &limit)
      #expect(
        refused?.description
          == "cannot prepare true: Bad file descriptor: what mends it is not known here. Look at this process's limit "
          + "of open files (ulimit -n), which has to be above 3, and at the memory left to it")
    }
  }

  /// The program was found, and which of the two it is that is not there takes a file to find out.
  @Test func aRefusedStartWithNoFileLeftToOpenSaysThatTheCauseWasNotLookedFor() throws {
    try inFolder { folder in
      let file = "\(folder)/file"
      let (_, text) = try attempt(
        [
          try besideTheTests("signalled-program"),
          "starts-a-script-of-no-interpreter-with-no-file-left-to-open", file,
        ], stoppingAfter: secondsThatOnlyAFaultTakes)
      #expect(
        text
          == "refused: cannot start \(file) or open \(file).output: No such file or directory: which it was could not be "
          + "looked for, as no file was left to open. Close files that this process holds open, or raise its limit of "
          + "open files (ulimit -n), and start it again: the refusal says it then\ncleaned up")
    }
  }

  /// The system refuses to open it for as long as it runs, whatever its rights are by then.
  @Test func anOutputThatIsAProgramThatRunsIsNamedAlsoWhereItMayNoLongerBeRun() throws {
    try inFolder { folder in
      let running = "\(folder)/sleep"
      try run(["cp", try programOnPath("sleep"), running], output: nowhere, errors: nowhere)
      let program = try Running([running, "300"], output: nowhere, errors: nowhere)
      try run(["chmod", "a-x", running], output: nowhere, errors: nowhere)
      #expect(
        refusal { try run(["true"], output: .file(running), errors: .ofThisProcess) }
          == "cannot start true or open \(running): Text file busy: it is the file of its output that cannot be opened: that is a "
          + "program that runs, which fuser -v \(running) shows: give another file in output:, or end the program that "
          + "runs first")
      #expect(try program.howItEnded() == nil)
    }
  }

  /// Its program closes a folder beside its own output, which the system names to it. The text of an attempt is given by nothing else then, and that of an answer that was refused stands before it.
  @Test(
    .enabled(if: isNotRoot, "root may remove what is in every folder"), arguments: [true, false])
  func aFolderOfAnAttemptOrAnAnswerThatCannotBeRemovedIsNamedWithTheCommand(isAnAttempt: Bool)
    throws
  {
    func whatItHolds(_ folder: String) -> String {
      let command = "rm -rf \(folder) removes it, run as root where that is refused too"
      return isAnAttempt
        ? "what the program printed is in it: read it there, then \(command)"
        : "nothing in it is needed any more, and \(command)"
    }
    try inFolder { folder in
      let named = "\(folder)/named"
      let closing =
        #"d=$(dirname "$(readlink /proc/self/fd/2)"); echo "$d" > "$1"; mkdir "$d/in"; "#
        + #": > "$d/in/file"; chmod 500 "$d/in"; exit 3"#
      let words = ["sh", "-c", closing, "sh", named]
      let refused = try #require(
        refusal { if isAnAttempt { _ = try attempt(words) } else { _ = try answer(words) } })
      let left = try String(contentsOfFile: named, encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines)
      defer {
        unsafe chmod("\(left)/in", 0o700)
        try? FileManager.default.removeItem(atPath: left)
      }
      #expect(FileManager.default.fileExists(atPath: "\(left)/in/file"))
      // between the two stands Foundation's own description, whose parts are in another order each time
      let before =
        isAnAttempt
        ? "" : "\(Running.firstWords(of: words)) ended with exit status 3; it printed nothing; and "
      #expect(refused.hasPrefix("\(before)\(left) cannot be removed: "), "\(refused)")
      #expect(refused.hasSuffix(": \(whatItHolds(left))"), "\(refused)")
    }
  }
#endif

/// The start opens both pipes, and its program then cannot be run. By the time the library looks at the files nobody has
/// the other end of the first, for which an open that waits would hold it for good.
@Test func aRefusedStartIsNotHeldByAPipeWhoseOtherEndIsGone() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let (end, text) = try attempt(
      [
        try besideTheTests("signalled-program"),
        "starts-a-script-of-no-interpreter-whose-input-has-no-writer-left", file,
      ], stoppingAfter: secondsThatOnlyAFaultTakes)
    #expect(end == .exited(0))
    #expect(
      text.hasPrefix(
        "refused: cannot start \(file): No such file or directory: the program is there, but not what "
      ), "\(text)")
  }
}

/// The system keeps the end of no program then. In a process of its own, as what it does at a signal holds for all of it.
@Test(arguments: [true, false])
func aStartWhereTheEndsOfProgramsAreLostIsRefusedBeforeItsFilesAreEmptied(isIgnored: Bool) async {
  await #expect(processExitsWith: .success) { [isIgnored] in
    if isIgnored {
      _ = signal(SIGCHLD, SIG_IGN)
    } else {
      var action = sigaction()
      action.sa_flags = Int32(SA_NOCLDWAIT)
      try #require(unsafe sigaction(SIGCHLD, &action, nil) == 0)
    }
    try inFolder { folder in
      let output = "\(folder)/output"
      try Data("before".utf8).write(to: URL(fileURLWithPath: output))
      #expect(
        refusal { try run(["true"], output: .file(output), errors: .ofThisProcess) }
          == "cannot start true: this process ignores SIGCHLD, by itself or as it was started so, or has it handled with "
          + "SA_NOCLDWAIT, and the system keeps the end of no program for it then: call signal(SIGCHLD, SIG_DFL) before "
          + "the first program")
      #expect(try String(contentsOfFile: output, encoding: .utf8) == "before")
      _ = signal(SIGCHLD, SIG_DFL)
      try run(["true"], output: .file(output), errors: .ofThisProcess)
    }
  }
}

/// Where the errors' file is empty the output may say more. A path that is not from the root is told from there, as who reads
/// the refusal may be in another folder.
@Test func aRunsRefusalSaysWhichFileHoldsTheErrors() throws {
  try inFolder { folder in
    let (output, errors) = ("\(folder)/output", "\(folder)/errors")
    func refused(_ script: String, _ output: OutputDestination, _ errors: OutputDestination)
      -> String?
    {
      refusal { try run(["sh", "-c", script], output: output, errors: errors) }
    }
    #expect(
      refused("echo err >&2; exit 3", .file(output), .file(errors))
        == "sh -c echo err >&2; exit 3 ended with exit status 3; its errors went to \(errors)")
    #expect(
      refused("exit 3", .file(output), .file(errors))
        == "sh -c exit 3 ended with exit status 3; its errors went to \(errors), which holds nothing, and its output "
        + "to \(output)")
    #expect(
      refused("exit 3", .ofThisProcess, .file(errors))
        == "sh -c exit 3 ended with exit status 3; its errors went to \(errors), which holds nothing"
    )
    #expect(
      refused("echo out; kill -KILL $$", .file(output), .file(output))
        == "sh -c echo out; kill -KILL $$ ended with signal 9; its output and its errors went to \(output)"
    )
    #expect(
      refused("exit 3", .file(output), nowhere)
        == "sh -c exit 3 ended with exit status 3; its errors went to /dev/null, which keeps nothing, and its output to "
        + "\(output)")
    // whether anything was written there is not to be seen
    let pipe = "\(folder)/pipe"
    try #require(unsafe mkfifo(pipe, 0o600) == 0)
    let reader = unsafe open(pipe, O_RDONLY | O_NONBLOCK)
    defer { close(reader) }
    #expect(
      refused("exit 3", .file(output), .file(pipe))
        == "sh -c exit 3 ended with exit status 3; its errors went to \(pipe)")
    let here = FileManager.default.currentDirectoryPath
    let fromHere = here.split(separator: "/").map { _ in "../" }.joined() + errors.dropFirst()
    #expect(
      refused("exit 3", .ofThisProcess, .file(fromHere))
        == "sh -c exit 3 ended with exit status 3; its errors went to \(here)/\(fromHere), which holds nothing"
    )
    #expect(
      refused("exit 3", .file(output), .ofThisProcess) == "sh -c exit 3 ended with exit status 3")
  }
}

@Test func anAnswersRefusalSaysWhereTheProgramPrintedNothing() {
  #expect(
    refusal { _ = try answer(["sh", "-c", "echo; exit 3"]) }
      == "sh -c echo; exit 3 ended with exit status 3; it printed line ends alone")
  #expect(
    refusal { _ = try answer(["false"]) } == "false ended with exit status 1; it printed nothing")
}
