import Foundation
import SharedByTheTests
import Testing

@testable import ProcessRunner

#if canImport(Darwin)
  /// No public header declares them, and where they are not found the variables of this process are read with no lock.
  @Test(arguments: ["environ_lock_np", "environ_unlock_np"])
  func macOSHasTheLockThatSetenvHolds(name: String) {
    #expect(unsafe dlsym(dlopen(nil, RTLD_NOW), name) != nil)
  }
#endif

/// What the library looks for the cause of a refused start by. Where a system does not do so, a refusal of a file that cannot
/// be opened names the program.
@Test func theSystemOpensTheFilesOfAStartBeforeItRefusesAProgramWhosePathIsTooLong() throws {
  try inFolder { folder in
    let tooLong = "/" + String(repeating: "a", count: Int(PATH_MAX))
    func errorOfAStart(writingTo file: String) -> Int32 {
      #if canImport(Darwin)
        var actions: posix_spawn_file_actions_t?
      #else
        var actions = unsafe posix_spawn_file_actions_t()
      #endif
      unsafe posix_spawn_file_actions_init(&actions)
      defer { unsafe posix_spawn_file_actions_destroy(&actions) }
      unsafe posix_spawn_file_actions_addopen(&actions, 1, file, O_WRONLY | O_CREAT, 0o600)
      var none: [UnsafeMutablePointer<CChar>?] = unsafe [nil]
      var started = pid_t()
      return unsafe posix_spawn(&started, tooLong, &actions, nil, &none, &none)
    }
    let orItDoesNot =
      "this system refuses the path before it opens the files: RefusedStart has to look for the cause by another program"
    #expect(errorOfAStart(writingTo: "\(folder)/none/file") == ENOENT, "\(orItDoesNot)")
    #expect(errorOfAStart(writingTo: "\(folder)/file") == ENAMETOOLONG)
    #expect(FileManager.default.fileExists(atPath: "\(folder)/file"), "\(orItDoesNot)")
  }
}

/// As one that a program has printed `text` into.
private func inAFile(holding text: String, _ work: (PrintedFile) throws -> Void) throws {
  let path = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)")
  let file = try PrintedFile(making: path.path, for: [.output], bound: programOutputBound)
  defer { try? FileManager.default.removeItem(at: path) }
  try Data(text.utf8).write(to: path)
  try work(file)
}

/// It would print into another file than the one that is read.
@Test func aStartMakesNoFileWhereThatOfThisLibraryIsGone() throws {
  let path = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)"
  ).path
  try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(atPath: path) }
  let refused = #expect(throws: Refused.self) {
    _ = try Running(
      ["true"], in: nil, environment: .ofThisProcess(), input: "/dev/null",
      output: .file("\(path)/output"),
      errors: .file("/dev/null"), atASignal: .endsAsWork, scratch: path)
  }
  #expect(
    refused?.description.hasPrefix(
      "cannot start true or open \(path)/output: No such file or directory: it is the file of its output that cannot be opened, "
        + "which this library makes in the temporary folder: ") == true)
  #expect(!FileManager.default.fileExists(atPath: "\(path)/output"))
}

/// A file is read in parts of 64 KiB, which begin within a character here: the "a" at the start of the file has each of the "é"
/// begin at an odd place. What stands behind `upTo` was printed after the program's end, or is past its bound.
@Test func aTextReadInPartsIsAsTheFileHasItUpToThePlaceThatIsAskedFor() throws {
  let printed = "a" + String(repeating: "é", count: 100_000)
  try inAFile(holding: printed + "printed later") { file in
    let upToThePlace = try file.text(upTo: printed.utf8.count, isToShow: false).text
    #expect(upToThePlace == printed)
  }
}

/// The size is what the file held at the program's end: a part of that is not given as the whole.
@Test(arguments: ["", "a\n", String(repeating: "a", count: 200_000)])
func aTextOfWhichThereIsLessThanAtTheProgramsEndIsNotGiven(printed: String) throws {
  try inAFile(holding: printed) { file in
    let size = printed.utf8.count
    var found = "gave a text"
    do throws(BytesNotGiven) { _ = try file.text(upTo: size + 1, isToShow: false) } catch {
      if case .shorter(now: size) = error { return }
      found = "threw \(error)"
    }
    Issue.record(
      "text(upTo: \(size + 1), isToShow: false) of a file that holds \(bytes(size)) was to throw \(BytesNotGiven.shorter(now: size)), and \(found)"
    )
  }
}

/// The system refused the size, and nothing says that something made the file shorter.
@Test func anEndOfAFileWhoseSizeTheSystemRefusesIsNotTakenForAFileMadeShorter() {
  let refused = BytesNotGiven(atItsEnd: 5) { () throws(FileNotRead) in throw FileNotRead(error: EIO)
  }
  #expect("\(refused)" == "\(BytesNotGiven.notRead(FileNotRead(error: EIO)))")
  // what was printed since the read is behind that place
  for (size, now) in [(3, 3), (5, 5), (8, 5)] {
    let shorter = BytesNotGiven(atItsEnd: 5) { () throws(FileNotRead) in size }
    #expect("\(shorter)" == "\(BytesNotGiven.shorter(now: now))")
  }
}

/// This process has closed its input, whose number the file gets first, and may have no other. In a process of its own, as it changes both.
@Test func aFileThatCannotBeMovedFromTheNumberOfAClosedInputIsRefusedAsNoneIsLeftToOpen() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        let path = FileManager.default.temporaryDirectory.appending(
          path: "process-runner-tests-\(UUID().uuidString)"
        ).path
        defer { try? FileManager.default.removeItem(atPath: path) }
        let own = dup(0)
        let refused = try LimitOfThisProcess.ofOpenFiles.whileLowered(to: 3) {
          close(0)
          defer { dup2(own, 0) }
          return #expect(throws: FileNotRead.self) {
            try PrintedFile(making: path, for: [.output], bound: programOutputBound)
          }
        }
        #expect(refused?.error == EMFILE)
        #expect(
          RefusedStart(
            words: ["tool"], program: "", folder: nil, steps: [], error: try #require(refused).error
          ).refusal(toOpen: FileOfAStart(use: .output, path: path, isOfThisLibrary: true))
            .description
            == "cannot start tool: Too many open files: no file is left to open. Close files that this process holds open, or raise its "
            + "limit of open files (ulimit -n), before this start")
      })
  }
}

/// What Swift takes for a line end, or for one character with it, stays: a form feed, U+2028, a "\r" with no "\n" behind it.
@Test(arguments: [
  ("a", "a"), ("a\n", "a"), ("a\r\n", "a"), ("a\n\r\n\n", "a"), ("\n", ""), ("\r\n\r\n", ""),
  ("", ""),
  ("a\nb\n", "a\nb"), ("a\r", "a\r"), ("a\r\r\n", "a\r"), ("a\n\r", "a\n\r"), ("a \n", "a "),
  ("a\u{c}\n", "a\u{c}"), ("a\u{b}", "a\u{b}"), ("a\u{85}\n", "a\u{85}"),
  ("a\u{2028}\n", "a\u{2028}"),
  ("a\n\u{301}", "a\n\u{301}"),
])
func ofTheEndOfATextItsLineEndsAloneGo(printed: String, given: String) throws {
  try inAFile(holding: printed) { file in
    let read = try file.text(upTo: printed.utf8.count, isToShow: false).text
    // by bytes, as "\r\n" is one character to Swift
    #expect(Array(read.utf8) == Array(given.utf8))
  }
}

/// Has run a program that printed `printed` to its output and as much to its errors, and ended with `status`.
private func havingPrinted(
  _ printed: String, status: Int32, inOneFile isInOneFile: Bool = false,
  _ work: (Printed, _ folder: String) throws -> Void
) throws {
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)"
  ).path
  try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(atPath: folder) }
  try work(
    try Printed(
      by: [
        "sh", "-c", #"printf %s "$1"; printf %s "$1" >&2; exit "$2""#, "sh", printed, "\(status)",
      ],
      in: nil, environment: .ofThisProcess(), input: "/dev/null", isInOneFile: isInOneFile,
      isRefusedForItsFailure: false,
      outputUpTo: programOutputBound, stoppingAfter: programTimeBound, atASignal: .endsAsWork,
      scratch: folder), folder)
}

/// It is made shorter between the program's end and the read, as by what the program left running.
@Test(arguments: [0, 3])
func aTextMadeShorterAfterTheProgramsEndIsRefusedWithBothSizes(left: Int) throws {
  let causeAndMend =
    "something that the program left running made the file shorter, and a part of it is not given as the whole: have the "
    + "program wait for what it starts before it ends, or have that write elsewhere, as by > /dev/null 2>&1"
  for (use, isInOneFile, its) in [
    (FileOfAStart.Use.output, false, "its output held 7 bytes as it ended, and holds \(left) now"),
    (.errors, false, "its errors held 7 bytes as it ended, and hold \(left) now"),
    (
      .output, true,
      "its output and its errors together held 14 bytes as it ended, and hold \(left) now"
    ),
  ] {
    try havingPrinted("printed", status: 0, inOneFile: isInOneFile) { printed, folder in
      let status = unsafe truncate("\(folder)/\(use.rawValue)", off_t(left))
      try #require(status == 0)
      let refused = #expect(throws: Refused.self) { try printed.textToShow(of: use) }
      #expect(
        refused?.description
          == "\(Running.firstWords(of: printed.words)) ended with exit status 0, but \(its): \(causeAndMend)"
      )
      #expect(refused?.end == nil)
      #expect(refused?.endThatIsNotTheCause == .exited(0))
    }
  }
}

/// What is shown is what the program itself had printed: something that it left running writes to its errors after its end.
@Test func theLastLinesAreThoseOfTheProgramsEnd() throws {
  let lines = (1...50).map { "line \($0)" }.joined(separator: "\n")
  try havingPrinted(lines, status: 3) { printed, folder in
    let errors = try FileHandle(forWritingTo: URL(fileURLWithPath: "\(folder)/errors"))
    try errors.seekToEnd()
    try errors.write(contentsOf: Data("\nprinted later".utf8))
    try errors.close()
    let shown = (11...50).map { "line \($0)" }.joined(separator: "\n")
    let said = try printed.lastLines(of: .errors)
    #expect(
      said
        == "(the first 71 of the 390 bytes of its errors are left out, which are the first 10 of 50 lines)\n\(shown)"
    )
  }
  // and none, where the program itself had printed none: its output is shown in their place then
  try havingPrinted("", status: 3) { printed, folder in
    try Data("printed later".utf8).write(to: URL(fileURLWithPath: "\(folder)/errors"))
    let said = try printed.lastLines(of: .errors)
    #expect(said == nil)
  }
}

/// For a reader, who has more of what is there than of nothing.
@Test(arguments: [(0, nil), (3, "pri")])
func theLastLinesOfAFileMadeShorterAreWhatIsThere(left: Int, shown: String?) throws {
  try havingPrinted("printed", status: 3) { printed, folder in
    let status = unsafe truncate("\(folder)/errors", off_t(left))
    try #require(status == 0)
    let said = try printed.lastLines(of: .errors)
    #expect(said == shown)
  }
}

/// None is made a path from the root, as the folder that it is read in may have none.
@Test func aProgramsCandidatesFollowThePATHAndEachIsAsTheSystemReadsItInTheFolderItStartsIn() {
  #expect(candidates("tool/x", on: "/two") == ["tool/x"])
  #expect(candidates("./x", on: "/two") == ["./x"])
  #expect(candidates("/a/x", on: "/two") == ["/a/x"])
  #expect(candidates("tool", on: "one:/two:") == ["one/tool", "/two/tool", "./tool"])
}

@Test func whatAProgramReadsInTheFolderItStartsInIsLookedForInThatOne() {
  #expect(asReadHere("one/tool", in: nil) == "one/tool")
  #expect(asReadHere("one/tool", in: "sub") == "sub/one/tool")
  #expect(asReadHere("one/tool", in: "/there") == "/there/one/tool")
  #expect(asReadHere("/two/tool", in: "sub") == "/two/tool")
}

/// The system reads bytes, and Swift's characters may be of several: a mark with a combining one behind it is another, and so
/// is one behind an Arabic number sign. No test may make a file whose path begins so.
@Test func aSlashAndAColonAreSeenWhateverStandsBesideThem() {
  #expect(
    candidates("\u{301}tool", on: "/one:\u{301}two") == [
      "/one/\u{301}tool", "\u{301}two/\u{301}tool",
    ])
  #expect(candidates("bin/\u{301}tool", on: "/one") == ["bin/\u{301}tool"])
  #expect(candidates("bin\u{600}/tool", on: "/one") == ["bin\u{600}/tool"])
  #expect(asReadHere("/\u{301}tool", in: "sub") == "/\u{301}tool")
  #expect(fromTheRoot("/\u{301}tool") == "/\u{301}tool")
  #expect(readInAFolderWithNoPath("/\u{301}tool", whereThatIsThere: "") == nil)
}

@Test(arguments: ["it's", "'\u{301}; echo more", "\u{600}'; echo more", "'", "a b\u{301}", "\r\n"])
func aPathIsOneWordOfAShellAsARefusalShowsIt(path: String) throws {
  let read = try attempt(["sh", "-c", "printf '<%s>' \(quotedForAShell(path))"])
  #expect(read.end == .exited(0))
  // by its bytes, as two strings may be equal to Swift that a system tells apart
  #expect(Array(read.output.utf8) == Array("<\(path)>".utf8))
}

/// The system is asked by opening the name, as what a start is refused for rests on the same: one that is opened and not seen would have
/// the file of the input emptied, and one that is seen and not opened would be told as a descriptor that is closed.
@Test func aNameIsTakenForOneOfADescriptorWhereTheSystemOpensItByThat() throws {
  let held = unsafe open("/dev/null", O_RDWR | O_CLOEXEC)
  try #require(held > 0)
  defer { close(held) }
  let names = [
    "\(held)", "0\(held)", "00\(held)", "+\(held)", "-\(held)", "-1", "\(held) ", "\(held)a", "",
  ]
  #if os(Linux)
    let folders = ["/dev/fd/", "/proc/self/fd/"]
  #else
    let folders = ["/dev/fd/"]
  #endif
  for path in folders.flatMap({ folder in names.map { folder + $0 } }) {
    let opened = unsafe open(path, O_RDWR | O_CLOEXEC)
    if opened != -1 { close(opened) }
    #expect(path.descriptorItNames == (opened == -1 ? nil : held), "\(path)")
  }
}

/// "-x" is one word already, but one that each command takes for its options.
@Test(arguments: [
  ("", "<>"), ("-x", "<./-x>"), ("-it's here/x", "<./-it's here/x>"), ("--", "<./-->"),
  ("a/-x", "<a/-x>"), ("/-x", "</-x>"),
])
func aPathIsNoOptionOfTheCommandThatARefusalShowsItIn(path: String, read: String) throws {
  let printed = try answer(["sh", "-c", "printf '<%s>' \(quotedForAShell(path))"])
  #expect(printed == read)
}

/// What it says of a program that the system refused with EPERM, which no program at hand is refused with.
private func refusalWithEPERM(output: OutputDestination, errors: OutputDestination) -> String {
  RefusedStart(
    words: ["tool"], program: "/bin/sh", folder: nil,
    steps: StepOfAStart.all(input: "/dev/null", output: output, errors: errors, folder: nil),
    error: EPERM
  ).refusal().description
}

private let causeNotKnown =
  "what mends it is not known here. Look at the program with ls -l /bin/sh and file /bin/sh, at whether "
private let manual = "at what the system's manual says of this error (man 2 execve)"

/// What it says of a file at `path` that holds something though it was to be emptied.
private func refusalOfOneOfTwoCauses(_ path: String, as use: String) -> String {
  let file = quotedForAShell(path)
  #if canImport(Darwin)
    let (showsIt, whoWrites) = ("ls -lO \(file) shows uappnd or sappnd for it", "lsof \(file)")
  #else
    let (showsIt, whoWrites) = (
      "lsattr \(file) shows an a for it",
      "fuser -v \(file) (of the package psmisc on Debian and Ubuntu)"
    )
  #endif
  return
    "cannot start tool or open \(path): Operation not permitted: it has one of two causes, and which one is not "
    + "known here. Either the file of its \(use) may be opened and not be emptied, as one that may only be appended to "
    + "(\(showsIt)): in the code of this call, give \(use): another file. Or the system refused the program, and something has written to that "
    + "file since this start emptied it: look at the program with ls -l /bin/sh and file /bin/sh, \(manual), and at who "
    + "writes to the file with \(whoWrites)"
}

/// The system says the same of a file that may not be emptied. Something written to the output since the start emptied it
/// looks the same, so neither is said to be the cause.
@Test(arguments: ["output", "errors"])
func aFileThatHoldsSomethingAfterAStartRefusedWithEPERMIsNamedAsOneOfTwoCauses(use: String) throws {
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: folder) }
  let (written, empty) = (
    folder.appending(path: "it's written").path, folder.appending(path: "empty").path
  )
  try Data("since".utf8).write(to: URL(fileURLWithPath: written))
  try Data().write(to: URL(fileURLWithPath: empty))
  #expect(
    refusalWithEPERM(
      output: .file(use == "output" ? written : empty),
      errors: .file(use == "output" ? empty : written))
      == refusalOfOneOfTwoCauses(written, as: use))
  let textOfWritten = try String(contentsOfFile: written, encoding: .utf8)
  #expect(textOfWritten == "since")
  // no file holds anything where nothing was written since
  #expect(
    refusalWithEPERM(output: .file(empty), errors: .file(empty))
      == "cannot start tool: Operation not permitted: \(causeNotKnown)\(quotedForAShell(empty)) and "
      + "\(quotedForAShell(empty)) may be emptied and written, and \(manual)")
}

/// The start may have been refused at the output, as one that may only be appended to and holds nothing: it came to no errors
/// file then, and the look, which opens the output without emptying it, is not to make one.
@Test func aLookAfterAStartRefusedWithEPERMMakesNoErrorsFileThatTheStartMayNotHaveComeTo() throws {
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: folder) }
  let (output, errors) = (
    folder.appending(path: "output").path, folder.appending(path: "errors").path
  )
  try Data().write(to: URL(fileURLWithPath: output))
  #expect(
    refusalWithEPERM(output: .file(output), errors: .file(errors))
      == "cannot start tool: Operation not permitted: \(causeNotKnown)\(quotedForAShell(output)) and "
      + "\(quotedForAShell(errors)) may be emptied and written, and \(manual)")
  #expect(!FileManager.default.fileExists(atPath: errors))
}

/// A device has nothing to empty, so the start came to the errors file, and the look does too. That one can be made here, which
/// shows that the look was there: one that cannot be, for EPERM, takes root on Linux.
@Test func aLookAfterAStartRefusedWithEPERMComesToTheErrorsFileWhereTheOutputIsADevice() throws {
  let errors = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)"
  ).path
  defer { try? FileManager.default.removeItem(atPath: errors) }
  _ = refusalWithEPERM(output: .file("/dev/null"), errors: .file(errors))
  #expect(FileManager.default.fileExists(atPath: errors))
}

/// Does the work with a file that holds text as this process's own `descriptor`: in a process of its own, as it changes that.
private func havingAFileOfTextAsItsOwn(_ descriptor: Int32, _ work: () throws -> Void) throws {
  let file = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)")
  try Data("of this process".utf8).write(to: file)
  defer { try? FileManager.default.removeItem(at: file) }
  let (own, opened) = (dup(descriptor), unsafe open(file.path, O_RDWR | O_APPEND))
  try #require(own != -1)
  try #require(opened != -1)
  dup2(opened, descriptor)
  defer { dup2(own, descriptor) }
  try work()
}

/// The program has another file by that name than this process, whose own output holds text: /dev/null, which its output goes to.
@Test func aFileNamedByItsDescriptorIsNotTakenForOneThatWasNotEmptied() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        var refused = ""
        try havingAFileOfTextAsItsOwn(1) {
          refused = refusalWithEPERM(output: .file("/dev/null"), errors: .file("/dev/stdout"))
        }
        #expect(
          refused
            == "cannot start tool: Operation not permitted: \(causeNotKnown)/dev/null and /dev/stdout may be emptied and "
            + "written, and \(manual)")
      })
  }
}

/// The program has this process's own output, and so the very file that holds text. macOS empties none by such a name.
@Test func aFileOfThisProcessNamedByItsDescriptorIsNamedWhereItWasNotEmptied() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        var refused = ""
        try havingAFileOfTextAsItsOwn(1) {
          refused = refusalWithEPERM(output: .ofThisProcess, errors: .file("/dev/stdout"))
        }
        #if canImport(Darwin)
          let wanted =
            "cannot start tool: Operation not permitted: \(causeNotKnown)/dev/stdout may be emptied and written, and "
            + manual
        #else
          let wanted =
            refusalOfOneOfTwoCauses("/dev/stdout", as: "errors")
            + ". Where these commands are run, /dev/stdout names another file than in the program: give them the path of the file that the "
            + "program has there"
        #endif
        #expect(refused == wanted)
      })
  }
}

#if os(Linux)
  /// The output is the program's own input, /dev/null, and a regular file by that name in this process alone. That the errors file is
  /// made shows that the look came to it. On macOS a start empties nothing by such a name, and the look never stops at one.
  @Test func aLookAfterAStartRefusedWithEPERMComesPastAnOutputThatIsAFileInThisProcessAlone() async
  {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          let errors = FileManager.default.temporaryDirectory.appending(
            path: "process-runner-tests-\(UUID().uuidString)"
          ).path
          defer { try? FileManager.default.removeItem(atPath: errors) }
          try havingAFileOfTextAsItsOwn(0) {
            _ = refusalWithEPERM(output: .file("/dev/stdin"), errors: .file(errors))
          }
          #expect(FileManager.default.fileExists(atPath: errors))
        })
    }
  }
#endif

/// Of no start of a test, as none can have the system refuse it a process for its memory. No look is made for a cause among the files.
@Test func aStartForWhichTheSystemHasTooLittleMemorySaysSoAndMakesNoFile() {
  let errors = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)"
  ).path
  defer { try? FileManager.default.removeItem(atPath: errors) }
  #expect(
    RefusedStart(
      words: ["tool"], program: "/bin/sh", folder: nil,
      steps: StepOfAStart.all(
        input: "/dev/null", output: .file("/dev/null"), errors: .file(errors), folder: nil),
      error: ENOMEM
    ).refusal().description
      == "cannot start tool: \(unsafe String(cString: strerror(ENOMEM))): the system has too little memory for one more process: "
      + "end what holds much of it, or start the program where there is more")
  #expect(!FileManager.default.fileExists(atPath: errors))
}

/// As one that was removed after the look for the program. No right is missing, so that none is to be given.
@Test func aFolderThatCannotBeEnteredForAnotherCauseThanItsRightsIsToBeLookedAt() {
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)"
  ).path
  #expect(
    RefusedStart(
      words: ["tool"], program: "/bin/sh", folder: folder,
      steps: StepOfAStart.all(
        input: "/dev/null", output: .file("/dev/null"), errors: .file("/dev/null"), folder: folder),
      error: ENOENT
    ).refusal().description
      == "cannot start tool in \(folder): No such file or directory: it is the folder it is to start in that this process cannot "
      + "enter: look at it with ls -ld \(quotedForAShell(folder)), or, in the code of this call, give in: another folder"
  )
}

/// The first of each two is one letter, and the second an "e" and a mark, which Swift takes for the same text.
@Test func whatHoldsNamesValuesOrPathsIsComparedByTheirBytes() {
  let (one, two) = ("\u{e9}", "e\u{301}")
  typealias Environment = ProgramEnvironment
  for (first, second) in [
    (Environment.only([one: "1"]), Environment.only([two: "1"])),
    (.only(["A": one]), .only(["A": two])),
    (.ofThisProcess(adding: [one: "1"]), .ofThisProcess(adding: [two: "1"])),
    (.ofThisProcess(adding: ["A": one]), .ofThisProcess(adding: ["A": two])),
    (.ofThisProcess(leavingOut: [one]), .ofThisProcess(leavingOut: [two])),
    // in its order, and as often as it is named
    (.ofThisProcess(leavingOut: ["A", "B"]), .ofThisProcess(leavingOut: ["B", "A"])),
    (.ofThisProcess(leavingOut: ["A"]), .ofThisProcess(leavingOut: ["A", "A"])),
    (.only(["A": "1"]), .only(["A": "1", "B": "2"])), (.only([:]), .ofThisProcess()),
  ] {
    #expect(first != second)
    #expect(first == first)
    #expect(second == second)
  }
  #expect(Environment.only(["A": "1", "B": "2"]) == .only(["B": "2", "A": "1"]))
  #expect(OutputDestination.file(one) != .file(two))
  #expect(OutputDestination.file(two) == .file(two))
  #expect(OutputDestination.file(one) != .ofThisProcess)
  #expect(OutputDestination.ofThisProcess == .ofThisProcess)
  let found = Refused.NotOnThePath(program: one, path: one)
  #expect(found == found)
  #expect(found != Refused.NotOnThePath(program: two, path: one))
  #expect(found != Refused.NotOnThePath(program: one, path: two))
}

/// A turn that is over does not end the wait.
@Test func aWaitWithNoBoundOutlastsATurnOfItsOwn() throws {
  let program = try Running(
    ["sh", "-c", "sleep \(1.5 * (Running.timeOfATurn / .seconds(1))); exit 4"],
    output: .ofThisProcess,
    errors: .ofThisProcess)
  let itsEnd = try program.waitWithNoBound()
  #expect(itsEnd == .exited(4))
}

/// A time that was measured is said to the thousandth of a second; one shorter than that is said whole, and not as none.
@Test func aTimeIsWrittenAsAPersonWritesIt() {
  let said: [(Duration, String)] = [
    (.seconds(3600), "3600 s"), (.milliseconds(500), "0.5 s"), (.seconds(1.5), "1.5 s"),
    (.zero, "0 s"),
    (.milliseconds(50), "0.05 s"), (.milliseconds(1), "0.001 s"),
    (.nanoseconds(12_345_678_901), "12.346 s"),
    (.nanoseconds(1_999_999_999), "2 s"), (.microseconds(200), "0.0002 s"), (.seconds(-1), "-1 s"),
    (.milliseconds(-1500), "-1.5 s"), (.seconds(Int64.max), "9223372036854775807 s"),
  ]
  #expect(said.map { $0.0.inWords } == said.map(\.1))
}

/// The interpreter would take it for one of its options. No path from the root begins so, and one is given wherever this
/// process has a folder with a path: so this one runs in a folder that was removed.
@Test func aPathThatBeginsWithAHyphenIsGivenToAnInterpreterAfterDotSlash() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        try inFolderThatWasRemoved {
          let said = RefusedStart(
            words: ["-folder/text"], program: "-folder/text", folder: nil, steps: [], error: ENOEXEC
          ).refusal().description
          #expect(
            said.contains(
              "or give the interpreter as the first word and ./-folder/text as the second."),
            "\(said)")
        }
      })
  }
}

#if os(Linux)
  /// Its reader is in another folder. On Linux alone, as Foundation gives a Mac's user one folder, from the root, whatever
  /// TMPDIR says. In a process of its own, whose temporary folder and whose folder it is.
  @Test func theCommandsOfATemporaryFolderThatIsNotFromTheRootSayWhereTheyAreRun() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          // set once a test's own folder is made, which is made in the temporary folder
          func texts() -> [String] {
            unsafe setenv("TMPDIR", "of the tool", 1)
            defer { unsafe unsetenv("TMPDIR") }
            return [
              lookAtTheTemporaryFolder(),
              NotReadBack(
                "printed", FileNotRead(error: EIO), printedBy: ["tool"], whichEndedWith: .exited(0),
                end: nil
              ).description,
            ]
          }
          try inFolder { folder in
            try #require(FileManager.default.changeCurrentDirectoryPath(folder))
            let fromRoot = "'\(FileManager.default.currentDirectoryPath)/of the tool'"
            for said in texts() {
              #expect(said.contains(" \(fromRoot)"), "\(said)")
              #expect(!said.contains("is read in the folder"), "\(said)")
            }
          }
          try inFolderThatWasRemoved {
            for said in texts() {
              #expect(said.contains(" 'of the tool'"), "\(said)")
              #expect(
                said.hasSuffix(
                  ". The path of the tool is read in the folder that this process runs in, of which the system gives no "
                    + "path: run these commands in that folder, once each folder above it may be entered"
                ),
                "\(said)")
            }
          }
        })
    }
  }
#endif

/// The system gives no path of such a folder. It changes the folder of the whole process, so for a test in a process of
/// its own.
private func inFolderThatWasRemoved(_ work: () throws -> Void) throws {
  try inFolder { folder in
    let removed = "\(folder)/removed"
    try FileManager.default.createDirectory(atPath: removed, withIntermediateDirectories: false)
    try #require(FileManager.default.changeCurrentDirectoryPath(removed))
    try FileManager.default.removeItem(atPath: removed)
    defer { _ = FileManager.default.changeCurrentDirectoryPath("/") }
    try work()
  }
}
