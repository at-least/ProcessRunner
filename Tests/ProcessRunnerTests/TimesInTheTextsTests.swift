import Foundation
import Testing

@testable import ProcessRunner

/// A caller reckons a bound of its own by these numbers, and has no name to read them from. How many times each call waits so is counted
/// here from the code: letting go of a program does it for the program's own group and once for all the others, and
/// `endWhatItStartedThenItself()` twice more before that, for what its first look finds and for what the program starts at the end of its
/// time.
@Test func theTextsSayHowLongWhatWasKilledIsWaitedFor() throws {
  let once = Int(timeToBeOverOnceKilled / .seconds(1))
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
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
    // a line may end between two words
    let text = try String(contentsOf: root.appending(path: file), encoding: .utf8)
      .replacing(/\n *(?:\/\/\/ )?/, with: " ")
    for said in wanted {
      #expect(
        text.contains(said), "\(file) does not say timeToBeOverOnceKilled: write \(said)")
    }
  }
}
