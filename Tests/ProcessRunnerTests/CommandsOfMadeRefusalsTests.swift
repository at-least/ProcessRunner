import Foundation
import SharedByTheTests
import Testing

@testable import ProcessRunner

/// So that no test runs what a text gives to change or end something.
@Test(arguments: [
  "ls -l /tmp/it | xargs kill", "ls -l /tmp/it | sort | xargs rm", "ls -l /tmp/it > /tmp/other",
  "fuser -v -k /tmp/it", "fuser -k /tmp/it", "sort -o /tmp/it", "ls -l /tmp/it | sort -o /tmp/it",
  "bash -c 'kill 1'", "bash -c 'ulimit -u 5'", "sh -c 'rm /tmp/it'",
  "ps -eo pid,args | awk 'system($1)'", "ls -l /tmp/it | uniq -c /tmp/it /tmp/other",
  "ls -l /tmp/it | sort '/tmp/other'", "ls -l /tmp/it; rm /tmp/it", "ls -l /tmp/it & rm /tmp/it",
  "ls -l /tmp/it `rm /tmp/it`", "ls -l /tmp/it$(rm /tmp/it)",
])
func aTextWithACommandThatMayDoMoreThanLookIsRefusedWithItsWords(command: String) {
  let text = "look at it with ls -ld /tmp/it, and then with \(command), which shows more"
  let refused = #expect(throws: Refused.self) { try commandsToLook(in: text) }
  #expect(refused?.description.hasSuffix(text) == true)
}

/// Of the refusals that no start of a test can be made to give: each is made by the error that it is of.
@Test func eachCommandThatLooksForWhatStartedTooManyProcessesShowsThem() throws {
  let program = try Running(
    sleeping, output: .file("/dev/null"), errors: .file("/dev/null"))
  let pid = program.pid
  let given = ProcessesNotRead(error: EOVERFLOW).refusal("another may still run").description
  // as whoever reads it puts the number there
  let text = given.replacing("-p with that number", with: "-p \(pid) with that number")
  try #require(text != given)
  let words = sleeping.joined(separator: " ")
  let looked = try LookByCommands(
    of: text, toShow: [["pgid", "\(pid)", words], [], [words], ["\(getpid())", "\(pid)", words]])
  #expect(looked.wrong + looked.notRun == [])
  // nobody knows which parents have the most: that each line is of one is what can be looked at
  let ofTheParents = try commandsToLook(in: text)[1]
  let lines = try answer(["sh", "-c", ofTheParents]).split(separator: "\n")
  #expect(!lines.isEmpty)
  for line in lines {
    #expect(line.wholeMatch(of: /\s*[0-9]+ +[0-9]+/) != nil, "\(ofTheParents) printed \(line)")
  }
}

/// Where no file is left to open no command would run either, so this process has some.
@Test func eachCommandThatLooksForWhatRunsAndForTheFilesLeftToOpenShowsThem() throws {
  let looked = try LookByCommands(
    of: ProcessesNotRead(error: EMFILE).refusal("another may still run").description,
    toShow: [["pgid", "\(getpid())"], [try LimitOfThisProcess.ofOpenFiles.asAShellPrintsIt()]])
  #expect(looked.wrong + looked.notRun == [])
}

/// While files are left, so that the command runs.
@Test func eachCommandThatShowsHowManyFilesTheWholeSystemHasOpenShowsItsLimitToo() throws {
  #if canImport(Darwin)
    let shown = ["kern.num_files: ", "kern.maxfiles: "]
  #else
    let shown = [try answer(["cat", "/proc/sys/fs/file-max"])]
  #endif
  let looked = try LookByCommands(
    of: ProcessesNotRead(error: ENFILE).refusal("another may still run").description,
    toShow: [["pgid", "\(getpid())"], shown])
  #expect(looked.wrong + looked.notRun == [])
}

#if os(Linux)
  @Test func eachCommandThatLooksAtAProcThatSaysNothingOfAProcessShowsWhatIsThere() throws {
    let looked = try LookByCommands(
      of: ProcessesNotRead(error: EBADMSG).refusal("another may still run").description,
      toShow: [["pgid", "\(getpid())"], ["proc"], ["(cat)"]])
    #expect(looked.wrong + looked.notRun == [])
  }

  /// Such a file is made by root alone, so this one is an ordinary one, which has no a among its attributes. A file in memory, the
  /// one that a start is refused for with that error without root, has none that lsattr reads.
  @Test func eachCommandThatLooksAtAFileThatMayNotBeEmptiedShowsWhatItIsGivenFor() throws {
    let file = FileManager.default.temporaryDirectory.appending(
      path: "process-runner-tests-\(UUID().uuidString)")
    try Data("text".utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let written = FileOfAStart(use: .output, path: file.path, isOfThisLibrary: false)
    let program = try programOnPath("true")
    let refused = RefusedStart(
      words: ["true"], program: program, folder: nil, steps: [.opens(written)], error: EPERM
    ).refusal()
    let held = unsafe open(file.path, O_WRONLY | O_APPEND | O_CLOEXEC)
    try #require(held != -1)
    defer { close(held) }
    let looked = try LookByCommands(
      of: refused.description,
      toShow: [["- \(file.path)"], [program], [program], ["execve(2)"], ["\(getpid())"]])
    #expect(looked.wrong == [])
    try looked.cancelWhereOneWasNotRun(inTheCase: #function) { try Test.cancel("\($0)") }
  }
#endif
