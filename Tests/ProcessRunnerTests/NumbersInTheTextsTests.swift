import Foundation
import Testing

@testable import ProcessRunner

/// A caller reckons a bound of its own by these numbers. `Running.mostTimeToEnd(endingWithin:)` gives what letting go of a program waits
/// for, and the text of that is held by it. For `endWhatItStartedThenItself()` no name gives it, and this holds the seconds alone: how
/// many times that waits so and gives the time to end is written here by hand, as it is in the text, and nothing fails where the code
/// comes to do it more often: whoever changes what it waits for counts it anew in both.
@Test func theTextsSayHowLongWhatWasKilledIsWaitedFor() throws {
  let once = Int(timeToBeOverOnceKilled / .seconds(1))
  let atTheMost = try Running.mostTimeToEnd(endingWithin: .zero)
  let times = (try Running.mostTimeToEnd(endingWithin: .seconds(1)) - atTheMost) / .seconds(1)
  try #require(
    times == 2,
    "the words on Running say two times the time to end: write there and here how many they are")
  for (file, wanted) in [
    (
      "Sources/ProcessRunner/Running.swift",
      [
        "no longer than \(once) seconds for the program's own group and \(once) more for all the groups that it had started",
        "for two times the time to end and \(Int(atTheMost / .seconds(1))) seconds more at the most, which `mostTimeToEnd(endingWithin:)` gives",
        "for five times the time to end and \(4 * once) seconds more",
        "\(once) seconds to be over once it was killed",
      ]
    ),
    ("README.md", ["were still there \(once) seconds after they were killed"]),
  ] {
    let text = try inOneLine(file)
    for said in wanted {
      #expect(
        text.contains(said), "\(file) does not say timeToBeOverOnceKilled: write \(said)")
    }
  }
}

@Test func theTextsSayHowMuchOfAProgramARefusalShows() throws {
  let words = "A program's first \(Running.shownWords) words"
  let textOfRunning = try inOneLine("Sources/ProcessRunner/Running.swift")
  #expect(
    textOfRunning.contains(words),
    "firstWords(of:) does not say Running.shownWords: write \(words)")
  let lines =
    "the last \(PrintedFile.linesShown) lines, and of those no more than the last \(PrintedFile.bytesShown / 1024) KiB"
  let textOfRun = try inOneLine("Sources/ProcessRunner/Run.swift")
  #expect(
    textOfRun.contains(lines),
    "answer does not say PrintedFile.linesShown and bytesShown: write \(lines)")
}

/// By hand in both, and a reader does what stands there: one that is told to call signal(SIGCHLD, SIG_IGN) has every start refused.
@Test func theTextsGiveTheMendsOfAStartRefusedForSIGCHLDThatTheRefusalGives() throws {
  let running = "Sources/ProcessRunner/Running.swift"
  let atTheStart =
    "What mends it: \(leavingSIGCHLDAtItsDefault); or, \(handlingSIGCHLDAndKeepingTheEnds); or, on Linux, "
    + "\(havingAnotherStartThisProcess)."
  #expect(
    try inOneLine(running).contains(atTheStart),
    "the start of Running does not give the mends of its refusal: write \(atTheStart)")

  // README.md says "your process" and "the start" of what a refusal calls this one, and has the call as code
  let wanted = [
    leavingSIGCHLDAtItsDefault, handlingSIGCHLDAndKeepingTheEnds,
    "on Linux, \(havingAnotherStartThisProcess)",
  ].map { mend in
    let said = mend.replacing("this process", with: "your process")
      .replacing("this start", with: "the start")
      .replacing(/signal\(.+?\)/) { "`\($0.output)`" }
    return "- \(said.prefix(1).uppercased())\(said.dropFirst())."
  }.joined(separator: " ")
  let readme = try inOneLine("README.md")
  let given = try #require(
    readme.firstMatch(of: /One of these mends it:\s+(.+?)\s+##/)?.output.1,
    "README.md has no list behind \"One of these mends it:\", up to the next heading: write there \(wanted)"
  )
  #expect(
    given == wanted,
    "README.md gives other mends of a start refused for SIGCHLD than the refusal: write \(wanted)")
}

/// A line of the file may end between two words.
private func inOneLine(_ file: String) throws -> String {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  return try String(contentsOf: root.appending(path: file), encoding: .utf8)
    .replacing(/\n *(?:\/\/\/ )?/, with: " ")
}
