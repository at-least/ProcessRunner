import Foundation
import ProcessRunner
import Testing

/// The seconds that a place of the test program has. More than `timeThatOnlyAFaultTakes`, which each look inside a place
/// has (Tests/SignalledProgram/main.swift), so that a look which finds nothing says what it looked for before the place is
/// stopped. Fewer than the 300 seconds that the programs of a place run for, so that one which a fault leaves alone is not
/// waited for until it ends by itself.
private let boundOfAPlace: Duration = timeThatOnlyAFaultTakes * 2

private func signalled(
  in place: String, by signal: String? = nil, calling call: String? = nil
) throws -> (end: End, lines: [String], file: String?) {
  try inFolder { folder in
    let file = "\(folder)/file"
    let (end, text) = try attemptInOneLog(
      [try besideTheTests("signalled-program"), place, file] + [signal, call].compactMap { $0 },
      stoppingAfter: boundOfAPlace)
    return (
      end, text.split(separator: "\n").map(String.init),
      try? String(contentsOfFile: file, encoding: .utf8)
    )
  }
}

/// Whether the refusal of the signal, before the cleanup, says that the program was killed, by its words, which may be a script of
/// many lines.
private func sayTheKillAfter(signal: Int32, _ lines: [String]) -> Bool {
  lines.last == "cleaned up"
    && lines.dropLast().last?.hasSuffix(saidOfTheKill(of: "")) == true
    && lines.contains { $0.hasPrefix("refused: ended by signal \(signal). ") }
}

/// The program is sent the signal and waited for, then the process cleans up and ends by itself.
@Test(arguments: ["in-a-wait", "before-a-wait", "before-a-wait-with-no-bound"])
func aSignalReachesTheProgramAndEndsItsWaitAndTheProcessCleansUp(place: String) throws {
  let (end, lines, file) = try signalled(in: place)
  #expect(end == .exited(128 + SIGINT))
  #expect(file == "forwarded\n")
  #expect(lines.prefix(2) == ["came first", "programs signaled first"], "\(lines)")
  // the program's words are a script of many lines
  #expect(lines.contains { $0.hasPrefix("ended sh -c ") }, "\(lines)")
  #expect(lines.contains { $0.hasSuffix("killed false, may still run: nothing") }, "\(lines)")
  #expect(lines.suffix(2) == ["refused: ended by signal 2", "cleaned up"], "\(lines)")
}

@Test func aProcessThatGivesNoReportHandlesASignalTheSameAndTheLibraryPrintsNothing() throws {
  let (end, lines, file) = try signalled(in: "with-no-report")
  #expect(end == .exited(128 + SIGINT))
  #expect(file == "forwarded\n")
  #expect(lines == ["refused: ended by signal 2", "cleaned up"])
}

/// The place gives one before it starts anything, as every place does, and then another.
@Test func aReportGivenLaterTakesThePlaceOfTheFirst() throws {
  let (_, lines, _) = try signalled(in: "gives-a-second-report")
  #expect(
    lines.filter { line in
      ["came ", "programs signaled ", "ended "].contains { line.hasPrefix($0) }
    } == [
      "came to the second", "programs signaled to the second", "ended to the second",
    ], "\(lines)")
}

/// A process sent it, the program, which is the one that ended for it too.
@Test func aReportIsToldWhoSentTheSignalAndTheNumberOfTheProgramThatEnded() throws {
  let (_, lines, _) = try signalled(in: "gives-a-second-report")
  #expect(lines.contains("the sender is the program: true"), "\(lines)")
  #expect(lines.contains("the one that ended is the program: true"), "\(lines)")
}

/// `run` gives its program no other seconds to end than the library's own, so how the program ended is not looked at: a
/// machine that is held may have it killed.
@Test func aSignalInTheWaitOfRunIsWhatItThrows() throws {
  let (end, lines, _) = try signalled(in: "in-the-wait-of-run")
  #expect(end == .exited(128 + SIGINT))
  #expect(lines.suffix(2) == ["refused: ended by signal 2", "cleaned up"], "\(lines)")
}

/// Before the wait throws, one of no time too. It would run for 300 seconds, and its start gives it 1 to end. That is not how
/// long the library waits for its end once it is killed, which is 10 seconds whatever the start gave: a machine that is held for a
/// second there does not have the report say that it still runs.
@Test(arguments: ["ignored", "ignored-in-a-wait-of-no-time"])
func aProgramThatIgnoresTheSignalIsKilledAndToldSo(place: String) throws {
  let (end, lines, _) = try signalled(in: place)
  #expect(end == .exited(128 + SIGINT))
  #expect(lines.contains { $0.hasSuffix("killed true, may still run: nothing") }, "\(lines)")
  // the seconds of its start, and not the library's own 10: how long this took would not tell the two apart on a machine
  // that is held
  #expect(lines.contains("its time to end was 1.0 seconds"), "\(lines)")
  #expect(sayTheKillAfter(signal: SIGINT, lines), "\(lines)")
}

/// A program that uses this library ends at once at a second signal, its cleanup undone, so one let go of after the signal
/// it was sent, or sent one as it is let go of, is asked no second time.
@Test(arguments: ["let-go-after-the-signal", "as-one-let-go-of-ends"])
func aProgramLetGoOfIsSentOneSignalToEnd(place: String) throws {
  let (end, lines, file) = try signalled(in: place)
  #expect(end == .exited(128 + SIGINT))
  #expect(file == "cleaned\n")
  #expect(lines.contains { $0.hasSuffix("killed false, may still run: nothing") }, "\(lines)")
}

/// SIGPIPE and SIGHUP are of this process's reader and terminal, and its programs are to end. One sent the signal itself
/// would be killed once its seconds are over, with nothing cleaned up.
@Test(arguments: [("PIPE", SIGPIPE), ("HUP", SIGHUP)])
func aProgramThatIgnoresTheSignalAndCleansUpAtSIGTERMHasDoneSo(name: String, signal: Int32) throws {
  let (end, lines, file) = try signalled(
    in: "before-a-wait-for-one-that-ignores-the-signal", by: name)
  #expect(end == .exited(128 + signal))
  #expect(file == "cleaned\n")
  #expect(lines.contains { $0.hasSuffix("killed false, may still run: nothing") }, "\(lines)")
  #expect(lines.suffix(2) == ["refused: ended by signal \(signal)", "cleaned up"], "\(lines)")
}

/// A program of an interactive bash is sent SIGHUP twice as its terminal is closed, and one after a SIGINT where that is
/// done after a Ctrl-C. This process raises the SIGHUP at once after the first signal, and only then writes the file that
/// the program's cleanup waits for.
@Test(arguments: [("INT", SIGINT), ("HUP", SIGHUP)])
func aSIGHUPAfterTheFirstSignalLeavesTheProgramAndThisProcessToCleanUp(
  name: String, first: Int32
) throws {
  let (end, lines, file) = try signalled(
    in: "before-a-wait-as-the-terminal-is-closed", by: name)
  #expect(end == .exited(128 + first))
  #expect(file == "cleaned\n")
  // the report is not told of the SIGHUP. The program's shell may write a line of its own between these, that its sleep
  // was ended
  let ofTheReport = lines.filter { $0.hasPrefix("came ") || $0.hasPrefix("programs signaled ") }
  #expect(ofTheReport == ["came first", "programs signaled first"], "\(lines)")
  #expect(lines.contains { $0.hasSuffix("killed false, may still run: nothing") }, "\(lines)")
  #expect(lines.suffix(2) == ["refused: ended by signal \(first)", "cleaned up"], "\(lines)")
}

/// The program goes on at each signal, so it is killed: what it was sent before that is in the file.
@Test(arguments: [
  ("INT", SIGINT, "INT\n"), ("TERM", SIGTERM, "TERM\n"), ("HUP", SIGHUP, "TERM\n"),
  ("PIPE", SIGPIPE, "TERM\n"),
])
func aProgramIsSentSIGINTAtOneAndSIGTERMAtAnyOtherAndOnce(
  name: String, signal: Int32, sent: String
) throws {
  let (end, lines, file) = try signalled(
    in: "before-a-wait-for-one-that-writes-its-signals", by: name)
  #expect(end == .exited(128 + signal))
  #expect(file == sent)
  #expect(sayTheKillAfter(signal: signal, lines), "\(lines)")
}

/// A program starts with SIGTERM ignored where its process did, and one that does not take it by itself would be asked by
/// nothing and killed with its cleanup undone. The signal that came is one that the process did not begin with ignored.
@Test(arguments: [("HUP", SIGHUP), ("PIPE", SIGPIPE)])
func whereTheProcessBeganWithSIGTERMIgnoredAProgramIsSentTheSignalThatCame(
  name: String, signal: Int32
) throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let (end, text) = try attemptInOneLog(
      [
        "sh", "-c", "trap '' TERM; exec \"$@\"", "sh", try besideTheTests("signalled-program"),
        "before-a-wait-for-one-that-writes-its-signals", file, name,
      ], stoppingAfter: boundOfAPlace)
    #expect(end == .exited(128 + signal), "\(text)")
    let sent = try String(contentsOfFile: file, encoding: .utf8)
    #expect(sent == "\(name)\n")
    #expect(
      sayTheKillAfter(signal: signal, text.split(separator: "\n").map(String.init)), "\(text)")
  }
}

/// Whichever of the two came first is the one the program is sent, and the wait throws for the signal all the same.
@Test(arguments: [
  ("asked-to-end-before-the-signal", "TERM\n"), ("asked-to-end-after-the-signal", "INT\n"),
])
func aProgramAskedToEndAndASignalToThisProcessSendTheProgramOneSignal(place: String, sent: String)
  throws
{
  let (end, lines, file) = try signalled(in: place)
  #expect(end == .exited(128 + SIGINT))
  #expect(file == sent)
  #expect(sayTheKillAfter(signal: SIGINT, lines), "\(lines)")
}

/// The other start is held by a pipe that has no other end until the program has ended, or for `timeThatOnlyAFaultTakes`
/// where that is not seen.
@Test func anAskToEndDoesNotWaitForAnotherThreadsStart() throws {
  let (end, lines, _) = try signalled(in: "asked-to-end-during-another-start")
  #expect(end == .exited(0))
  #expect(
    lines == [
      "it ended during the other start", "the program ended with signal 15", "the work went on",
      "cleaned up",
    ], "\(lines)")
}

/// The other start is held as in `anAskToEndDoesNotWaitForAnotherThreadsStart`.
@Test func lettingGoOfAProgramDoesNotWaitForAnotherThreadsStart() throws {
  let (end, lines, _) = try signalled(in: "let-go-during-another-start")
  #expect(end == .exited(0))
  #expect(
    lines == ["it ended during the other start", "the work went on", "cleaned up"], "\(lines)")
}

/// The other start is held as in `anAskToEndDoesNotWaitForAnotherThreadsStart`.
@Test func anEndAfterWhatAProgramStartedAsksItWithNoWaitForAnotherThreadsStart() throws {
  let (end, lines, _) = try signalled(in: "ended-after-what-it-started-during-another-start")
  #expect(end == .exited(0))
  #expect(
    lines == ["it ended during the other start", "the work went on", "cleaned up"], "\(lines)")
}

/// It ignores the signal, and is ended as it is let go of alone.
@Test func afterASignalTheLookAtAProgramThrowsAndLeavesItToTheCaller() throws {
  let (end, lines, _) = try signalled(in: "asked-how-it-ended-after-the-signal")
  #expect(end == .exited(128 + SIGINT))
  try #require(lines.count == 8, "\(lines)")
  #expect(
    lines[2...3] == ["asked how it ended: ended by signal 2", "it runs after that: true"],
    "\(lines)")
  #expect(lines[4].hasSuffix("killed true, may still run: nothing"), "\(lines)")
  #expect(
    lines.suffix(3) == ["the program has ended", "the work went on", "cleaned up"], "\(lines)")
}

/// The end of the program is the signal's then, as for a wait.
@Test func afterASignalTheLookAtAProgramThatHadEndedByItselfThrowsToo() throws {
  let (end, lines, _) = try signalled(
    in: "asked-how-one-that-had-ended-did-after-the-signal")
  #expect(end == .exited(128 + SIGINT))
  #expect(lines.suffix(2) == ["refused: ended by signal 2", "cleaned up"], "\(lines)")
}

/// The signal is another thread's, which has not asked the program to end yet: the look holds until it has, and then
/// throws.
@Test func theLookAtAProgramAsASignalIsBeingHandledThrows() throws {
  let (end, lines, _) = try signalled(
    in: "asked-how-it-ended-as-the-signal-comes")
  #expect(end == .exited(128 + SIGINT))
  // the thread of the signal says that the programs were asked only after the look may go on
  let others = lines.filter { $0 != "programs signaled first" }
  #expect(others.prefix(3) == ["came first", "came is over", "it threw"], "\(lines)")
  #expect(others.suffix(2) == ["refused: ended by signal 2", "cleaned up"], "\(lines)")
}

@Test func theLookAtAProgramOfTheCleanupGivesItsEndAfterASignal() throws {
  let (end, lines, _) = try signalled(
    in: "asked-how-the-cleanups-program-ended")
  #expect(end == .exited(128 + SIGTERM))
  #expect(
    lines.suffix(4) == [
      "as it runs: nil", "the cleanup's program ended with exit status 4", "the work went on",
      "cleaned up",
    ], "\(lines)")
}

/// It was sent no signal yet, so it is asked to end before it is killed.
@Test func aProgramOfTheCleanupThatIsLetGoOfIsAskedToEnd() throws {
  let (_, lines, file) = try signalled(in: "let-go-in-the-cleanup")
  #expect(file == "cleaned\n", "\(lines)")
}

/// The end of the program is the signal's then, and no work goes on after it.
@Test(arguments: ["as-one-past-its-time-ends", "as-one-ends-after-what-it-started"])
func aSignalThatComesWhileAProgramIsBeingEndedEndsTheWaitToo(place: String) throws {
  let (end, lines, _) = try signalled(in: place)
  #expect(end == .exited(128 + SIGINT))
  #expect(lines.suffix(2) == ["refused: ended by signal 2", "cleaned up"], "\(lines)")
}

/// The program uses this library, and asks what it started by the signal. A SIGTERM of this process's beside that would be the
/// second signal, at which one that handles signals so ends at once, its cleanup undone.
@Test(arguments: ["before-the-first-look", "in-the-first-look"])
func anEndAfterWhatAProgramStartedLeavesThatToTheProgramOnceASignalHasCome(when: String) throws {
  let (end, lines, file) = try signalled(
    in: "ends-one-after-what-it-started-as-a-signal-comes", by: when)
  #expect(end == .exited(128 + SIGINT))
  #expect(file == "INT\n")
  #expect(lines.suffix(2) == ["refused: ended by signal 2", "cleaned up"], "\(lines)")
}

/// So that a cleanup meets nothing still writing in what it removes.
@Test func everyProcessOfTheProgramsGroupIsWaitedForBeforeTheCleanup() throws {
  let (end, lines, file) = try signalled(in: "group")
  #expect(end == .exited(128 + SIGINT), "\(lines)")
  #expect(file == "late\n")
  #expect(lines.last == "cleaned up")
}

/// `swift test` starts the process that holds its tests in a group of its own, which no signal to the program's
/// reaches.
/// A program that has ended by then is no longer named as the parent of what it started.
@Test(arguments: ["other-group", "other-group-of-one-that-ends-at-once"])
func aSignalEndsWhatTheProgramStartedInAnotherGroup(place: String) throws {
  try inFolder { folder in
    let pid = "\(folder)/pid"
    let (end, text) = try attemptInOneLog(
      [try besideTheTests("signalled-program"), place, pid], stoppingAfter: boundOfAPlace)
    #expect(end == .exited(128 + SIGINT), "\(text)")
    let started = try processNamed(in: pid)
    // for `other-group` the library waits a second for its end, and 10 once it is killed, and then no more
    #expect(try hasEndedOrIsKilled(started))
  }
}

/// The end that is no longer to be had is the signal's all the same.
@Test(arguments: [
  "waited-for-elsewhere", "waited-for-elsewhere-and-ended-after-what-it-started",
])
func aProgramTheSignalEndedAndThisProcessWaitedForItselfEndsItsWaitAsTheSignal(place: String) throws
{
  let (end, lines, _) = try signalled(in: place)
  #expect(end == .exited(128 + SIGINT))
  let pid = try #require(
    Int32(
      lines.dropFirst(2).first?.firstMatch(of: /What the program ([0-9]+) left/)?.output.1 ?? ""),
    "\(lines)")
  #expect(
    lines.dropFirst(2) == [
      "ended sleep 300 with an end not known, killed false, may still run: \(isSentNothingMore(leftBy: pid))",
      "refused: ended by signal 2. \(isSentNothingMore(leftBy: pid))", "cleaned up",
    ], "\(lines)")
}

/// Its number may be another's by then. Here it is that of its group still, in which one process writes each signal that it is
/// sent. Neither the handler of the first signal nor the wait that throws for it sends any, and that of a second kills nothing.
@Test(arguments: [
  ("a-signal-comes-after-one-was-waited-for-elsewhere", End.exited(128 + SIGINT)),
  ("two-signals-come-after-one-was-waited-for-elsewhere", .signaled(SIGINT)),
])
func aSignalSendsNothingToTheNumberOfAProgramThatThisProcessWaitedForItself(
  place: String, ended: End
) throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let (end, text) = try attemptInOneLog(
      [try besideTheTests("signalled-program"), place, file], stoppingAfter: boundOfAPlace)
    let left = try processNamed(in: "\(file).pid")
    #expect(try wasRunningAndIsKilled(left))
    #expect(!FileManager.default.fileExists(atPath: file), "it was sent a signal")
    #expect(end == ended, "\(text)")
    if place.hasPrefix("two") { return }
    // nothing else tells that it runs on
    let pid = try #require(
      Int32(text.firstMatch(of: /its number is ([0-9]+)\n/)?.output.1 ?? ""), "\(text)")
    let refused = "ended by signal 2. \(isSentNothingMore(leftBy: pid))"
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
    let (end, text) = try attemptInOneLog(
      [
        try besideTheTests("signalled-program"),
        "a-second-signal-comes-as-what-one-left-is-ended", file,
      ], stoppingAfter: boundOfAPlace)
    let left = try processNamed(in: "\(file).pid")
    #expect(try hasEndedOrIsKilled(left))
    #expect(try String(contentsOfFile: file, encoding: .utf8) == "INT\n")
    #expect(end == .signaled(SIGINT), "\(text)")
  }
}

/// The program itself was killed and is waited for by then. What it left in its group is asked by the signal, and not only killed once
/// its time is over: here a second signal kills it, once it has written the first.
@Test func aSignalAsksWhatAKilledProgramLeftInItsGroupToEnd() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let (end, text) = try attemptInOneLog(
      [
        try besideTheTests("signalled-program"),
        "a-signal-comes-as-what-a-killed-one-left-is-ended", file,
      ], stoppingAfter: boundOfAPlace)
    let left = try processNamed(in: "\(file).pid")
    #expect(try hasEndedOrIsKilled(left))
    #expect((try? String(contentsOfFile: file, encoding: .utf8)) == "INT\n", "\(text)")
    #expect(end == .signaled(SIGINT), "\(text)")
  }
}

/// It throws for no signal, and gives up a program whose number may be another's: nothing says that it ended that one.
@Test func aProgramThatThisProcessWaitedForItselfIsNotToldOfAsKilledFirstAfterASignal() throws {
  let (_, lines, _) = try signalled(in: "waited-for-elsewhere-and-killed-first")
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
      let (_, text) = try attemptInOneLog(
        [
          try besideTheTests("signalled-program"),
          "ends-one-that-left-an-ended-process-in-its-group",
          "\(folder)/file",
        ], stoppingAfter: boundOfAPlace)
      #expect(
        text.contains(" with exit status 0, killed false, may still run: nothing\n"), "\(text)")
      #expect(text.hasSuffix("\nrefused: ended by signal 2\ncleaned up"), "\(text)")
    }
  }

  /// `killThenEndWhatItStarted()` reads the system's processes and holds for the handler of a signal before it kills. Here that handler takes
  /// the program's end meanwhile, on another thread, as a wait of this process's own for any child may: the number may be
  /// another's from then on, and a SIGKILL would end that one. On Linux alone, whose /proc says that the thread holds.
  @Test
  func aProgramWhoseEndIsTakenWhileTheCallThatKillsItReadsTheProcessesIsRefusedAndNotToldOfAsEnded()
    throws
  {
    let (_, lines, _) = try signalled(in: "waited-for-elsewhere-as-it-is-killed-first")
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
    let (end, lines, _) = try signalled(in: "no-file-left-to-open-after-the-signal")
    #expect(end == .exited(128 + SIGINT))
    #expect(
      lines.suffix(3) == [
        causeGiven,
        "refused: ended by signal 2. \(whatItStartedIsNotKnown(of: try programNotKnown(in: lines)))",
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
    let (_, lines, _) = try signalled(in: "killed-first-after-a-signal-with-no-file-left-to-open")
    let pid = try programNotKnown(in: lines)
    #expect(
      lines.suffix(3) == [
        "why the processes were not read: \"no file was left to open as the signal came\"",
        "refused: sleep 300 had ended with signal 2 before this call sent it anything, and what it had left was to be ended too. "
          + whatItStartedIsNotKnown(of: pid, when: " as the signal came"), "cleaned up",
      ], "\(lines)")
  }

  /// The value is there after a signal, and with no word of it: these calls throw for none, and the handler could not read
  /// the processes, but neither can the call. So it is the call's cause that is said, with what mends that.
  @Test(arguments: ["killThenEndWhatItStarted", "processes", "wait-for-one-of-the-cleanup"])
  func aCallThatThrowsForNoSignalGivesTheCauseOfItsOwnAfterOneToo(call: String) throws {
    let (end, lines, _) = try signalled(
      in: "refused-after-a-signal-with-still-no-file-left-to-open", by: call)
    #expect(end == .exited(128 + SIGINT))
    let numbers = lines.compactMap { $0.wholeMatch(of: /its number is ([0-9]+)/)?.output.1 }
    let pid = try #require(numbers.first, "\(lines)")
    let notKnown = "\(whatItStartedIsNotKnown(of: pid))\(limitOfOpenFiles)"
    let said =
      switch call {
      case "killThenEndWhatItStarted":
        [
          "refused: sleep 300 had ended with signal 2 before this call sent it anything, and what it had left was to be ended too. "
            + notKnown
        ]
      case "processes":
        [
          "refused: what the program \(pid) had started cannot be named, as the system's processes could not be read (no file was "
            + "left to open): look for it with ps -eo pid,ppid,pgid,args\(limitOfOpenFiles)"
        ]
      default: ["it ended with \(stoppedAfter1Second). \(notKnown)", "the work went on"]
      }
    let ofTheCall = lines.filter { !$0.hasPrefix("ended sleep 300 ") }
    // `processes()` ends nothing, so what may still run is not its to say: it throws for this cause alone
    let given = call == "processes" ? noCauseGiven : causeGiven
    #expect(ofTheCall.suffix(said.count + 2) == [given] + said + ["cleaned up"], "\(lines)")
  }

  /// The processes that run are files there, and what a program started is then not known.
  @Test func aSignalThatComesWithNoFileLeftToOpenSaysThatWhatTheProgramsStartedMayRunOn() throws {
    let (end, lines, _) = try signalled(in: "no-file-left-to-open")
    #expect(end == .exited(128 + SIGINT))
    #expect(
      lines.contains {
        $0.hasPrefix("refused: ended by signal 2. What the program ")
          && $0.contains("may still run")
      }, "\(lines)")
    #expect(lines.contains("\(causeGiven.dropLast()) as the signal came\""), "\(lines)")
  }
#endif

/// It is in no list yet as the handler asks the programs to end, so its start asks it, by what the handler asks by. The
/// place waits for the end of the program before the library does, which would ask one that was not asked.
@Test(arguments: [("INT", SIGINT, SIGINT), ("PIPE", SIGPIPE, SIGTERM)])
func aProgramOfTheWorksIsAskedToEndAtASignalThatComesDuringItsStart(
  name: String, number: Int32, sent: Int32
) throws {
  let (end, lines, _) = try signalled(in: "during-a-start", by: name)
  #expect(end == .exited(128 + number))
  #expect(
    lines.dropFirst(2) == [
      "the start's program was ended by signal \(sent)",
      "ended sleep 300 with signal \(sent), killed false, may still run: nothing",
      "refused: ended by signal \(number)",
      "cleaned up",
    ], "\(lines)")
}

/// The program ends once a file is there that is written after its start, which would have asked it by then.
@Test(arguments: [("INT", SIGINT), ("PIPE", SIGPIPE)])
func aProgramOfTheCleanupIsSentNothingAtASignalThatComesDuringItsStart(name: String, number: Int32)
  throws
{
  let (end, lines, file) = try signalled(in: "during-a-start-of-the-cleanup", by: name)
  #expect(end == .exited(128 + number))
  #expect(file == nil)
  #expect(
    lines == [
      "came first", "programs signaled first",
      "the start's program ended by itself with exit status 4", "the work went on", "cleaned up",
    ], "\(lines)")
}

/// The cleanup's program writes each signal it is sent, and ends once a file is there that is written after the signal.
/// The report is told of the work's alone.
@Test(arguments: [("INT", SIGINT), ("TERM", SIGTERM)], ["wait", "howItEnded"])
func atASignalAProgramOfTheWorksIsAskedToEndAndOneOfTheCleanupRunsToItsEnd(
  signal: (name: String, number: Int32), call: String
) throws {
  let (end, lines, file) = try signalled(
    in: "one-of-each-kind-runs-as-the-signal-comes", by: signal.name, calling: call)
  #expect(end == .exited(128 + signal.number))
  #expect(file == nil)
  let looks =
    call == "howItEnded"
    ? ["as it runs: nil", "once it has ended: Optional(exit status 4)"] : []
  #expect(
    lines == [
      "came first", "programs signaled first",
      "ended sleep 300 with signal \(signal.number), killed false, may still run: nothing",
      "the work's wait threw: ended by signal \(signal.number)",
    ] + looks + [
      "the cleanup's program ended with exit status 4",
      "refused: ended by signal \(signal.number): true was not started, as no work is begun after a signal",
      "cleaned up",
    ], "\(lines)")
}

/// By SIGTERM at a SIGINT too, as what asks it then is not the signal, and the report is not told of it. One killed at once
/// is asked nothing, and one that `askToEnd()` asked before the signal is asked nothing more at it.
@Test(arguments: [
  ("let-go", "TERM\n", String?.none), ("killThenEndWhatItStarted", nil, nil),
  ("askToEnd", "TERM\n", "the cleanup's program ended with exit status 4"),
  ("askToEnd-before-the-signal", "TERM\n", "the cleanup's program ended with exit status 4"),
  ("end", "TERM\n", "the cleanup's program ended with \(stoppedByItsCaller)"),
])
func aProgramOfTheCleanupThatRanAsTheSignalCameIsAskedToEndOnceByWhatEndsIt(
  call: String, sent: String?, said: String?
) throws {
  let (end, lines, file) = try signalled(
    in: "ends-the-cleanups-program-that-ran-as-the-signal-came", by: "INT", calling: call)
  #expect(end == .exited(128 + SIGINT))
  #expect(file == sent)
  #expect(
    lines == ["came first", "programs signaled first"] + [said].compactMap { $0 }
      + ["the work went on", "cleaned up"], "\(lines)")
}

/// As with no signal: what it started in a group of its own is asked, once, and the program is sent nothing and ends by
/// itself, once that has.
@Test func aProgramOfTheCleanupThatRanAsTheSignalCameIsEndedAfterWhatItStarted() throws {
  let (end, lines, file) = try signalled(
    in: "ends-the-cleanups-program-after-what-it-started")
  #expect(end == .exited(128 + SIGINT))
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
    // shorter than the 300 seconds after which what it leaves ends by itself, so that one waited for fails this
    let (end, text) = try attemptInOneLog(
      [
        try besideTheTests("signalled-program"),
        "the-cleanups-program-ends-by-itself-and-leaves-another-group", pid,
      ], stoppingAfter: boundOfAPlace)
    let left = try processNamed(in: pid)
    #expect(end == .exited(128 + SIGINT))
    #expect(
      text == "came first\nprograms signaled first\nthe work went on\ncleaned up", "\(text)")
    #expect(try wasRunningAndIsKilled(left))
  }
}

/// A place in the list of programs is given again, and what it held of the cleanup's program is not the next one's.
@Test func aProgramOfTheWorksIsAskedToEndWhereOneOfTheCleanupRanBefore() throws {
  let (end, lines, file) = try signalled(
    in: "the-works-program-runs-where-one-of-the-cleanups-did")
  #expect(end == .exited(128 + SIGINT))
  #expect(file == "INT\n")
  #expect(sayTheKillAfter(signal: SIGINT, lines), "\(lines)")
}

/// The program would write the file. The refusal goes on with what was not started, which
/// `aStartRefusedAfterASignalNamesTheProgramNotStartedAndNoMend` compares.
@Test(arguments: [
  "running-refused-after-a-signal", "run-refused-after-a-signal", "attempt-refused-after-a-signal",
  "answer-refused-after-a-signal",
])
func aStartOfTheWorksThrowsAfterASignalAndStartsNothing(place: String) throws {
  let (end, lines, file) = try signalled(in: place)
  #expect(end == .exited(128 + SIGTERM))
  #expect(file == nil)
  #expect(lines.count == 4, "\(lines)")
  #expect(lines.prefix(2) == ["came first", "programs signaled first"], "\(lines)")
  #expect(lines.contains { $0.hasPrefix("refused: ended by signal 15: ") }, "\(lines)")
  #expect(lines.last == "cleaned up", "\(lines)")
}

/// The whole of it, as a program prints it to the people who run it: nothing is wrong that they, or who writes the
/// program, would mend. The program not started is of more words than a refusal names.
@Test func aStartRefusedAfterASignalNamesTheProgramNotStartedAndNoMend() throws {
  let (_, lines, _) = try signalled(in: "many-words-refused-after-a-signal")
  #expect(
    lines.dropFirst(2) == [
      "refused: ended by signal 15: echo 1 2 3 4 5 6 7 8 9 10 11 and 2 more words was not started, as no "
        + "work is begun after a signal",
      "cleaned up",
    ], "\(lines)")
}

/// The program writes the file.
@Test(arguments: [
  "running-in-the-cleanup", "run-in-the-cleanup", "attempt-in-the-cleanup", "answer-in-the-cleanup",
])
func aStartOfTheCleanupIsMadeAfterASignal(place: String) throws {
  let (end, lines, file) = try signalled(in: place)
  #expect(end == .exited(128 + SIGTERM))
  #expect(file == "ran\n")
  #expect(
    lines == ["came first", "programs signaled first", "the work went on", "cleaned up"], "\(lines)"
  )
}

/// The signal is another thread's, which has not asked the programs to end yet. That thread says that it has only after
/// the start may go on, so the place of that line among the others is not looked at.
@Test func aStartOfTheWorksIsRefusedAsASignalIsBeingHandled() throws {
  let (end, lines, file) = try signalled(in: "refused-as-the-signal-comes")
  #expect(end == .exited(128 + SIGINT))
  #expect(file == nil)
  let others = lines.filter { $0 != "programs signaled first" }
  #expect(others.count == 3, "\(lines)")
  #expect(others.first == "came first", "\(lines)")
  #expect(others.contains { $0.hasPrefix("refused: ended by signal 2: ") }, "\(lines)")
  #expect(others.last == "cleaned up", "\(lines)")
}

#if os(Linux)
  /// The signal is another thread's, which has not read the processes yet: a start, or work that starts no program and
  /// asks, that throws before it has would not say that they could not be read. A start says first what it did not start.
  @Test(arguments: [
    (
      "refused-as-the-signal-comes-with-no-file-left-to-open",
      " was not started, as no work is begun after a signal"
    ),
    ("asks-as-the-signal-comes-with-no-file-left-to-open", "refused: ended by signal 2"),
  ])
  func aRefusalAsASignalIsBeingHandledSaysThatWhatTheProgramsStartedMayRunOn(
    place: String, before: String
  ) throws {
    let (end, lines, file) = try signalled(in: place)
    #expect(end == .exited(128 + SIGINT))
    #expect(file == nil)
    #expect(
      lines.contains {
        $0.hasPrefix("refused: ended by signal 2")
          && $0.contains(
            "\(before). What the programs had started in groups of their own may still run, which is not known, as the system's "
              + "processes could not be read as the signal came (no file was left to open): look for it with ps -eo pid,ppid,pgid,args, by "
              + "its words, and end what you know to be theirs")
      }, "\(lines)")
    #expect(lines.contains("\(causeGiven.dropLast()) as the signal came\""), "\(lines)")
  }
#endif

@Test func aStartOfNoSuchProgramAfterASignalSaysThatThereIsNone() throws {
  let (end, lines, _) = try signalled(in: "no-such-program-after-a-signal")
  #expect(end == .exited(128 + SIGTERM))
  #expect(
    lines.contains { $0.hasPrefix("refused: cannot start no-such-program: ") }, "\(lines)")
}

/// Its end is not taken for one the work goes on after.
@Test func aProgramThatEndsAsASignalComesEndsItsWaitAsAnyTheSignalEnded() throws {
  let (end, lines, _) = try signalled(in: "ends-as-the-signal-comes")
  #expect(end == .exited(128 + SIGINT))
  #expect(lines.contains("refused: ended by signal 2"), "\(lines)")
}

/// The signal is another thread's, which goes on to ask the programs to end only once the cleanup's program is ready: that
/// one is in the list then, and its start did not hold for the handler.
@Test func aProgramOfTheCleanupStartedAsASignalIsBeingHandledIsSentNothing() throws {
  let (end, lines, file) = try signalled(in: "cleanup-as-the-signal-comes")
  #expect(end == .exited(128 + SIGINT))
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
    "starts-in-the-ended-of-its-report", "ended was refused: ended by signal 2: sh -c echo ran > ",
    String?.none
  ),
  ("starts-in-the-ended-of-its-report-as-cleanup", "ended started its program", "ran\n"),
])
func aStartInTheEndedOfAReportIsMadeOnlyAsTheCleanupsAndHoldsNothingUp(
  place: String, said: String, written: String?
) throws {
  let (end, lines, file) = try signalled(in: place)
  #expect(end == .exited(128 + SIGINT), "\(lines)")
  #expect(file == written)
  try #require(lines.count == 6, "\(lines)")
  #expect(lines[2] == "ended sleep 300 with signal 2, killed false, may still run: nothing")
  #expect(lines[3].hasPrefix(said), "\(lines)")
  #expect(lines.suffix(2) == ["refused: ended by signal 2", "cleaned up"], "\(lines)")
}

/// As any does before a signal: the process it leaves, a server the cleanup started, is neither waited for nor ended.
@Test func aProgramOfTheCleanupMayLeaveAProcessRunning() throws {
  try inFolder { folder in
    let pid = "\(folder)/pid"
    // shorter than the 300 seconds after which what it leaves ends by itself, so that one waited for fails this
    let (end, text) = try attemptInOneLog(
      [try besideTheTests("signalled-program"), "cleanup-leaves-a-program", pid],
      stoppingAfter: boundOfAPlace)
    #expect(end == .exited(128 + SIGTERM))
    #expect(text.contains("the cleanup's program ended with exit status 0"), "\(text)")
    let left = try processNamed(in: pid)
    #expect(try wasRunningAndIsKilled(left))
  }
}

/// Whatever the first was. A second SIGHUP or SIGPIPE does not, as the tests of a closed terminal and of a reader that is
/// gone hold.
@Test(
  arguments: ["INT", "TERM", "HUP", "PIPE"], [(name: "INT", number: SIGINT), ("TERM", SIGTERM)])
func aSecondSignalKillsTheProgramAndEndsTheProcessAtOnce(
  first: String, second: (name: String, number: Int32)
) throws {
  try inFolder { folder in
    let pid = "\(folder)/pid"
    let (end, text) = try attemptInOneLog(
      [try besideTheTests("signalled-program"), "twice", pid, first, second.name],
      stoppingAfter: boundOfAPlace)
    let program = try processNamed(in: pid)
    // by the signal itself, and with no word of the program's end or of a cleanup
    #expect(end == .signaled(second.number))
    #expect(text == "came first\nprograms signaled first\ncame again\nprograms signaled again")
    #expect(try hasEndedOrIsKilled(program))
  }
}

/// It was sent nothing at the first, and ignores what asks it to end.
@Test(
  arguments: [(name: "INT", number: SIGINT), ("TERM", SIGTERM)],
  [(name: "INT", number: SIGINT), ("TERM", SIGTERM)])
func aSecondSignalKillsAProgramOfTheCleanupThatRanAsTheFirstCame(
  first: (name: String, number: Int32), second: (name: String, number: Int32)
) throws {
  try inFolder { folder in
    let pid = "\(folder)/pid"
    let (end, text) = try attemptInOneLog(
      [
        try besideTheTests("signalled-program"), "twice-as-the-cleanups-program-runs", pid,
        first.name, second.name,
      ], stoppingAfter: boundOfAPlace)
    let program = try processNamed(in: pid)
    #expect(end == .signaled(second.number))
    #expect(text == "came first\nprograms signaled first\ncame again\nprograms signaled again")
    #expect(try hasEndedOrIsKilled(program))
  }
}

@Test func aSignalBetweenProgramsIsRefusedByTheWorkThatAsks() throws {
  let (end, lines, _) = try signalled(in: "between-programs")
  #expect(end == .exited(128 + SIGTERM))
  #expect(
    lines == ["came first", "programs signaled first", "refused: ended by signal 15", "cleaned up"])
}

@Test func aReaderGoneAfterASignalDoesNotCutTheCleanupShort() throws {
  let (end, lines, _) = try signalled(in: "reader-gone")
  #expect(end == .exited(128 + SIGTERM))
  #expect(
    lines == ["came first", "programs signaled first", "refused: ended by signal 15", "cleaned up"])
}

@Test func aReaderGoneAfterASignalEndsNoProgramOfTheCleanup() throws {
  let (end, lines, _) = try signalled(in: "reader-gone-in-the-cleanup")
  #expect(end == .exited(128 + SIGTERM))
  #expect(lines.contains("the cleanup's program ended with exit status 0"), "\(lines)")
}

/// As nohup starts a program with SIGHUP ignored, and a shell one it starts in the background with SIGINT: the process
/// takes none of it, and its programs start with it ignored too.
@Test(arguments: ["HUP", "INT", "TERM", "PIPE"])
func aSignalIgnoredWhenTheProcessBeganStaysIgnoredInItAndInItsPrograms(signal: String) throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    // SIGHUP by nohup itself, the others as a shell leaves them
    let ignoring =
      signal == "HUP" ? ["nohup"] : ["sh", "-c", "trap '' \(signal); exec \"$@\"", "sh"]
    let (end, text) = try attemptInOneLog(
      ignoring + [try besideTheTests("signalled-program"), "ignored-from-the-start", file, signal],
      stoppingAfter: boundOfAPlace)
    #expect(end == .exited(0), "\(text)")
    #expect(text == "the work went on\ncleaned up")
    #expect((try? String(contentsOfFile: file, encoding: .utf8)) == "survived\n")
  }
}

/// By the signal that each needs, as `trap` names it, and as the refusal does. `second` is the place's second word, nil
/// where that names a file. The signal is its third word too, which a place that takes none leaves unread.
private let placesThatNeedASignal:
  [(place: String, second: String?, signal: String, said: String)] =
    [
      "let-go-after-the-signal", "let-go-in-the-cleanup", "refused-as-the-signal-comes", "group",
      "in-a-wait", "gives-a-second-report", "in-the-wait-of-run",
      "attempts-one-that-sends-the-signal", "with-no-report",
      "other-group", "twice",
      "as-one-let-go-of-ends", "as-one-past-its-time-ends", "as-one-ends-after-what-it-started",
      "cleanup-as-the-signal-comes", "during-a-start-of-the-cleanup",
      "one-of-each-kind-runs-as-the-signal-comes",
      "ends-the-cleanups-program-that-ran-as-the-signal-came",
      "ends-the-cleanups-program-after-what-it-started",
      "the-cleanups-program-ends-by-itself-and-leaves-another-group",
      "the-works-program-runs-where-one-of-the-cleanups-did", "twice-as-the-cleanups-program-runs",
    ].map { (place: $0, second: nil, signal: "INT", said: "SIGINT") }
    + [
      "reader-gone-where-its-signal-was-ignored-before-handleSignals",
      "reader-gone-where-its-signal-was-ignored-before-the-first-start",
      "reader-gone-where-its-signal-was-ignored-after-the-first-start",
      "reader-gone", "reader-gone-in-the-cleanup",
    ].map { (place: $0, second: nil, signal: "PIPE", said: "SIGPIPE") }
    + ["PIPE", "HUP"].flatMap { signal in
      [
        "before-a-wait-for-one-that-ignores-the-signal",
        "before-a-wait-for-one-that-writes-its-signals", "during-a-start",
      ].map { (place: $0, second: nil, signal: signal, said: "SIG\(signal)") }
    }
    + [
      (place: "ignored-by-itself", second: "PIPE", signal: "PIPE", said: "SIGPIPE"),
      (
        place: "before-a-wait-as-the-terminal-is-closed", second: nil, signal: "HUP",
        said: "SIGHUP"
      ),
      (
        place: "raises-a-signal-it-ignored-itself", second: "\(SIGHUP)", signal: "HUP",
        said: "signal \(SIGHUP)"
      ),
    ]

/// The library takes no such signal, so a place of the test program that needs it ends and says why, and neither waits
/// for it nor passes with none taken: raised on the thread that starts the programs, raised on another, sent by the
/// program, raised by a process that ignored it itself, sent by a program to itself.
@Test(arguments: placesThatNeedASignal)
func aPlaceThatNeedsASignalRefusesWhereThatWasIgnoredWhenItsProcessBegan(
  place: String, second: String?, signal: String, said: String
) throws {
  try inFolder { folder in
    let (end, text) = try attemptInOneLog(
      [
        "sh", "-c", "trap '' \(signal); exec \"$@\"", "sh",
        try besideTheTests("signalled-program"), place, second ?? "\(folder)/file",
        signal,
      ], stoppingAfter: boundOfAPlace)
    #expect(end == .exited(0), "\(text)")
    // the shell that let-go-after-the-signal started may say, before the refusal, that its sleep was ended
    #expect(text.contains("refused: \(said) was ignored as this process began, "), "\(text)")
    #expect(
      text.hasSuffix(
        "Otherwise what started this process ignored it: look there.\ncleaned up"), "\(text)")
  }
}

/// What this process ignores itself, though before its first program, is its own: a program starts with it at its
/// default. SIGPIPE is one of the four signals the library is about, and stays ignored in this process, SIGUSR1 is none
/// of them; neither one's default leaves a core file in the folder the tests run in, as SIGQUIT's does where the limit
/// of a core is not 0.
@Test(arguments: [("PIPE", SIGPIPE), ("USR1", SIGUSR1)])
func aSignalTheProcessIgnoredItselfStartsAtItsDefaultInAProgram(name: String, signal: Int32) throws
{
  let (end, text) = try attemptInOneLog(
    [
      try besideTheTests("signalled-program"), "ignored-by-itself", name,
    ], stoppingAfter: boundOfAPlace)
  #expect(end == .exited(0), "\(text)")
  #expect(text == "the program ended with signal \(signal)\nthe work went on\ncleaned up")
}

/// A process that ignores SIGPIPE reads the error of its write instead: one that comes ends neither its program nor its
/// work.
@Test(arguments: [
  "reader-gone-where-its-signal-was-ignored-before-handleSignals",
  "reader-gone-where-its-signal-was-ignored-before-the-first-start",
  "reader-gone-where-its-signal-was-ignored-after-the-first-start",
])
func aSIGPIPETheProcessIgnoredItselfEndsNoProgramAndNoWork(place: String) throws {
  let (end, lines, _) = try signalled(in: place)
  #expect(end == .exited(0))
  #expect(
    lines == [
      "the program ended with exit status 0, interrupted false", "the work went on", "cleaned up",
    ], "\(lines)")
}

@Test(arguments: [SIGINT, SIGTERM, SIGHUP])
func aSignalOtherThanSIGPIPEIsTakenThoughTheProcessIgnoredItItself(signal: Int32) throws {
  let (end, text) = try attemptInOneLog(
    [
      try besideTheTests("signalled-program"), "raises-a-signal-it-ignored-itself", "\(signal)",
    ], stoppingAfter: boundOfAPlace)
  #expect(end == .exited(128 + signal), "\(text)")
  #expect(text.hasSuffix("refused: ended by signal \(signal)\ncleaned up"), "\(text)")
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
      try #require(unsafe sigaction(other, nil, &now) == 0)
      #expect(now.sa_flags & Int32(SA_SIGINFO) == 0, "signal \(other)")
    }
    _ = signal(number, SIG_DFL)
    try handleSignals()
    #expect(!isHandled(number, by: handler))
    try run(["true"], output: nowhere, errors: nowhere)
  }
}

@Test func eachSignalThatHasAHandlerIsNamedInTheOneRefusal() async {
  await #expect(processExitsWith: .success) {
    for number in [SIGHUP, SIGINT] { _ = signal(number) { _ in } }
    #expect(
      refusal { try handleSignals() } == refusalWhereAHandlerIsSet(for: "SIGINT and for SIGHUP"))
  }
}

/// A process sets it after the library's to have the signal for itself, and may do so for each of the four. In a process of its
/// own, as above.
@Test func aHandlerSetAfterTheSignalsWereTakenIsLeftAndRefusesNoStart() async {
  await #expect(processExitsWith: .success) {
    let handler: @convention(c) (Int32) -> Void = { _ in }
    try handleSignals()
    for number in [SIGINT, SIGTERM, SIGHUP, SIGPIPE] { _ = signal(number, handler) }
    try handleSignals()
    try run(["true"], output: nowhere, errors: nowhere)
    for number in [SIGINT, SIGTERM, SIGHUP, SIGPIPE] { #expect(isHandled(number, by: handler)) }
  }
}
