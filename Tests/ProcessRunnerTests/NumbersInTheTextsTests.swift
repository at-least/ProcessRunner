import Foundation
import Testing

@testable import ProcessRunner

/// A caller reckons a bound of its own by these numbers, and has no name to read them from. This holds the seconds alone. How many times
/// a call waits so and gives the time to end is written here by hand, as it is in the texts, and nothing fails where the code comes to do
/// it more often: whoever changes what letting go of a program or `endWhatItStartedThenItself()` waits for counts it anew in both.
@Test func theTextsSayHowLongWhatWasKilledIsWaitedFor() throws {
  let once = Int(timeToBeOverOnceKilled / .seconds(1))
  for (file, wanted) in [
    (
      "Sources/ProcessRunner/Running.swift",
      [
        "no longer than \(once) seconds for the program's own group and \(once) more for all the groups that it had started",
        "for two times the time to end and \(2 * once) seconds more at the most",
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

/// A line of the file may end between two words.
private func inOneLine(_ file: String) throws -> String {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  return try String(contentsOf: root.appending(path: file), encoding: .utf8)
    .replacing(/\n *(?:\/\/\/ )?/, with: " ")
}
