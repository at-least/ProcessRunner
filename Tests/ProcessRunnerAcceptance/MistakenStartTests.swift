import Foundation
import ProcessRunner
import Testing

// MARK: one file as input and as output

/// The system would empty the file as it opens it for the output, after it was opened as the input and before the program
/// reads it. By either link the path is another than the input's, and by its descriptor it is the input's in the program
/// alone.
@Test(
  arguments: ["its own path", "a link", "a hard link", "/dev/stdin", "/dev/fd/0"],
  [["output"], ["errors"], ["output", "errors"]])
func aProgramGivenItsInputsFileToWriteIsRefusedAndTheFileIsKept(by path: String, uses: [String])
  throws
{
  try inFolder { folder in
    let (names, link) = ("\(folder)/names.txt", "\(folder)/link")
    try Data("b\na\n".utf8).write(to: URL(fileURLWithPath: names))
    switch path {
    case "a link":
      try FileManager.default.createSymbolicLink(
        atPath: link, withDestinationPath: "names.txt")
    case "a hard link": try FileManager.default.linkItem(atPath: names, toPath: link)
    default: break
    }
    let written =
      switch path {
      case "its own path": names
      case "a link", "a hard link": link
      default: path
      }
    let refused = refusal {
      _ = try Running(
        ["sort"], input: names, output: uses.contains("output") ? .file(written) : nowhere,
        errors: uses.contains("errors") ? .file(written) : nowhere)
    }
    #expect(try String(contentsOfFile: names, encoding: .utf8) == "b\na\n")
    let asWritten = written == names ? "" : " (\(written))"
    let its = uses.map { "its \($0)\(asWritten)" }.joined(separator: " and ")
    // what a program had printed as it failed is not to stand in the place of what it reads, nor are its errors
    let onceDone = "in the place of \(names) once the program has ended with exit status 0"
    let mend =
      switch uses {
      case ["output"]: "give another file in output:, and put that \(onceDone)"
      case ["errors"]: "give another file in errors:"
      default:
        "give another file in output: and one of its own in errors:, and put that of output: alone \(onceDone)"
      }
    #expect(
      refused
        == "cannot start sort: its input and \(its) are one file, \(names), which the system empties before the "
        + "program reads it: \(mend)")
  }
}

/// The name of this process's output is that of the program's as its errors are opened, which is another file. In a process of
/// its own, as its output is the input here.
@Test func errorsThatNameTheOutputAreNotTakenForTheInputThatTheOutputOfThisProcessIs() async {
  await #expect(processExitsWith: .success) {
    try inFolder { folder in
      let (names, output) = ("\(folder)/names.txt", "\(folder)/output")
      try Data("b\na\n".utf8).write(to: URL(fileURLWithPath: names))
      let (own, itsInput) = (dup(1), unsafe open(names, O_WRONLY | O_APPEND))
      dup2(itsInput, 1)
      let refused = refusal {
        let end = try Running(
          ["sort"], input: names, output: .file(output), errors: .file("/dev/stdout")
        ).wait(stoppingAfter: secondsThatOnlyAFaultTakes)
        #expect(end == .exited(0))
      }
      dup2(own, 1)
      #expect(refused == nil)
      #expect(try String(contentsOfFile: output, encoding: .utf8) == "a\nb\n")
      #expect(try String(contentsOfFile: names, encoding: .utf8) == "b\na\n")
    }
  }
}

/// A device holds nothing to be emptied. Each open of the second makes a terminal, of which it is one end.
@Test(arguments: ["/dev/null", "/dev/ptmx"])
func aProgramReadsAndWritesTheOneFileWhereThatIsADevice(device: String) throws {
  let end = try Running(["true"], input: device, output: .file(device), errors: .file(device))
    .wait(stoppingAfter: secondsThatOnlyAFaultTakes)
  #expect(end == .exited(0))
}

// MARK: a NUL

private let endsAtANUL =
  "holds a NUL, a byte of 0, at which the system ends what it reads, and it would have read "
private let withoutTheNUL =
  "give it without the NUL. One is most often there where a text whose parts NULs divide, as find -print0 writes it, was "
  + "not split at them, or where a C string was read past its end"

/// The files would be opened, and the output emptied, before the program is run.
@Test func aWordThatHoldsANULIsRefusedAndNothingIsRunWithWhatStandsBeforeIt() throws {
  try inFolder { folder in
    let (kept, output) = ("\(folder)/kept", "\(folder)/output")
    for file in [kept, output] { try Data("before".utf8).write(to: URL(fileURLWithPath: file)) }
    let shown = "\(kept)\\0old"
    #expect(
      refusal {
        try run(["rm", "-f", "\(kept)\0old"], output: .file(output), errors: .ofThisProcess)
      }
        == "cannot start rm -f \(shown): word 3 of its words, \"\(shown)\", \(endsAtANUL)\"\(kept)\": \(withoutTheNUL)"
    )
    for file in [kept, output] {
      #expect(try String(contentsOfFile: file, encoding: .utf8) == "before")
    }
    #expect(
      refusal { try run(["true\0false"], output: nowhere, errors: nowhere) }
        == "cannot start true\\0false: word 1 of its words, \"true\\0false\", \(endsAtANUL)\"true\": \(withoutTheNUL)"
    )
  }
}

@Test(arguments: ["input", "output", "errors", "folder"])
func aPathThatHoldsANULIsRefusedAndTheOneBeforeItIsNeitherReadNorEmptied(use: String) throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    try Data("before".utf8).write(to: URL(fileURLWithPath: file))
    let before = use == "folder" ? folder : file
    let path = "\(before)\0old"
    let refused = refusal {
      let end = try Running(
        ["true"], in: use == "folder" ? path : nil, input: use == "input" ? path : "/dev/null",
        output: use == "output" ? .file(path) : nowhere,
        errors: use == "errors" ? .file(path) : nowhere
      ).wait()
      #expect(end == .exited(0))
    }
    let which =
      use == "folder"
      ? "the path of the folder it is to start in (in:)"
      : "the path of the file of its \(use) (\(use):)"
    #expect(
      refused
        == "cannot start true: \(which), \"\(before)\\0old\", \(endsAtANUL)\"\(before)\": \(withoutTheNUL)"
    )
    #expect(try String(contentsOfFile: file, encoding: .utf8) == "before")
  }
}

/// A value may be a secret, so the refusal shows none of it.
@Test func aVariableThatHoldsANULIsRefusedAndItsValueIsNotShown() {
  for (environment, which) in [
    (
      ProgramEnvironment.ofThisProcess(adding: ["A": "1", "TOKEN": "sécret\0rest"]),
      "the value of its variable TOKEN \(endsAtANUL)the first 7 bytes of it. The value is not shown, as it may be a secret"
    ),
    (
      .only(["A\0B": "1", "PATH": "/usr/bin:/bin"]),
      "the name of its variable \"A\\0B\" \(endsAtANUL)\"A\", and none of its value"
    ),
  ] {
    #expect(
      refusal { try run(["true"], environment: environment, output: nowhere, errors: nowhere) }
        == "cannot start true: \(which): \(withoutTheNUL)")
  }
}

// MARK: the names of variables

/// The second "=" stands with a mark behind it, with which it is one character of Swift's.
@Test func aVariableWhoseNameTheSystemWouldReadAsAnotherIsRefusedWithTheNameAsGiven() {
  func said(of name: String, _ read: String, _ behind: String) -> String {
    "cannot start true: the name of a variable given in environment: is \"\(name)\", which holds \"=\", at which the system "
      + "ends a name: it would have read the variable \"\(read)\", its value beginning with \"\(behind)=\": give a name "
      + "without \"=\", and as its value what is to stand behind that"
  }
  for (name, wanted) in [
    ("A=B", said(of: "A=B", "A", "B")), ("A=\u{301}B", said(of: "A=\u{301}B", "A", "\u{301}B")),
    ("=A", said(of: "=A", "", "A")),
    (
      "",
      "cannot start true: the name of a variable given in environment: is empty, and the system would have read no variable "
        + "of it: give the variable a name, or leave it out"
    ),
  ] {
    for environment in [
      ProgramEnvironment.ofThisProcess(adding: [name: "1"]),
      .only([name: "1", "PATH": "/usr/bin:/bin"]),
    ] {
      #expect(
        refusal { try run(["true"], environment: environment, output: nowhere, errors: nowhere) }
          == wanted)
    }
  }
}

/// Whoever starts a process may give it an entry with nothing before its "=", and one with no "=" at all: nobody who starts
/// a program from there has written it. A program has the first as this process does, also where it is handed on by `.only`.
@Test func aProcessThatWasGivenAVariableOfNoNameStartsItsProgramsWithIt() throws {
  try inFolder { folder in
    let program = try besideTheTests("signalled-program")
    let output = "\(folder)/output"
    let words = unsafe [strdup(program), strdup("starts-env-with-its-own-variables"), nil]
    let variables = unsafe [
      strdup("=odd=1"), strdup("no equals sign"), strdup("PATH=/usr/bin:/bin"), nil,
    ]
    defer { for unsafe text in unsafe words + variables { unsafe free(text) } }
    #if canImport(Darwin)
      var actions: posix_spawn_file_actions_t?
    #else
      var actions = unsafe posix_spawn_file_actions_t()
    #endif
    unsafe posix_spawn_file_actions_init(&actions)
    defer { unsafe posix_spawn_file_actions_destroy(&actions) }
    unsafe posix_spawn_file_actions_addopen(&actions, 1, output, O_WRONLY | O_CREAT, 0o600)
    var pid = pid_t()
    try #require(unsafe posix_spawn(&pid, program, &actions, nil, words, variables) == 0)
    try #require(waitpid(pid, nil, 0) == pid)
    let text = try String(contentsOfFile: output, encoding: .utf8)
    #expect(
      text
        == "with its own: =odd=1\nwith A over them: =odd=1 A=1\nwith those alone: =odd=1\nthe work went on\ncleaned up\n"
    )
  }
}

// MARK: sorted

/// `env` prints them as it was given them. One run in 20! would find them in this order by chance.
@Test func aProgramIsGivenItsVariablesSortedByTheirNames() throws {
  let names = (1...20).map { "V\($0)" }
  let variables = Dictionary(uniqueKeysWithValues: names.map { ($0, "1") })
  let printed = try answer(["/usr/bin/env"], environment: .only(variables))
  #expect(printed.split(separator: "\n").map(String.init) == names.sorted().map { "\($0)=1" })
}

// MARK: by bytes

/// What stands behind the "/" and behind the ":" is a mark that is one character of Swift's with it.
@Test func aProgramIsStartedByAPathWhoseSlashHasACombiningMarkBehindIt() throws {
  try inFolder { folder in
    let (tool, itsFolder) = ("\u{301}tool", "\u{301}bin")
    for name in ["bin", itsFolder] {
      try run(["mkdir", "\(folder)/\(name)"], output: nowhere, errors: .ofThisProcess)
      try makeFileThatRuns("\(folder)/\(name)/\(tool)", holding: "#!/bin/sh\necho ran\n")
    }
    #expect(try answer(["bin/\(tool)"], in: folder) == "ran")
    let itsPath = ProgramEnvironment.only(["PATH": "/no-such-folder-of-the-tests:\(itsFolder)"])
    #expect(try answer([tool], in: folder, environment: itsPath) == "ran")
  }
}

/// It holds a quote and a "/", each with such a mark behind it. The command makes that folder and no other.
@Test func aCommandOfARefusalNamesByOneWordAPathWhoseQuoteHasACombiningMarkBehindIt() throws {
  try inFolder { folder in
    let missing = "\(folder)/it'\u{301}s none; echo '\u{301}/\u{301}deeper"
    let output = "\(missing)/output"
    let refused = try #require(
      refusal { try run(["true"], output: .file(output), errors: nowhere) })
    let command = try #require(
      refused.firstMatch(of: /as by (mkdir -p .+), or give another file/)?.output.1, "\(refused)")
    try run(["sh", "-c", String(command)], output: nowhere, errors: .ofThisProcess)
    try run(["true"], output: .file(output), errors: nowhere)
  }
}

/// An Arabic number sign is one character with the "/" behind it.
@Test func anInputOfAFolderIsNamedAsOneAlsoWhereItsLastSlashIsOneCharacterWithWhatIsBeforeIt()
  throws
{
  try inFolder { folder in
    let input = "\(folder)/missing\u{600}/"
    #expect(
      refusal { _ = try Running(["true"], input: input, output: nowhere, errors: nowhere) }
        == "cannot start true or open \(input): No such file or directory: it is the file of its input that cannot be "
        + "opened: that path is one of a folder, not of a file: give another file in input:")
  }
}

// MARK: a refused start and its files

/// As the words at `Running.init` say. The first is refused by this library, and each other by the system: at the program, at
/// the folder, and at the errors and the input, which it opens last and first.
@Test
func aStartThatTheSystemRefusesHasEmptiedTheFilesBeforeTheCauseAndOneThatTheLibraryRefusesNone()
  throws
{
  try inFolder { folder in
    let (output, errors) = ("\(folder)/output", "\(folder)/errors")
    let tool = "\(folder)/tool"
    try makeFileThatRuns(tool, holding: "#!/no-such-folder-of-the-tests/sh\n")
    func left(by start: () throws -> Void) throws -> [String] {
      for file in [output, errors] {
        try Data("before".utf8).write(to: URL(fileURLWithPath: file))
      }
      #expect(throws: Refused.self) { try start() }
      return try [output, errors].map { try String(contentsOfFile: $0, encoding: .utf8) }
    }
    #expect(
      try left {
        try run(["\(folder)/none"], output: .file(output), errors: .file(errors))
      } == ["before", "before"])
    #expect(
      try left { try run([tool], output: .file(output), errors: .file(errors)) } == ["", ""])
    // root may enter it
    if isNotRoot {
      let closed = "\(folder)/closed"
      try FileManager.default.createDirectory(atPath: closed, withIntermediateDirectories: false)
      try #require(unsafe chmod(closed, 0) == 0)
      // so that it can be removed with the folder it is in
      defer { unsafe chmod(closed, 0o700) }
      #expect(
        try left { try run(["true"], in: closed, output: .file(output), errors: .file(errors)) }
          == ["", ""])
    }
    #expect(
      try left {
        try run(["true"], output: .file(output), errors: .file("\(folder)/none/errors"))
      } == ["", "before"])
    #expect(
      try left {
        _ = try Running(
          ["true"], input: "\(folder)/none", output: .file(output), errors: .file(errors))
      } == ["before", "before"])
  }
}

/// The start holds at its errors, a pipe that nobody reads yet, with its output emptied by then: what another program writes
/// there is written now, and then the pipe is read, so that the start goes on, is refused and looks for the cause. In a
/// process of its own, as a start that holds keeps every other of the process waiting.
@Test func aRefusedStartLeavesWhatAnotherProgramWroteIntoItsOutputSinceItWasEmptied() async {
  await #expect(processExitsWith: .success) {
    try inFolder { folder in
      let (output, errors) = ("\(folder)/output", "\(folder)/errors")
      let tool = "\(folder)/tool"
      try makeFileThatRuns(tool, holding: "#!/no-such-folder-of-the-tests/sh\n")
      try Data("before".utf8).write(to: URL(fileURLWithPath: output))
      try #require(unsafe mkfifo(errors, 0o600) == 0)
      Thread {
        var status = stat()
        while unsafe stat(output, &status) == 0, status.st_size > 0 { usleep(1_000) }
        let written = unsafe open(output, O_WRONLY | O_APPEND)
        _ = unsafe write(written, "meanwhile", 9)
        close(written)
        // kept open, as the look for the cause opens it too
        _ = unsafe open(errors, O_RDONLY)
      }.start()
      let refused = refusal {
        try run([tool], output: .file(output), errors: .file(errors))
      }
      #expect(
        refused?.hasPrefix(
          "cannot start \(tool): No such file or directory: the program is there, but not what ")
          == true)
      #expect(try String(contentsOfFile: output, encoding: .utf8) == "meanwhile")
    }
  }
}
