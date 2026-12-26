import Foundation
import ProcessRunner
import SharedByTheTests
import Synchronization
import Testing

/// The file that the programs of a place write, by its path in the folder that `signalled(in:)` has the place run in.
private let itsFile = "file"

/// What a place of the test program prints in which a signal comes, and what is in `itsFile` then. The place may be begun with SIGTERM
/// ignored.
private func signalled(
  in place: Place, whereSIGTERMWasIgnored: Bool = false,
  endingWith wanted: End = .exited(128 + SIGINT),
  sourceLocation: SourceLocation = #_sourceLocation
) throws -> (lines: [String], file: String?) {
  try inFolder { folder in
    let text = try textInOneLog(
      of: (whereSIGTERMWasIgnored ? ["sh", "-c", "trap '' TERM; exec \"$@\"", "sh"] : [])
        + (try testProgram(in: place)), in: folder, endingWith: wanted,
      sourceLocation: sourceLocation)
    return (
      text.split(separator: "\n").map(String.init),
      try? String(contentsOfFile: "\(folder)/\(itsFile)", encoding: .utf8)
    )
  }
}

/// Whether the refusal of the signal, before the cleanup, says that the program was killed, by its words, which may be a script of
/// many lines.
private func sayTheKillAfter(signal: Int32, _ lines: [String]) -> Bool {
  lines.last == "cleaned up"
    && lines.dropLast().last?.hasSuffix(saidOfTheKill(of: "")) == true
    && lines.contains {
      $0.hasPrefix("refused: this process was asked to end by \(End.signaled(signal)). ")
    }
}

/// The program is sent the signal and waited for, then the process cleans up and ends by itself.
@Test(arguments: [
  Place.inAWait(file: itsFile), .beforeAWait(file: itsFile), .beforeAWaitWithNoBound(file: itsFile),
])
func aSignalReachesTheProgramAndEndsItsWaitAndTheProcessCleansUp(place: Place) throws {
  let (lines, file) = try signalled(in: place)
  #expect(file == "forwarded\n")
  #expect(lines.prefix(2) == ["came first", "programs signaled first"], "\(lines)")
  // the program's words are a script of many lines
  #expect(lines.contains { $0.hasPrefix("ended sh -c ") }, "\(lines)")
  #expect(lines.contains { $0.hasSuffix("killed false, may still run: nothing") }, "\(lines)")
  #expect(
    lines.suffix(2) == [
      "refused: this process was asked to end by signal 2 (SIGINT)", "cleaned up",
    ], "\(lines)")
}

@Test func aProcessThatGivesNoReportHandlesASignalTheSameAndTheLibraryPrintsNothing() throws {
  let (lines, file) = try signalled(in: .withNoReport(file: itsFile))
  #expect(file == "forwarded\n")
  #expect(lines == ["refused: this process was asked to end by signal 2 (SIGINT)", "cleaned up"])
}

/// The place gives one before it starts anything, as every place does, and then another.
@Test func aReportGivenLaterTakesThePlaceOfTheFirst() throws {
  let (lines, _) = try signalled(in: .givesASecondReport(signal: .int))
  #expect(
    lines.filter { line in
      ["came ", "programs signaled ", "ended "].contains { line.hasPrefix($0) }
    } == [
      "came to the second", "programs signaled to the second", "ended to the second",
    ], "\(lines)")
}

/// A process sent it, the program, which is the one that ended for it too. The signal is told as it came, also where the programs are
/// asked by SIGTERM for it.
@Test(arguments: SignalToEnd.allCases)
func aReportIsToldTheSignalThatCameWhoSentItAndTheNumberOfTheProgramThatEnded(signal: SignalToEnd)
  throws
{
  let (lines, _) = try signalled(
    in: .givesASecondReport(signal: signal), endingWith: .exited(128 + signal.number))
  let number = signal.number
  #expect(
    lines.contains(
      "it was told signal \(number) as that came, and \(number) once the programs were asked"),
    "\(lines)")
  #expect(lines.contains("the sender is the program: true"), "\(lines)")
  #expect(lines.contains("the one that ended is the program: true"), "\(lines)")
}

/// `run` gives its program no other seconds to end than the library's own, so a machine that is held may have it killed, once those
/// are over.
@Test func aSignalInTheWaitOfRunIsWhatItThrows() throws {
  let text = try withoutTheKillOfOneThatHadItsTimeToEnd(
    try textInOneLog(of: try testProgram(in: .inTheWaitOfRun), endingWith: .exited(128 + SIGINT)),
    of: sendingSIGINTToItsParent)
  #expect(
    text.hasSuffix("\nrefused: this process was asked to end by signal 2 (SIGINT)\ncleaned up"),
    "\(text)")
}

/// Before the wait throws, one of no time too. It would run for `secondsThatAProgramRuns`, and its start gives it 1 to end. That is not how
/// long the library waits for its end once it is killed, which is 10 seconds whatever the start gave: a machine that is held for a
/// second there does not have the report say that it still runs.
@Test(arguments: [Place.ignored(file: itsFile), .ignoredInAWaitOfNoTime(file: itsFile)])
func aProgramThatIgnoresTheSignalIsKilledAndToldSo(place: Place) throws {
  let (lines, _) = try signalled(in: place)
  #expect(lines.contains { $0.hasSuffix("killed true, may still run: nothing") }, "\(lines)")
  // the seconds of its start, and not the library's own 10: how long this took would not tell the two apart on a machine
  // that is held
  #expect(lines.contains("its time to end was 1.0 seconds"), "\(lines)")
  #expect(sayTheKillAfter(signal: SIGINT, lines), "\(lines)")
}

/// Who reads it ended the process, or calls a library that starts the program: neither writes that start, so no argument of it is
/// named. Whoever does write it has the advice in the words on `Running`'s start and in README.md.
@Test func theRefusalOfASignalSaysThatTheProgramWasKilledAndAdvisesNoArgumentOfItsStart() throws {
  let (lines, _) = try signalled(in: .ignored(file: itsFile))
  let text = lines.joined(separator: "\n")
  // the words of the program, as the report gives them
  let words = try #require(
    text.firstMatch(of: /\nended (.+) with signal 9 \(SIGKILL\), killed true/)?.output.1, "\(text)")
  let refusal = try #require(text.firstRange(of: "\nrefused: "), "\(text)")
  #expect(
    text[refusal.upperBound...]
      == "this process was asked to end by signal 2 (SIGINT). \(words), or a process of its group, was killed with its cleanup undone, "
      + "so what that was to remove or to end may be left\ncleaned up")
}

/// A program that uses this library ends at once at a second signal, its cleanup undone, so one let go of after the signal
/// it was sent, or sent one as it is let go of, is asked no second time.
@Test(arguments: [Place.letGoAfterTheSignal(file: itsFile), .asOneLetGoOfEnds(file: itsFile)])
func aProgramLetGoOfIsSentOneSignalToEnd(place: Place) throws {
  let (lines, file) = try signalled(in: place)
  #expect(file == "cleaned\n")
  #expect(lines.contains { $0.hasSuffix("killed false, may still run: nothing") }, "\(lines)")
}

/// SIGPIPE and SIGHUP are of this process's reader and terminal, and its programs are to end. One sent the signal itself
/// would be killed once its seconds are over, with nothing cleaned up.
@Test(arguments: [SignalToEnd.pipe, .hup])
func aProgramThatIgnoresTheSignalAndCleansUpAtSIGTERMHasDoneSo(signal: SignalToEnd) throws {
  let (lines, file) = try signalled(
    in: .beforeAWaitForOneThatIgnoresTheSignal(file: itsFile, signal: signal),
    endingWith: .exited(128 + signal.number)
  )
  #expect(file == "cleaned\n")
  #expect(lines.contains { $0.hasSuffix("killed false, may still run: nothing") }, "\(lines)")
  #expect(
    lines.suffix(2) == [
      "refused: this process was asked to end by \(End.signaled(signal.number))", "cleaned up",
    ], "\(lines)")
}

/// A program of an interactive bash is sent SIGHUP twice as its terminal is closed, and one after a SIGINT where that is
/// done after a Ctrl-C. This process raises the SIGHUP at once after the first signal, and only then writes the file that
/// the program's cleanup waits for.
@Test(arguments: [SignalToEnd.int, .hup])
func aSIGHUPAfterTheFirstSignalLeavesTheProgramAndThisProcessToCleanUp(first: SignalToEnd) throws {
  let (lines, file) = try signalled(
    in: .beforeAWaitAsTheTerminalIsClosed(file: itsFile, first: first),
    endingWith: .exited(128 + first.number))
  #expect(file == "cleaned\n")
  // the report is not told of the SIGHUP. The program's shell may write a line of its own between these, that its sleep
  // was ended
  let ofTheReport = lines.filter { $0.hasPrefix("came ") || $0.hasPrefix("programs signaled ") }
  #expect(ofTheReport == ["came first", "programs signaled first"], "\(lines)")
  #expect(lines.contains { $0.hasSuffix("killed false, may still run: nothing") }, "\(lines)")
  #expect(
    lines.suffix(2) == [
      "refused: this process was asked to end by \(End.signaled(first.number))", "cleaned up",
    ], "\(lines)")
}

/// The program goes on at each signal, so it is killed: what it was sent before that is in the file.
@Test(arguments: [
  (SignalToEnd.int, "INT\n"), (.term, "TERM\n"), (.hup, "TERM\n"), (.pipe, "TERM\n"),
])
func aProgramIsSentSIGINTAtOneAndSIGTERMAtAnyOtherAndOnce(
  signal: SignalToEnd, sent: String
) throws {
  let (lines, file) = try signalled(
    in: .beforeAWaitForOneThatWritesItsSignals(file: itsFile, signal: signal),
    endingWith: .exited(128 + signal.number)
  )
  #expect(file == sent)
  #expect(sayTheKillAfter(signal: signal.number, lines), "\(lines)")
}

/// A program starts with SIGTERM ignored where its process did, and one that does not take it by itself would be asked by
/// nothing and killed with its cleanup undone. The signal that came is one that the process did not begin with ignored.
@Test(arguments: [SignalToEnd.hup, .pipe])
func whereTheProcessBeganWithSIGTERMIgnoredAProgramIsSentTheSignalThatCame(
  signal: SignalToEnd
) throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let text = try textInOneLog(
      of: ["sh", "-c", "trap '' TERM; exec \"$@\"", "sh"]
        + (try testProgram(
          in: .beforeAWaitForOneThatWritesItsSignals(file: file, signal: signal))),
      endingWith: .exited(128 + signal.number))
    let sent = try String(contentsOfFile: file, encoding: .utf8)
    #expect(sent == "\(signal.rawValue)\n")
    #expect(
      sayTheKillAfter(signal: signal.number, text.split(separator: "\n").map(String.init)),
      "\(text)")
  }
}

/// Whichever of the two came first is the one the program is sent, and the wait throws for the signal all the same.
@Test(arguments: [
  (Place.askedToEndBeforeTheSignal(file: itsFile), "TERM\n"),
  (.askedToEndAfterTheSignal(file: itsFile), "INT\n"),
])
func aProgramAskedToEndAndASignalToThisProcessSendTheProgramOneSignal(place: Place, sent: String)
  throws
{
  let (lines, file) = try signalled(in: place)
  #expect(file == sent)
  #expect(sayTheKillAfter(signal: SIGINT, lines), "\(lines)")
}

/// The other start is held by a pipe that has no other end until the program has ended, or for `timeThatOnlyAFaultTakes`
/// where that is not seen.
@Test func anAskToEndDoesNotWaitForAnotherThreadsStart() throws {
  let (lines, _) = try signalled(
    in: .askedToEndDuringAnotherStart(file: itsFile), endingWith: .exited(0))
  #expect(
    lines == [
      "it ended during the other start", "the program ended with signal 15 (SIGTERM)",
      "the work went on",
      "cleaned up",
    ], "\(lines)")
}

/// The other start is held as in `anAskToEndDoesNotWaitForAnotherThreadsStart`.
@Test func lettingGoOfAProgramDoesNotWaitForAnotherThreadsStart() throws {
  let (lines, _) = try signalled(
    in: .letGoDuringAnotherStart(file: itsFile), endingWith: .exited(0))
  #expect(
    lines == ["it ended during the other start", "the work went on", "cleaned up"], "\(lines)")
}

/// The other start is held as in `anAskToEndDoesNotWaitForAnotherThreadsStart`.
@Test func anEndAfterWhatAProgramStartedAsksItWithNoWaitForAnotherThreadsStart() throws {
  let (lines, _) = try signalled(
    in: .endedAfterWhatItStartedDuringAnotherStart(file: itsFile), endingWith: .exited(0))
  #expect(
    lines == ["it ended during the other start", "the work went on", "cleaned up"], "\(lines)")
}

/// It ignores the signal, and is ended as it is let go of alone.
@Test func afterASignalTheLookAtAProgramThrowsAndLeavesItToTheCaller() throws {
  let (lines, _) = try signalled(in: .askedHowItEndedAfterTheSignal(file: itsFile))
  try #require(lines.count == 8, "\(lines)")
  #expect(
    lines[2...3] == [
      "asked how it ended: this process was asked to end by signal 2 (SIGINT)",
      "it runs after that: true",
    ],
    "\(lines)")
  #expect(lines[4].hasSuffix("killed true, may still run: nothing"), "\(lines)")
  #expect(
    lines.suffix(3) == ["the program has ended", "the work went on", "cleaned up"], "\(lines)")
}

/// The end of the program is the signal's then, as for a wait.
@Test func afterASignalTheLookAtAProgramThatHadEndedByItselfThrowsToo() throws {
  let (lines, _) = try signalled(in: .askedHowOneThatHadEndedDidAfterTheSignal)
  #expect(
    lines.suffix(2) == [
      "refused: this process was asked to end by signal 2 (SIGINT)", "cleaned up",
    ], "\(lines)")
}

/// The first starts nothing, and the second is of the cleanup's: neither has anything to stop for.
@Test func afterASignalAProgramIsFoundAndOneOfTheCleanupWaitedForWithNoBound() throws {
  let (lines, _) = try signalled(in: .looksForAProgramAndWaitsWithNoBoundAfterTheSignal)
  #expect(
    lines == [
      "came first", "programs signaled first", "it is /bin/sh", "it ended with exit status 4",
      "the work went on", "cleaned up",
    ], "\(lines)")
}

/// The signal is another thread's, which has not asked the program to end yet: the look holds until it has, and then
/// throws.
@Test func theLookAtAProgramAsASignalIsBeingHandledThrows() throws {
  let (lines, _) = try signalled(in: .askedHowItEndedAsTheSignalComes)
  // the thread of the signal says that the programs were asked only after the look may go on
  let others = lines.filter { $0 != "programs signaled first" }
  #expect(others.prefix(3) == ["came first", "came is over", "it threw"], "\(lines)")
  #expect(
    others.suffix(2) == [
      "refused: this process was asked to end by signal 2 (SIGINT)", "cleaned up",
    ], "\(lines)")
}

@Test func theLookAtAProgramOfTheCleanupGivesItsEndAfterASignal() throws {
  let (lines, _) = try signalled(
    in: .askedHowTheCleanupsProgramEnded(file: itsFile), endingWith: .exited(128 + SIGTERM))
  #expect(
    lines.suffix(4) == [
      "as it runs: nil", "the cleanup's program ended with exit status 4", "the work went on",
      "cleaned up",
    ], "\(lines)")
}

/// It was sent no signal yet, so it is asked to end before it is killed.
@Test func aProgramOfTheCleanupThatIsLetGoOfIsAskedToEnd() throws {
  let (lines, file) = try signalled(in: .letGoInTheCleanup(file: itsFile))
  #expect(file == "cleaned\n", "\(lines)")
}

/// The end of the program is the signal's then, and no work goes on after it.
@Test(arguments: [
  Place.asOnePastItsTimeEnds(file: itsFile), .asOneEndsAfterWhatItStarted(file: itsFile),
])
func aSignalThatComesWhileAProgramIsBeingEndedEndsTheWaitToo(place: Place) throws {
  let (lines, _) = try signalled(in: place)
  #expect(
    lines.suffix(2) == [
      "refused: this process was asked to end by signal 2 (SIGINT)", "cleaned up",
    ], "\(lines)")
}

/// As above, where what the program had started is over, if there was any, and it is asked itself: the signal comes after the last look at
/// whether one has. The program is asked only once its time to end by itself is over, and has as much then to send the signal.
@Test func aSignalThatComesAsAProgramIsAskedAfterWhatItStartedEndsTheWaitToo() throws {
  let text = try textWithTheFirstTimeToEnd(
    in: { .asOneIsAskedAfterWhatItStarted(file: itsFile, secondsToEnd: $0) },
    byWhichTheProgram: "had ended as it was asked", endingWith: .exited(128 + SIGINT))
  #expect(
    text.hasSuffix("\nrefused: this process was asked to end by signal 2 (SIGINT)\ncleaned up"),
    "\(text)")
}

/// The program uses this library, and asks what it started by the signal. A SIGTERM of this process's beside that would be the
/// second signal, at which one that handles signals so ends at once, its cleanup undone.
@Test(arguments: LookOfAnEnd.allCases)
func anEndAfterWhatAProgramStartedLeavesThatToTheProgramOnceASignalHasCome(when: LookOfAnEnd) throws
{
  let (lines, file) = try signalled(
    in: .endsOneAfterWhatItStartedAsASignalComes(file: itsFile, when: when))
  #expect(file == "INT\n")
  #expect(
    lines.suffix(2) == [
      "refused: this process was asked to end by signal 2 (SIGINT)", "cleaned up",
    ], "\(lines)")
}

/// So that a cleanup meets nothing still writing in what it removes.
@Test func everyProcessOfTheProgramsGroupIsWaitedForBeforeTheCleanup() throws {
  let (lines, file) = try signalled(in: .group(file: itsFile))
  #expect(file == "late\n")
  #expect(lines.last == "cleaned up")
}

/// `swift test` starts the process that holds its tests in a group of its own, which no signal to the program's
/// reaches.
/// A program that has ended by then is no longer named as the parent of what it started.
@Test(arguments: [Place.otherGroup(file: itsFile), .otherGroupOfOneThatEndsAtOnce(file: itsFile)])
func aSignalEndsWhatTheProgramStartedInAnotherGroup(place: Place) throws {
  try inFolder { folder in
    _ = try textInOneLog(
      of: try testProgram(in: place), in: folder, endingWith: .exited(128 + SIGINT))
    let started = try processNamed(in: "\(folder)/\(itsFile)")
    // for `otherGroup` the library waits a second for its end, and 10 once it is killed, and then no more
    #expect(try hasEndedOrIsKilled(started))
  }
}

/// What the program started in a group of its own is sent, in a process that began with SIGTERM ignored or not. The group goes on at each
/// signal and writes it, and is let end once it has written one.
private func signalsSentToAnotherGroup(
  whereSIGTERMWasIgnored: Bool, _ signal: SignalToEnd?, isOfTheCleanup: Bool = false,
  by call: EndOfOneThatStartedAGroup = .end
) throws -> String? {
  try signalled(
    in: .otherGroupThatWritesItsSignals(
      file: itsFile, signal: signal, isOfTheCleanup: isOfTheCleanup, by: call),
    whereSIGTERMWasIgnored: whereSIGTERMWasIgnored,
    endingWith: .exited(signal.map { 128 + $0.number } ?? 0)
  ).file
}

/// What a program starts has SIGTERM ignored too then, as the program has. One that does not take it by itself would be asked by
/// nothing, and killed with its cleanup undone. So it is with each call that ends the program, and where that was asked before the signal.
@Test(arguments: [
  (SignalToEnd.int, EndOfOneThatStartedAGroup.end), (.hup, .end), (.pipe, .end),
  (.hup, .endWhatItStartedThenItself), (.hup, .killThenEndWhatItStarted),
  (.hup, .askToEndBeforeTheSignal),
])
func whereTheProcessBeganWithSIGTERMIgnoredWhatAProgramStartedInAnotherGroupIsSentTheSignalThatCame(
  signal: SignalToEnd, call: EndOfOneThatStartedAGroup
) throws {
  let sent = try signalsSentToAnotherGroup(whereSIGTERMWasIgnored: true, signal, by: call)
  #expect(sent == "\(signal.rawValue)\n")
}

/// No signal has come as the program is asked by SIGTERM, which it takes by itself, and one comes before it ends: what it started in
/// another group is asked by that one. It is asked while `came` still runs on another thread: a group that ended during a hold for that
/// could have its number given to another, which would be sent the signal.
@Test func aSignalThatComesAsAProgramIsEndedAsksWhatThatStartedInAnotherGroupWithNoHoldForCame()
  throws
{
  let (lines, file) = try signalled(
    in: .aSignalComesAsOneThatStartedAGroupIsEnded(file: itsFile), whereSIGTERMWasIgnored: true,
    endingWith: .exited(128 + SIGHUP))
  #expect(file == "HUP\n", "\(lines)")
  // the thread of the signal says that the programs were asked only after the call that ends the program may go on
  let others = lines.filter { $0 != "programs signaled first" }
  #expect(others.prefix(2) == ["came first", "ended is called"], "\(lines)")
}

/// Also at a SIGINT, which a shell without job control has ignored in what it runs by &: that would be asked by nothing. And in a process
/// that began with SIGTERM ignored too where no signal asked the program to end: none came, or the program is the cleanup's.
@Test(arguments: [
  (false, SignalToEnd.int, false), (false, .hup, false), (true, nil, false), (true, .hup, true),
])
func whatAProgramStartedInAnotherGroupIsSentSIGTERMInEveryOtherCase(
  whereSIGTERMWasIgnored: Bool, signal: SignalToEnd?, isOfTheCleanup: Bool
) throws {
  let sent = try signalsSentToAnotherGroup(
    whereSIGTERMWasIgnored: whereSIGTERMWasIgnored, signal, isOfTheCleanup: isOfTheCleanup)
  #expect(sent == "TERM\n")
}

/// The end that is no longer to be had is the signal's all the same.
@Test(arguments: [
  Place.waitedForElsewhere, .waitedForElsewhereAndEndedAfterWhatItStarted,
])
func aProgramTheSignalEndedAndThisProcessWaitedForItselfEndsItsWaitAsTheSignal(place: Place) throws
{
  let (lines, _) = try signalled(in: place)
  let pid = try #require(
    Int32(
      lines.dropFirst(2).first?.firstMatch(of: /What the program ([0-9]+) left/)?.output.1 ?? ""),
    "\(lines)")
  #expect(
    lines.dropFirst(2) == [
      "ended sleep \(secondsThatAProgramRuns) with an end not known, killed false, may still run: \(isSentNothingMore(leftBy: pid))",
      "refused: this process was asked to end by signal 2 (SIGINT). \(isSentNothingMore(leftBy: pid))",
      "cleaned up",
    ], "\(lines)")
}

/// Its number may be another's by then. Here it is that of its group still, in which one process writes each signal that it is
/// sent. Neither the handler of the first signal nor the wait that throws for it sends any, and that of a second kills nothing.
@Test(arguments: [
  (Place.aSignalComesAfterOneWasWaitedForElsewhere(file: itsFile), End.exited(128 + SIGINT)),
  (.twoSignalsComeAfterOneWasWaitedForElsewhere(file: itsFile), .signaled(SIGINT)),
])
func aSignalSendsNothingToTheNumberOfAProgramThatThisProcessWaitedForItself(
  place: Place, ended: End
) throws {
  try inFolder { folder in
    let file = "\(folder)/\(itsFile)"
    let text = try textInOneLog(of: try testProgram(in: place), in: folder, endingWith: ended)
    let left = try processNamed(in: "\(file).pid")
    #expect(try wasRunningAndIsKilled(left))
    #expect(!FileManager.default.fileExists(atPath: file), "it was sent a signal")
    if case .twoSignalsComeAfterOneWasWaitedForElsewhere = place { return }
    // nothing else tells that it runs on
    let pid = try #require(
      Int32(text.firstMatch(of: /its number is ([0-9]+)\n/)?.output.1 ?? ""), "\(text)")
    let refused =
      "this process was asked to end by signal 2 (SIGINT). \(isSentNothingMore(leftBy: pid))"
    // the program's words are a script of its own
    #expect(
      text.replacing(/\nended sh -c (?s:.+?) with an end/, with: "\nended PROGRAM with an end")
        .hasSuffix(
          "\nit is sent nothing any more: true\nasked how it ended: \(refused)\nended PROGRAM with an end not known, killed "
            + "false, may still run: \(isSentNothingMore(leftBy: pid))\nit is sent nothing any more: true\nrefused: \(refused)\ncleaned up"
        ),
      "\(text)")
  }
}

/// The library has waited for the program itself by then, and gives what is left of its group time to end.
@Test func aSecondSignalKillsWhatAProgramLeftInItsGroupAsThatIsEnded() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    _ = try textInOneLog(
      of: try testProgram(in: .aSecondSignalComesAsWhatOneLeftIsEnded(file: file)),
      endingWith: .signaled(SIGINT))
    let left = try processNamed(in: "\(file).pid")
    #expect(try hasEndedOrIsKilled(left))
    let textOfFile = try String(contentsOfFile: file, encoding: .utf8)
    #expect(textOfFile == "INT\n")
  }
}

/// The program itself was killed and is waited for by then. What it left in its group is asked by the signal, and not only killed once
/// its time is over: here a second signal kills it, once it has written the first.
@Test func aSignalAsksWhatAKilledProgramLeftInItsGroupToEnd() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let text = try textInOneLog(
      of: try testProgram(in: .aSignalComesAsWhatAKilledOneLeftIsEnded(file: file)),
      endingWith: .signaled(SIGINT))
    let left = try processNamed(in: "\(file).pid")
    #expect(try hasEndedOrIsKilled(left))
    let textOfFile = try? String(contentsOfFile: file, encoding: .utf8)
    #expect(textOfFile == "INT\n", "\(text)")
  }
}

/// The signal comes on another thread than the one that ends the program, once that has asked the program and what this had started. All
/// of it is over while `came` still runs, before the work's other programs are asked: what is said of an end then would stand in the midst
/// of what `came` says.
@Test func theEndOfAProgramIsToldOnlyOnceCameHasReturned() throws {
  let (lines, _) = try signalled(
    in: .aSignalComesAsTheOtherGroupOfOneThatIsEndedEnds(file: itsFile))
  // the thread of the signal says that the programs were asked only after the call that ends the program may go on
  let others = lines.filter { $0 != "programs signaled first" }
  #expect(others.prefix(3) == ["came first", "came is over", "ended is called"], "\(lines)")
  #expect(
    others.suffix(2) == [
      "refused: this process was asked to end by signal 2 (SIGINT)", "cleaned up",
    ], "\(lines)")
}

/// It throws for no signal, and gives up a program whose number may be another's: nothing says that it ended that one.
@Test func aProgramThatThisProcessWaitedForItselfIsNotToldOfAsKilledFirstAfterASignal() throws {
  let (lines, _) = try signalled(in: .waitedForElsewhereAndKilledFirst)
  try #require(lines.count == 5, "\(lines)")
  let pid = try #require(Int32(lines[2].split(separator: " ").last ?? ""), "\(lines)")
  #expect(
    lines == [
      "came first", "programs signaled first", "its number is \(pid)",
      "refused: \(refusalOfTheEndTakenElsewhere(pid))", "cleaned up",
    ], "\(lines)")
}

#if os(Linux)
  /// Each process of its group had ended, and one is waited for by nobody, as in a container. It has no time to end, so the SIGKILL is
  /// due at once: `kill` gives no error for such a group, though nothing of it runs.
  @Test func aGroupInWhichEachProcessHadEndedIsNotToldOfAsKilled() throws {
    try inFolder { folder in
      let text = try textInOneLog(
        of: try testProgram(in: .endsOneThatLeftAnEndedProcessInItsGroup(file: "\(folder)/file")),
        endingWith: .exited(128 + SIGINT))
      #expect(
        text.contains(" with exit status 0, killed false, may still run: nothing\n"), "\(text)")
      #expect(
        text.hasSuffix("\nrefused: this process was asked to end by signal 2 (SIGINT)\ncleaned up"),
        "\(text)")
    }
  }

  /// `killThenEndWhatItStarted()` reads the system's processes and holds for the handler of a signal before it kills. Here that handler takes
  /// the program's end meanwhile, on another thread, as a wait of this process's own for any child may: the number may be
  /// another's from then on, and a SIGKILL would end that one. On Linux alone, whose /proc says that the thread holds.
  @Test
  func aProgramWhoseEndIsTakenWhileTheCallThatKillsItReadsTheProcessesIsRefusedAndNotToldOfAsEnded()
    throws
  {
    let (lines, _) = try signalled(in: .waitedForElsewhereAsItIsKilledFirst)
    try #require(lines.count == 5, "\(lines)")
    let pid = try #require(Int32(lines[2].split(separator: " ").last ?? ""), "\(lines)")
    #expect(
      lines == [
        "came first", "programs signaled first", "its number is \(pid)",
        "refused: \(refusalOfTheEndTakenElsewhere(pid))", "cleaned up",
      ], "\(lines)")
  }

  /// They could be read as the signal came, and not as the wait lets go of the program.
  @Test func aWaitThatEndsAProgramForASignalSaysThatTheProcessesCouldNotBeReadThen() throws {
    let (lines, _) = try signalled(in: .noFileLeftToOpenAfterTheSignal)
    let program = try programNotKnown(in: lines)
    #expect(
      lines.suffix(3) == [
        causeGiven,
        "refused: this process was asked to end by signal 2 (SIGINT). \(whatItStartedIsNotKnown(of: program))",
        "cleaned up",
      ], "\(lines)")
  }

  /// The program's own number, as the words of what may still run give it.
  private func programNotKnown(in lines: [String]) throws -> String {
    let numbers = lines.compactMap { $0.firstMatch(of: /What the program ([0-9]+) had/)?.output.1 }
    return String(try #require(numbers.first, "\(lines)"))
  }

  /// Nothing that this process could mend was wrong at its call. The program had ended at the signal before the call, which is no stop
  /// by the call.
  @Test func aProgramEndedAfterASignalSaysNoMendForWhatCouldNotBeReadAsThatCame() throws {
    let (lines, _) = try signalled(in: .killedFirstAfterASignalWithNoFileLeftToOpen)
    let pid = try programNotKnown(in: lines)
    #expect(
      lines.suffix(3) == [
        "why the processes were not read: \"no file was left to open as the signal came\"",
        "refused: sleep \(secondsThatAProgramRuns) had ended with signal 2 (SIGINT) before this call sent it anything, and what it had left was to be ended too. "
          + whatItStartedIsNotKnown(of: pid, when: " as the signal came"), "cleaned up",
      ], "\(lines)")
  }

  /// The value is there after a signal, and with no word of it: these calls throw for none, and the handler could not read
  /// the processes, but neither can the call. So it is the call's cause that is said, with what mends that.
  @Test(arguments: CallThatThrowsForNoSignal.allCases)
  func aCallThatThrowsForNoSignalGivesTheCauseOfItsOwnAfterOneToo(call: CallThatThrowsForNoSignal)
    throws
  {
    let (lines, _) = try signalled(
      in: .refusedAfterASignalWithStillNoFileLeftToOpen(call: call))
    let numbers = lines.compactMap { $0.wholeMatch(of: /its number is ([0-9]+)/)?.output.1 }
    let pid = try #require(numbers.first, "\(lines)")
    let notKnown = "\(whatItStartedIsNotKnown(of: pid))\(limitOfOpenFiles)"
    let said =
      switch call {
      case .killThenEndWhatItStarted:
        [
          "refused: sleep \(secondsThatAProgramRuns) had ended with signal 2 (SIGINT) before this call sent it anything, and what it had left was to be ended too. "
            + notKnown
        ]
      case .processes:
        [
          "refused: what the program \(pid) had started cannot be named, as the system's processes could not be read (no file was "
            + "left to open): look for it with ps -eo pid,ppid,pgid,args\(limitOfOpenFiles)"
        ]
      case .waitForOneOfTheCleanup:
        ["it ended with \(stoppedAfter1Second). \(notKnown)", "the work went on"]
      }
    let ofTheCall = lines.filter { !$0.hasPrefix("ended sleep \(secondsThatAProgramRuns) ") }
    // `processes()` ends nothing, so what may still run is not its to say: it has the cause by a value of its own, and no other has that
    let given =
      call == .processes
      ? [noCauseGiven, "why its processes cannot be named: \"no file was left to open\""]
      : [causeGiven]
    #expect(
      ofTheCall.suffix(said.count + given.count + 1) == given + said + ["cleaned up"], "\(lines)")
  }

  /// The processes that run are files there, and what a program started is then not known.
  @Test func aSignalThatComesWithNoFileLeftToOpenSaysThatWhatTheProgramsStartedMayRunOn() throws {
    let (lines, _) = try signalled(in: .noFileLeftToOpen)
    #expect(
      lines.contains {
        $0.hasPrefix(
          "refused: this process was asked to end by signal 2 (SIGINT). What the program ")
          && $0.contains("may still run")
      }, "\(lines)")
    #expect(lines.contains("\(causeGiven.dropLast()) as the signal came\""), "\(lines)")
  }
#endif

/// It is in no list yet as the handler asks the programs to end, so its start asks it, by what the handler asks by. The
/// place waits for the end of the program before the library does, which would ask one that was not asked.
@Test(arguments: [(SignalToEnd.int, SIGINT), (.pipe, SIGTERM)])
func aProgramOfTheWorksIsAskedToEndAtASignalThatComesDuringItsStart(
  signal: SignalToEnd, sent: Int32
) throws {
  let (lines, _) = try signalled(
    in: .duringAStart(file: itsFile, signal: signal), endingWith: .exited(128 + signal.number))
  #expect(
    lines.dropFirst(2) == [
      "the start's program was ended by signal \(sent)",
      "ended sleep \(secondsThatAProgramRuns) with \(End.signaled(sent)), killed false, may still run: nothing",
      "refused: this process was asked to end by \(End.signaled(signal.number))",
      "cleaned up",
    ], "\(lines)")
}

/// The program ends once a file is there that is written after its start, which would have asked it by then.
@Test(arguments: [SignalToEnd.int, .pipe])
func aProgramOfTheCleanupIsSentNothingAtASignalThatComesDuringItsStart(signal: SignalToEnd)
  throws
{
  let (lines, file) = try signalled(
    in: .duringAStartOfTheCleanup(file: itsFile, signal: signal),
    endingWith: .exited(128 + signal.number))
  #expect(file == nil)
  #expect(
    lines == [
      "came first", "programs signaled first",
      "the start's program ended by itself with exit status 4", "the work went on", "cleaned up",
    ], "\(lines)")
}

/// The cleanup's program writes each signal it is sent, and ends once a file is there that is written after the signal.
/// The report is told of the work's alone.
@Test(arguments: [SignalToEnd.int, .term], LookAtTheCleanups.allCases)
func atASignalAProgramOfTheWorksIsAskedToEndAndOneOfTheCleanupRunsToItsEnd(
  signal: SignalToEnd, look: LookAtTheCleanups
) throws {
  let (lines, file) = try signalled(
    in: .oneOfEachKindRunsAsTheSignalComes(file: itsFile, signal: signal, look: look),
    endingWith: .exited(128 + signal.number))
  #expect(file == nil)
  let looks =
    look == .howItEnded
    ? ["as it runs: nil", "once it has ended: Optional(exit status 4)"] : []
  #expect(
    lines == [
      "came first", "programs signaled first",
      "ended sleep \(secondsThatAProgramRuns) with \(End.signaled(signal.number)), killed false, may still run: nothing",
      "the work's wait threw: this process was asked to end by \(End.signaled(signal.number))",
    ] + looks + [
      "the cleanup's program ended with exit status 4",
      "refused: this process was asked to end by \(End.signaled(signal.number)): true was not started, as no work is begun after a signal",
      "cleaned up",
    ], "\(lines)")
}

/// By SIGTERM at a SIGINT too, as what asks it then is not the signal, and the report is not told of it. One killed at once
/// is asked nothing, and one that `askToEnd()` asked before the signal is asked nothing more at it.
@Test(arguments: [
  (EndOfTheCleanups.letGo, String?("TERM\n"), String?.none), (.killThenEndWhatItStarted, nil, nil),
  (.askToEnd, "TERM\n", "the cleanup's program ended with exit status 4"),
  (.askToEndBeforeTheSignal, "TERM\n", "the cleanup's program ended with exit status 4"),
  (.end, "TERM\n", "the cleanup's program ended with \(stoppedByItsCaller)"),
])
func aProgramOfTheCleanupThatRanAsTheSignalCameIsAskedToEndOnceByWhatEndsIt(
  call: EndOfTheCleanups, sent: String?, said: String?
) throws {
  let (lines, file) = try signalled(
    in: .endsTheCleanupsProgramThatRanAsTheSignalCame(file: itsFile, signal: .int, by: call))
  #expect(file == sent)
  #expect(
    lines == ["came first", "programs signaled first"] + [said].compactMap { $0 }
      + ["the work went on", "cleaned up"], "\(lines)")
}

/// As with no signal: what it started in a group of its own is asked, once, and the program is sent nothing and ends by
/// itself, once that has.
@Test func aProgramOfTheCleanupThatRanAsTheSignalCameIsEndedAfterWhatItStarted() throws {
  let (lines, file) = try signalled(in: .endsTheCleanupsProgramAfterWhatItStarted(file: itsFile))
  #expect(file == "TERM\n")
  #expect(
    lines == [
      "came first", "programs signaled first", "the program itself was sent: nothing",
      "the work went on", "cleaned up",
    ], "\(lines)")
}

/// As with no signal: what it started had not lost its link to it by the signal, so nothing it left is looked for among
/// the processes that ran as that came.
@Test func aProgramOfTheCleanupThatRanAsTheSignalCameAndEndedByItselfLeavesWhatItStarted() throws {
  try inFolder { folder in
    let pid = "\(folder)/pid"
    // shorter than the `secondsThatAProgramRuns` after which what it leaves ends by itself, so that one waited for fails this
    let text = try textInOneLog(
      of: try testProgram(in: .theCleanupsProgramEndsByItselfAndLeavesAnotherGroup(file: pid)),
      endingWith: .exited(128 + SIGINT))
    let left = try processNamed(in: pid)
    #expect(
      text == "came first\nprograms signaled first\nthe work went on\ncleaned up", "\(text)")
    #expect(try wasRunningAndIsKilled(left))
  }
}

/// A slot in the list of programs is given again, and what it held of the cleanup's program is not the next one's.
@Test func aProgramOfTheWorksIsAskedToEndWhereOneOfTheCleanupRanBefore() throws {
  let (lines, file) = try signalled(in: .theWorksProgramRunsWhereOneOfTheCleanupsDid(file: itsFile))
  #expect(file == "INT\n")
  #expect(sayTheKillAfter(signal: SIGINT, lines), "\(lines)")
}

/// The program would write the file. The refusal goes on with what was not started, which
/// `aStartRefusedAfterASignalNamesTheProgramNotStartedAndNoMend` compares.
@Test(arguments: [
  Place.runningRefusedAfterASignal(file: itsFile), .runRefusedAfterASignal(file: itsFile),
  .attemptRefusedAfterASignal(file: itsFile),
  .answerRefusedAfterASignal(file: itsFile),
])
func aStartOfTheWorksThrowsAfterASignalAndStartsNothing(place: Place) throws {
  let (lines, file) = try signalled(in: place, endingWith: .exited(128 + SIGTERM))
  #expect(file == nil)
  #expect(lines.count == 4, "\(lines)")
  #expect(lines.prefix(2) == ["came first", "programs signaled first"], "\(lines)")
  #expect(
    lines.contains {
      $0.hasPrefix("refused: this process was asked to end by signal 15 (SIGTERM): ")
    }, "\(lines)")
  #expect(lines.last == "cleaned up", "\(lines)")
}

/// The whole of it, as a program prints it to the people who run it: nothing is wrong that they, or who writes the
/// program, would mend. The program not started is of more words than a refusal names.
@Test func aStartRefusedAfterASignalNamesTheProgramNotStartedAndNoMend() throws {
  let (lines, _) = try signalled(
    in: .manyWordsRefusedAfterASignal, endingWith: .exited(128 + SIGTERM))
  #expect(
    lines.dropFirst(2) == [
      "refused: this process was asked to end by signal 15 (SIGTERM): echo 1 2 3 4 5 6 7 8 9 10 11 and 2 more words was not started, as no "
        + "work is begun after a signal",
      "cleaned up",
    ], "\(lines)")
}

#if os(Linux)
  /// The cleanup may have removed the temporary folder by then: work that goes on is told of the signal, by which nothing is wrong. A
  /// program of the cleanup's is to be started all the same, and what hinders that is to be mended.
  @Test(arguments: CallThatGivesText.allCases, [false, true])
  func aCallThatGivesATextSaysAfterASignalThatNoWorkIsBegunAlsoWhereItsFolderCannotBeMade(
    call: CallThatGivesText, isOfTheCleanup: Bool
  ) throws {
    let (lines, _) = try signalled(
      in: .printsAfterASignalWithNoTemporaryFolder(call: call, isOfTheCleanup: isOfTheCleanup),
      endingWith: .exited(128 + SIGTERM))
    let refused =
      isOfTheCleanup
      ? "refused: cannot make a folder for what the program prints in the temporary folder /dev/null/none: Not a directory: look at that "
        + "one with ls -ld /dev/null/none, at the room it has left with df -h /dev/null/none and df -i /dev/null/none, at whether something "
        + "removes what is made in it, and at this process's umask; or name another one in the variable TMPDIR"
      : "refused: this process was asked to end by signal 15 (SIGTERM): true was not started, as no work is begun after a signal"
    #expect(
      lines == ["came first", "programs signaled first", refused, "cleaned up"], "\(lines)")
  }
#endif

/// The program writes the file.
@Test(arguments: [
  Place.runningInTheCleanup(file: itsFile), .runInTheCleanup(file: itsFile),
  .attemptInTheCleanup(file: itsFile), .attemptInBytesInTheCleanup(file: itsFile),
  .attemptInOneLogInTheCleanup(file: itsFile), .answerInTheCleanup(file: itsFile),
])
func aStartOfTheCleanupIsMadeAfterASignal(place: Place) throws {
  let (lines, file) = try signalled(in: place, endingWith: .exited(128 + SIGTERM))
  #expect(file == "ran\n")
  #expect(
    lines == ["came first", "programs signaled first", "the work went on", "cleaned up"], "\(lines)"
  )
}

/// The signal is another thread's, which has not asked the programs to end yet. That thread says that it has only after
/// the start may go on, so the place of that line among the others is not looked at.
@Test func aStartOfTheWorksIsRefusedAsASignalIsBeingHandled() throws {
  let (lines, file) = try signalled(in: .refusedAsTheSignalComes(file: itsFile))
  #expect(file == nil)
  let others = lines.filter { $0 != "programs signaled first" }
  #expect(others.count == 3, "\(lines)")
  #expect(others.first == "came first", "\(lines)")
  #expect(
    others.contains {
      $0.hasPrefix("refused: this process was asked to end by signal 2 (SIGINT): ")
    }, "\(lines)")
  #expect(others.last == "cleaned up", "\(lines)")
}

#if os(Linux)
  /// The signal is another thread's, which has not read the processes yet: a start, or work that starts no program and
  /// asks, that throws before it has would not say that they could not be read. A start says first what it did not start.
  @Test(arguments: [
    (
      Place.refusedAsTheSignalComesWithNoFileLeftToOpen(file: itsFile),
      " was not started, as no work is begun after a signal"
    ),
    (
      .asksAsTheSignalComesWithNoFileLeftToOpen,
      "refused: this process was asked to end by signal 2 (SIGINT)"
    ),
  ])
  func aRefusalAsASignalIsBeingHandledSaysThatWhatTheProgramsStartedMayRunOn(
    place: Place, before: String
  ) throws {
    let (lines, file) = try signalled(in: place)
    #expect(file == nil)
    #expect(
      lines.contains {
        $0.hasPrefix("refused: this process was asked to end by signal 2 (SIGINT)")
          && $0.contains(
            "\(before). What the programs had started in groups of their own may still run, which is not known, as the system's "
              + "processes could not be read as the signal came (no file was left to open): look for it with ps -eo pid,ppid,pgid,args, by "
              + "its words, and end what you know to be theirs")
      }, "\(lines)")
    #expect(lines.contains("\(causeGiven.dropLast()) as the signal came\""), "\(lines)")
  }
#endif

@Test func aStartOfNoSuchProgramAfterASignalSaysThatThereIsNone() throws {
  let (lines, _) = try signalled(
    in: .noSuchProgramAfterASignal, endingWith: .exited(128 + SIGTERM))
  #expect(
    lines.contains { $0.hasPrefix("refused: cannot start no-such-program: ") }, "\(lines)")
}

/// Nothing is wrong that more files would mend. Such a call opens the files of what its program prints before the start, which is
/// what looks for a signal.
@Test(arguments: CallThatGivesText.allCases)
func aCallAfterASignalWithNoFileLeftIsRefusedForTheSignalAndNotForTheFiles(call: CallThatGivesText)
  throws
{
  let (lines, _) = try signalled(
    in: .printsAfterASignalWithNoFileLeftToOpen(call: call))
  #expect(
    lines == [
      "came first", "programs signaled first", "the end of its refusal: none", noCauseGiven,
      "refused: this process was asked to end by signal 2 (SIGINT): echo printed was not started, as no work is begun after a signal",
      "cleaned up",
    ], "\(lines)")
}

/// Its end is not taken for one the work goes on after.
@Test func aProgramThatEndsAsASignalComesEndsItsWaitAsAnyTheSignalEnded() throws {
  let (lines, _) = try signalled(in: .endsAsTheSignalComes)
  #expect(lines.contains("refused: this process was asked to end by signal 2 (SIGINT)"), "\(lines)")
}

/// The signal is another thread's, which goes on to ask the programs to end only once the cleanup's program is ready: that
/// one is in the list then, and its start did not hold for the handler.
@Test func aProgramOfTheCleanupStartedAsASignalIsBeingHandledIsSentNothing() throws {
  let (lines, file) = try signalled(in: .cleanupAsTheSignalComes(file: itsFile))
  #expect(file == nil)
  #expect(
    lines == [
      "came first", "programs signaled first", "the cleanup's program ended with exit status 4",
      "the work went on", "cleaned up",
    ], "\(lines)")
}

/// It is called once a signal came alone, so work is not begun there either. It runs on the thread of the wait, which
/// goes on after it.
@Test(arguments: [
  (
    Place.startsInTheEndedOfItsReport(file: itsFile),
    "ended was refused: this process was asked to end by signal 2 (SIGINT): sh -c echo ran > ",
    String?.none
  ),
  (.startsInTheEndedOfItsReportAsCleanup(file: itsFile), "ended started its program", "ran\n"),
])
func aStartInTheEndedOfAReportIsMadeOnlyAsTheCleanupsAndHoldsNothingUp(
  place: Place, said: String, written: String?
) throws {
  let (lines, file) = try signalled(in: place)
  #expect(file == written)
  try #require(lines.count == 6, "\(lines)")
  #expect(
    lines[2]
      == "ended sleep \(secondsThatAProgramRuns) with signal 2 (SIGINT), killed false, may still run: nothing"
  )
  #expect(lines[3].hasPrefix(said), "\(lines)")
  #expect(
    lines.suffix(2) == [
      "refused: this process was asked to end by signal 2 (SIGINT)", "cleaned up",
    ], "\(lines)")
}

/// As any does before a signal: the process it leaves, a server the cleanup started, is neither waited for nor ended.
@Test func aProgramOfTheCleanupMayLeaveAProcessRunning() throws {
  try inFolder { folder in
    let pid = "\(folder)/pid"
    // shorter than the `secondsThatAProgramRuns` after which what it leaves ends by itself, so that one waited for fails this
    let text = try textInOneLog(
      of: try testProgram(in: .cleanupLeavesAProgram(file: pid)),
      endingWith: .exited(128 + SIGTERM))
    #expect(text.contains("the cleanup's program ended with exit status 0"), "\(text)")
    let left = try processNamed(in: pid)
    #expect(try wasRunningAndIsKilled(left))
  }
}

/// Whatever the first was. A second SIGHUP or SIGPIPE does not, as the tests of a closed terminal and of a reader that is
/// gone hold.
@Test(
  arguments: [SignalToEnd.int, .term, .hup, .pipe], [SignalToEnd.int, .term])
func aSecondSignalKillsTheProgramAndEndsTheProcessAtOnce(
  first: SignalToEnd, second: SignalToEnd
) throws {
  try inFolder { folder in
    let pid = "\(folder)/pid"
    let text = try textInOneLog(
      of: try testProgram(in: .twice(file: pid, first: first, second: second)),
      endingWith: .signaled(second.number))
    let program = try processNamed(in: pid)
    // by the signal itself, and with no word of the program's end or of a cleanup
    #expect(text == "came first\nprograms signaled first\ncame again\nprograms signaled again")
    #expect(try hasEndedOrIsKilled(program))
  }
}

/// It was sent nothing at the first, and ignores what asks it to end.
@Test(
  arguments: [SignalToEnd.int, .term], [SignalToEnd.int, .term])
func aSecondSignalKillsAProgramOfTheCleanupThatRanAsTheFirstCame(
  first: SignalToEnd, second: SignalToEnd
) throws {
  try inFolder { folder in
    let pid = "\(folder)/pid"
    let text = try textInOneLog(
      of: try testProgram(
        in: .twiceAsTheCleanupsProgramRuns(file: pid, first: first, second: second)),
      endingWith: .signaled(second.number))
    let program = try processNamed(in: pid)
    #expect(text == "came first\nprograms signaled first\ncame again\nprograms signaled again")
    #expect(try hasEndedOrIsKilled(program))
  }
}

/// As README.md and `handleSignals()` say: this process ends with nothing cleaned up, so the folder stays, with what was printed, for this
/// user alone; and the kill reaches the program's group, and not what it had started in one of its own. These calls give a program 10
/// seconds to end, so it is not the program that sends the second, once it is asked for the first: the place raises it in the
/// handler of that.
@Test(arguments: CallThatGivesText.allCases)
func aSecondSignalLeavesTheFolderOfWhatWasPrintedAndWhatTheProgramStartedInAnotherGroup(
  call: CallThatGivesText
) throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let text = try textInOneLog(
      of: try testProgram(
        in: .twiceAsATextIsPrinted(
          file: file, call: call, writingItsFolder: writingThePathOfItsFolder)),
      endingWith: .signaled(SIGINT))
    #expect(text == "came first\nprograms signaled first\ncame again\nprograms signaled again")
    #expect(try wasRunningAndIsKilled(try processNamed(in: "\(file).pid")))
    let itsFolder = try String(contentsOfFile: file, encoding: .utf8)
    // so that nothing else is removed
    try #require(
      URL(fileURLWithPath: itsFolder).lastPathComponent.hasPrefix("process-runner-"), "\(itsFolder)"
    )
    defer { try? FileManager.default.removeItem(atPath: itsFolder) }
    let rights = try FileManager.default.attributesOfItem(atPath: itsFolder)[.posixPermissions]
    #expect(rights as? Int == 0o700)
    let textOfOutput = try String(contentsOfFile: "\(itsFolder)/output", encoding: .utf8)
    #expect(textOfOutput == "printed\n")
  }
}

@Test func aSignalBetweenProgramsIsRefusedByTheWorkThatAsks() throws {
  let (lines, _) = try signalled(in: .betweenPrograms, endingWith: .exited(128 + SIGTERM))
  #expect(
    lines == [
      "came first", "programs signaled first",
      "refused: this process was asked to end by signal 15 (SIGTERM)", "cleaned up",
    ])
}

@Test func aReaderGoneAfterASignalDoesNotCutTheCleanupShort() throws {
  let (lines, _) = try signalled(in: .readerGone, endingWith: .exited(128 + SIGTERM))
  #expect(
    lines == [
      "came first", "programs signaled first",
      "refused: this process was asked to end by signal 15 (SIGTERM)", "cleaned up",
    ])
}

@Test func aReaderGoneAfterASignalEndsNoProgramOfTheCleanup() throws {
  let (lines, _) = try signalled(
    in: .readerGoneInTheCleanup(file: itsFile), endingWith: .exited(128 + SIGTERM))
  #expect(lines.contains("the cleanup's program ended with exit status 0"), "\(lines)")
}

/// As nohup starts a program with SIGHUP ignored, and a shell one it starts in the background with SIGINT: the process
/// takes none of it, and its programs start with it ignored too.
@Test(arguments: [SignalToEnd.hup, .int, .term, .pipe])
func aSignalIgnoredWhenTheProcessBeganStaysIgnoredInItAndInItsPrograms(signal: SignalToEnd) throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    // SIGHUP by nohup itself, the others as a shell leaves them
    let ignoring =
      signal == .hup ? ["nohup"] : ["sh", "-c", "trap '' \(signal.rawValue); exec \"$@\"", "sh"]
    let text = try textInOneLog(
      of: ignoring + (try testProgram(in: .ignoredFromTheStart(file: file, signal: signal))))
    #expect(text == "the work went on\ncleaned up")
    let textOfFile = try? String(contentsOfFile: file, encoding: .utf8)
    #expect(textOfFile == "survived\n")
  }
}

/// One place of each way that a signal comes to one: raised on another thread, for each signal, sent by the program that the place
/// starts, two of them, with no report, raised by a process that ignored it itself, and sent by a program to itself. The test
/// program asks `signalsItNeeds` at one line for every place, and says in each test of a place where that lacks a signal, so none more
/// has to stand here. The last two stand with their signal, and not by that property: no other test tells where it lacks theirs.
private let placesThatNeedASignal: [(place: Place, signal: SignalToEnd)] =
  (SignalToEnd.allCases.map { Place.duringAStart(file: itsFile, signal: $0) } + [
    .givesASecondReport(signal: .hup), .twice(file: itsFile, first: .int, second: .term),
    .raisesASignalItIgnoredItself(signal: .hup),
  ]).flatMap { (place: Place) in place.signalsItNeeds.map { (place, $0) } }
  + [(.withNoReport(file: itsFile), .int), (.ignoredByItself(signal: .pipe), .pipe)]

/// The library takes no such signal, so a place of the test program that needs it ends and says why before it starts anything, and
/// neither waits for it nor passes with none taken.
@Test(arguments: placesThatNeedASignal)
func aPlaceThatNeedsASignalRefusesWhereThatWasIgnoredWhenItsProcessBegan(
  place: Place, signal: SignalToEnd
) throws {
  try inFolder { folder in
    let text = try textInOneLog(
      of: ["sh", "-c", "trap '' \(signal.rawValue); exec \"$@\"", "sh"]
        + (try testProgram(in: place)), in: folder)
    #expect(
      text.hasPrefix("refused: SIG\(signal.rawValue) was ignored as this process began, "),
      "\(text)")
    #expect(
      text.hasSuffix(
        "Otherwise what started this process ignored it: look there.\ncleaned up"), "\(text)")
  }
}

/// What this process ignores itself, though before its first program, is its own: a program starts with it at its
/// default. SIGPIPE is one of the four signals the library is about, and stays ignored in this process, SIGUSR1 is none
/// of them; neither one's default leaves a core file in the folder the tests run in, as SIGQUIT's does where the limit
/// of a core is not 0.
@Test(arguments: [(SignalWhoseDefaultLeavesNoCore.pipe, SIGPIPE), (.usr1, SIGUSR1)])
func aSignalTheProcessIgnoredItselfStartsAtItsDefaultInAProgram(
  signal: SignalWhoseDefaultLeavesNoCore, number: Int32
) throws {
  let text = try textInOneLog(of: try testProgram(in: .ignoredByItself(signal: signal)))
  #expect(text == "the program ended with \(End.signaled(number))\nthe work went on\ncleaned up")
}

/// A process that ignores SIGPIPE reads the error of its write instead: one that comes ends neither its program nor its
/// work.
@Test(arguments: [
  Place.readerGoneWhereItsSignalWasIgnoredBeforeHandleSignals(file: itsFile),
  .readerGoneWhereItsSignalWasIgnoredBeforeTheFirstStart(file: itsFile),
  .readerGoneWhereItsSignalWasIgnoredAfterTheFirstStart(file: itsFile),
])
func aSIGPIPETheProcessIgnoredItselfEndsNoProgramAndNoWork(place: Place) throws {
  let (lines, _) = try signalled(in: place, endingWith: .exited(0))
  #expect(
    lines == [
      "the program ended with exit status 0, interrupted false", "the work went on", "cleaned up",
    ], "\(lines)")
}

@Test(arguments: [SignalToEnd.int, .term, .hup])
func aSignalOtherThanSIGPIPEIsTakenThoughTheProcessIgnoredItItself(signal: SignalToEnd) throws {
  let text = try textInOneLog(
    of: try testProgram(in: .raisesASignalItIgnoredItself(signal: signal)),
    endingWith: .exited(128 + signal.number))
  #expect(
    text.hasSuffix(
      "refused: this process was asked to end by \(End.signaled(signal.number))\ncleaned up"),
    "\(text)")
}

/// What a refusal says of a signal that has a handler.
private func refusalWhereAHandlerIsSet(for signals: String) -> String {
  "this process has a handler for \(signals) already, its own or one that a library in it has set, as one that reports crashes, "
    + "and what this library does at a signal would take its place, with no word of it: call handleSignals() before that handler "
    + "is set, which has that signal for itself then, so that this library asks no program to end at it; or set none, and do its "
    + "work by what the part on signals in this library's README.md names: setSignalReport(_:) as the signal comes, and a start "
    + "with atASignal: .runsAsCleanup after it"
}

/// Whether the signal's handler is that one still.
private func isHandled(_ signal: Int32, by handler: @convention(c) (Int32) -> Void) -> Bool {
  var now = sigaction()
  guard unsafe sigaction(signal, nil, &now) == 0 else { return false }
  #if canImport(Darwin)
    let own = unsafe now.__sigaction_u.__sa_handler
  #else
    let own = unsafe now.__sigaction_handler.sa_handler
  #endif
  return unsafe unsafeBitCast(own, to: UInt.self) == unsafeBitCast(handler, to: UInt.self)
}

/// The library would take its place, and this process would no longer do at the signal what it did. In a process of its own, as
/// what it does at a signal holds for all of it. Once the handler is gone the same calls take the signals.
@Test(arguments: [
  ("SIGINT", SIGINT), ("SIGTERM", SIGTERM), ("SIGHUP", SIGHUP), ("SIGPIPE", SIGPIPE),
])
func aSignalThatHasAHandlerIsNotTakenAndTheFirstStartSaysSo(name: String, signal number: Int32)
  async
{
  await #expect(processExitsWith: .success) { [name, number] in
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        let handler: @convention(c) (Int32) -> Void = { _ in }
        _ = signal(number, handler)
        let wanted = refusalWhereAHandlerIsSet(for: name)
        #expect(refusal { try handleSignals() } == wanted)
        #expect(
          refusal { try run(["true"], output: nowhere, errors: nowhere) }
            == "cannot start true: \(wanted)")
        #expect(isHandled(number, by: handler))
        // none of the others is taken either: one that comes ends this process as it did
        for other in [SIGINT, SIGTERM, SIGHUP, SIGPIPE] where other != number {
          #expect(!isHandled(other, by: handler))
          var now = sigaction()
          let read = unsafe sigaction(other, nil, &now)
          try #require(read == 0)
          #expect(now.sa_flags & Int32(SA_SIGINFO) == 0, "signal \(other)")
        }
        _ = signal(number, SIG_DFL)
        try handleSignals()
        #expect(!isHandled(number, by: handler))
        try run(["true"], output: nowhere, errors: nowhere)
      })
  }
}

@Test func eachSignalThatHasAHandlerIsNamedInTheOneRefusal() async {
  await #expect(processExitsWith: .success) {
    for number in [SIGHUP, SIGINT] { _ = signal(number) { _ in } }
    #expect(
      refusal { try handleSignals() } == refusalWhereAHandlerIsSet(for: "SIGINT and for SIGHUP"))
  }
}

/// Written by the handler of the test below, which can hold nothing of the test's own.
private let isTheTestsHandlerCalled = Atomic<Bool>(false)

/// A process sets it after the library's to have the signal for itself, and may do so for each of the four. In a process of its
/// own, as above.
@Test func aHandlerSetAfterTheSignalsWereTakenIsLeftAndRefusesNoStart() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        let handler: @convention(c) (Int32) -> Void = { _ in
          isTheTestsHandlerCalled.store(true, ordering: .sequentiallyConsistent)
        }
        // a global is made as it is first used, by a call that allocates and holds a lock: here, and not in the handler, which may
        // interrupt a thread that has that lock
        let isCalledBefore = isTheTestsHandlerCalled.load(ordering: .sequentiallyConsistent)
        #expect(!isCalledBefore)
        try handleSignals()
        for number in [SIGINT, SIGTERM, SIGHUP, SIGPIPE] { _ = signal(number, handler) }
        try handleSignals()
        try run(["true"], output: nowhere, errors: nowhere)
        for number in [SIGINT, SIGTERM, SIGHUP, SIGPIPE] { #expect(isHandled(number, by: handler)) }
        // to the process, as the thread that a test runs on takes no signal on Linux
        kill(getpid(), SIGTERM)
        let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
        while !isTheTestsHandlerCalled.load(ordering: .sequentiallyConsistent),
          interruptingSignal == nil,
          ContinuousClock.now < limit
        { usleep(1_000) }
        // it is the handler's alone then: nothing of this library's stops for it
        let isCalled = isTheTestsHandlerCalled.load(ordering: .sequentiallyConsistent)
        #expect(isCalled)
        #expect(interruptingSignal == nil)
        try run(["true"], output: nowhere, errors: nowhere)
      })
  }
}
