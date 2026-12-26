import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

/// The program's end is taken by another way than the library only once the call has sent its first signal, as a wait for any child does
/// most often. Here the system takes it as the program ends, since the process ignores SIGCHLD by then. The program's number may be another's from then on: what it left runs on, in its group and in another, and the call says so as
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
      ? "the work went on\ncleaned up"
      : "its end is given: nil\nit is sent nothing any more: true\nrefused: \(refusal)\ncleaned up"
    #expect(text.hasSuffix("\n\(said)"), "\(text)")
    #expect(
      text.contains(
        " with an end not known, killed \(isKilledByTheCall), may still run: \(left)\n")
        == isOfASignal, "\(text)")
  }
}

/// The system takes the end once the call has killed the program, as its time to end was over. The refusal says the kill, and so does the
/// `EndedProgram` that the report is given after a signal: nothing else tells the caller that the program's cleanup is undone.
@Test(arguments: [false, true])
func aProgramKilledAsItsTimeToEndIsOverIsToldAsKilledAlsoWhereItsEndIsThenTaken(
  isAfterASignal: Bool
) throws {
  try inFolder { folder in
    let text = try textInOneLog(
      of: try testProgram(
        in: .waitedForElsewhereOnceItIsKilledForItsTime(
          file: "\(folder)/file", isAfterASignal: isAfterASignal)),
      endingWith: .exited(isAfterASignal ? 128 + SIGINT : 0))
    let pid = try #require(
      Int32(text.firstMatch(of: /its number is ([0-9]+)\n/)?.output.1 ?? ""), "\(text)")
    let left = isSentNothingMore(leftBy: pid)
    if isAfterASignal {
      let words = try #require(
        text.firstMatch(of: /ended (sh -c .+) with an end not known/)?.output.1, "\(text)")
      #expect(
        text.contains(
          "ended \(words) with an end not known, killed true, may still run: \(left)\n"), "\(text)")
      #expect(
        text.hasSuffix(
          "\nrefused: this process was asked to end by signal 2 (SIGINT). \(saidOfTheKill(of: String(words))). \(left)\ncleaned up"
        ), "\(text)")
    } else {
      let refusal = refusalOfTheEndTakenElsewhere(pid).replacing(
        left, with: "\(saidOfTheKillWithTheAdvice(of: "The program \(pid)")). \(left)")
      #expect(text == "its number is \(pid)\nrefused: \(refusal)\ncleaned up")
    }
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

  /// A process that was started after the look is still there once its group was killed, held at its end by a debug call of the system's,
  /// and what had started it is gone. No look names the group then, as the program has ended by itself too.
  @Test func aGroupThatIsStillThereAfterTheKillIsToldWhereNoLaterLookNamesIt() throws {
    try inFolder { folder in
      let file = "\(folder)/file"
      let text = try textInOneLog(
        of: try testProgram(in: .endsOneWhoseLaterProcessCannotBeEnded(file: file)))
      let group = try processNamed(in: file)
      #expect(
        text.contains(
          "its groups are \(group), and more is known not to be: true\nits end is given: exit status 4\nrefused: "
        ), "\(text)")
      #expect(
        text.hasSuffix(
          " had ended with exit status 4 before this call sent it anything, and what it had left was to be ended too. The process group "
            + "\(group) was still there 10 s after the SIGKILL: look at it with ps -eo pgid,pid,ppid,stat,user,args | awk '$1 == "
            + "\(group)', where one whose stat begins with D (U on macOS) waits for the system, as for a disk or a folder of the "
            + "network, and is over once that answers\ncleaned up"), "\(text)")
    }
  }
#endif
