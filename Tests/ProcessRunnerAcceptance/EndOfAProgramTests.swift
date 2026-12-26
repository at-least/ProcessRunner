import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

/// Another wait of the process takes the program's end only once the call has sent its first signal, as a wait for any child does most
/// often. The program's number may be another's from then on: what it left runs on, in its group and in another, and the call says so as
/// of an end that was taken before.
@Test(arguments: CallWhoseProgramsEndIsTaken.allCases)
func onceTheEndOfAProgramIsTakenAsACallEndsItNothingMoreIsSent(call: CallWhoseProgramsEndIsTaken)
  throws
{
  try inFolder { folder in
    let file = "\(folder)/file"
    let isOfASignal = call == .waitAsASignalComes || call == .killThenEndWhatItStartedAfterASignal
    let text = try textInOneLog(
      of: try testProgram(
        in: .waitedForElsewhereOnceTheCallHasSentASignal(file: file, call: call)),
      endingWith: .exited(isOfASignal ? 128 + SIGINT : 0))
    let inItsGroup = try wasRunningAndIsKilled(processNamed(in: "\(file).in-its-group"))
    let inAnother = try wasRunningAndIsKilled(processNamed(in: "\(file).in-another"))
    #expect(inItsGroup, "\(text)")
    #expect(inAnother, "\(text)")

    let pid = try #require(
      Int32(text.firstMatch(of: /its number is ([0-9]+)\n/)?.output.1 ?? ""), "\(text)")
    let isKilledByTheCall =
      call == .killThenEndWhatItStarted || call == .killThenEndWhatItStartedAfterASignal
    let left = isSentNothingMore(leftBy: pid)
    let taken = refusalOfTheEndTakenElsewhere(pid)
    let refusal =
      switch call {
      case .waitAsASignalComes:
        "this process was asked to end by signal 2 (SIGINT). \(left)"
      case .killThenEndWhatItStarted, .killThenEndWhatItStartedAfterASignal:
        taken.replacing(
          left, with: "\(saidOfTheKillWithTheAdvice(of: "The program \(pid)")). \(left)")
      case .end, .waitPastItsBound, .endWhatItStartedThenItself, .letGo: taken
      }
    // letting go of one cannot say it
    let said =
      call == .letGo
      ? "ends taken: 1\nthe work went on\ncleaned up"
      : "its end is given: nil\nit is sent nothing any more: true\nends taken: 1\nrefused: \(refusal)\ncleaned up"
    #expect(text.hasSuffix("\n\(said)"), "\(text)")
    #expect(
      text.contains(
        " with an end not known, killed \(isKilledByTheCall), may still run: \(left)\n")
        == isOfASignal, "\(text)")
  }
}

#if os(Linux)
  /// Nothing is looked for of a program whose number may be another's, so no look can have failed. On Linux alone, where the processes
  /// are files.
  @Test func ofAnEndTakenBeforeNoCallSaysThatTheProcessesCouldNotBeRead() throws {
    let text = try textInOneLog(
      of: try testProgram(in: .asksAndEndsThoseWaitedForElsewhereWithNoFileLeftToOpen))
    let numbers = try #require(
      text.firstMatch(of: /their numbers are ([0-9]+) and ([0-9]+)\n/)?.output, "\(text)")
    let (asked, ended) = (try #require(Int32(numbers.1)), try #require(Int32(numbers.2)))
    #expect(
      text == """
        their numbers are \(asked) and \(ended)
        asked how it ended: \(refusalOfTheEndTakenElsewhere(asked))
        refused: \(refusalOfTheEndTakenElsewhere(ended))
        cleaned up
        """)
  }
#endif
