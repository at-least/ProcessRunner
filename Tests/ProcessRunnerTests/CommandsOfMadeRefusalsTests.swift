import Foundation
import SharedByTheTests
import Testing

@testable import ProcessRunner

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
  let ofTheParents = commandsToLook(in: text)[1]
  let lines = try answer(["sh", "-c", ofTheParents]).split(separator: "\n")
  #expect(!lines.isEmpty)
  for line in lines {
    #expect(line.wholeMatch(of: /\s*[0-9]+ +[0-9]+/) != nil, "\(ofTheParents) printed \(line)")
  }
}

/// Where no file is left to open no command would run either, so this process has some.
@Test func eachCommandThatLooksForWhatRunsAndForTheFilesLeftToOpenShowsThem() throws {
  var limit = rlimit()
  #if canImport(Darwin)
    unsafe getrlimit(RLIMIT_NOFILE, &limit)
  #else
    unsafe getrlimit(__rlimit_resource_t(RLIMIT_NOFILE.rawValue), &limit)
  #endif
  let looked = try LookByCommands(
    of: ProcessesNotRead(error: EMFILE).refusal("another may still run").description,
    toShow: [["pgid", "\(getpid())"], ["\(limit.rlim_cur)"]])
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
    if looked.notRun.isEmpty { return }
    try Test.cancel("\(looked.notRun.joined(separator: "; "))")
  }
#endif
