import Foundation
import Testing

@testable import ProcessRunner

#if canImport(Darwin)
  /// No public header declares them, and where they are not found the variables of this process are read with no lock.
  @Test(arguments: ["environ_lock_np", "environ_unlock_np"])
  func macOSHasTheLockThatSetenvHolds(name: String) {
    #expect(unsafe dlsym(dlopen(nil, RTLD_NOW), name) != nil)
  }
#endif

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
      ["true"], in: nil, environment: .ofThisProcess(), output: .file("\(path)/output"),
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
    let upToThePlace = try file.text(upTo: printed.utf8.count).text
    #expect(upToThePlace == printed)
    // a file that has become shorter since its size was looked at
    let upToItsEnd = try file.text(upTo: 1_000_000).text
    #expect(upToItsEnd == printed + "printed later")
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
    let read = try file.text(upTo: printed.utf8.count).text
    // by bytes, as "\r\n" is one character to Swift
    #expect(Array(read.utf8) == Array(given.utf8))
  }
}

/// What a program left running may empty the file, or shorten it, once its size was read.
@Test(arguments: [(0, 0), (1, 1), (70_000, 1)])
func theEndOfATextIsFoundWhereTheFileHasBecomeShorterSinceItsSizeWasRead(left: Int, end: Int) throws
{
  try inAFile(holding: "a" + String(repeating: "\n", count: 200_000)) { file in
    let size = try file.size()
    let status = unsafe truncate(file.path, off_t(left))
    try #require(status == 0)
    let found = try file.endOfItsText(before: size)
    #expect(found == end)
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
  let file = quotedForAShell(written)
  #if canImport(Darwin)
    let (showsIt, whoWrites) = ("ls -lO \(file) shows uappnd or sappnd for it", "lsof \(file)")
  #else
    let (showsIt, whoWrites) = ("lsattr \(file) shows an a for it", "fuser -v \(file)")
  #endif
  #expect(
    refusalWithEPERM(
      output: .file(use == "output" ? written : empty),
      errors: .file(use == "output" ? empty : written))
      == "cannot start tool or open \(written): Operation not permitted: it has one of two causes, and which one is not "
      + "known here. Either the file of its \(use) may be opened and not be emptied, as one that may only be appended to "
      + "(\(showsIt)): give another file in \(use):. Or the system refused the program, and something has written to that "
      + "file since this start emptied it: look at the program with ls -l /bin/sh and file /bin/sh, \(manual), and at who "
      + "writes to the file with \(whoWrites)")
  #expect(try String(contentsOfFile: written, encoding: .utf8) == "since")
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

/// The program has another file by that name than this process, whose own output holds text. In a process of its own, as it
/// changes that.
@Test func aFileNamedByItsDescriptorIsNotTakenForOneThatWasNotEmptied() async {
  await #expect(processExitsWith: .success) {
    let file = FileManager.default.temporaryDirectory.appending(
      path: "process-runner-tests-\(UUID().uuidString)")
    try Data("of this process".utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let (own, opened) = (dup(1), unsafe open(file.path, O_WRONLY | O_APPEND))
    dup2(opened, 1)
    let refused = refusalWithEPERM(output: .ofThisProcess, errors: .file("/dev/stdout"))
    dup2(own, 1)
    #expect(
      refused
        == "cannot start tool: Operation not permitted: \(causeNotKnown)/dev/stdout may be emptied and written, and "
        + manual)
  }
}

/// A turn that is over does not end the wait.
@Test func aWaitWithNoBoundOutlastsATurnOfItsOwn() throws {
  let program = try Running(
    ["sh", "-c", "sleep \(1.5 * (Running.timeOfATurn / .seconds(1))); exit 4"],
    output: .ofThisProcess,
    errors: .ofThisProcess)
  #expect(try program.waitWithNoBound() == .exited(4))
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
