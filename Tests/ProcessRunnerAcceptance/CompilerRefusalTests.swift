import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

/// The compiler's errors of each call and all it said, on the sources as they are and calls that no test can hold, as they do
/// not build. Each is a statement, which may name a `program`, an `end`, what a report was `told` and what was thrown, as `refused`.
private func compilersErrors(
  ofEach calls: [String]
) throws -> (errors: [[String]], text: String) {
  try inFolder { folder in
    let words = try compilersWords(["-typecheck"], in: folder)
    let lines = calls.enumerated().map {
      "func call\($0)(_ mark: AtASignal, _ program: consuming Running, _ end: End, _ told: EndedProgram, _ refused: Refused) throws { \($1) }\n"
    }
    let file = "\(folder)/call.swift"
    try Data(lines.joined().utf8).write(to: URL(fileURLWithPath: file))
    let text = try attemptInOneLog(words + [file], stoppingAfter: timeThatOnlyAFaultTakes).log
    let errors = calls.indices.map { index in
      text.split(separator: "\n").filter { $0.contains("call.swift:\(index + 1):") }
        .compactMap { $0.firstMatch(of: /: (?:error|warning): (.+)/).map { String($0.output.1) } }
    }
    return (errors, text)
  }
}

private let toFiles = "output: .ofThisProcess, errors: .ofThisProcess"
/// Each of the calls that takes one, with an `input:` behind what stands before that argument.
private func alsoWithAnInput(_ calls: [String], behind argument: String) -> [String] {
  calls.filter { !$0.contains("programOnPath") }
    .map { $0.replacing(argument, with: "\(argument), input: \"names\"") }
}

private let marked = "stoppingAfter: .seconds(60), atASignal: .runsAsCleanup"

@Test func aDictionaryGivenAsTheEnvironmentIsRefusedByTheCompilerWithTheWordsToWrite() throws {
  let dictionary = "environment: [\"A\": \"1\"]"
  let withNoInput = [
    "try run([\"true\"], \(dictionary), \(toFiles))",
    "try run([\"true\"], \(dictionary), \(toFiles), \(marked))",
    "try attempt([\"true\"], \(dictionary))",
    "try attempt([\"true\"], \(dictionary), \(marked))",
    "try attemptInBytes([\"true\"], \(dictionary))",
    "try attemptInBytes([\"true\"], \(dictionary), \(marked))",
    "try attemptInOneLog([\"true\"], \(dictionary))",
    "try attemptInOneLog([\"true\"], \(dictionary), \(marked))",
    "try answer([\"true\"], \(dictionary))",
    "try answer([\"true\"], \(dictionary), \(marked))",
    "try Running([\"true\"], \(dictionary), \(toFiles))",
    "try programOnPath(\"true\", \(dictionary))",
  ]
  let calls = withNoInput + alsoWithAnInput(withNoInput, behind: dictionary)
  let toWrite =
    "a dictionary does not say whether the program has this process's other variables too: write environment: "
    + ".ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone"
  let (errors, text) = try compilersErrors(ofEach: calls.map { "_ = \($0)" })
  for (call, itsErrors) in zip(calls, errors) {
    // the compiler names the call before them
    #expect(
      itsErrors.map { $0.replacing(/^'.+' is unavailable:\s/, with: "") } == [toWrite],
      "\(call): \(text)")
  }
}

/// One of the cleanup's that hangs is ended by nothing but its bound or a second signal. The words are the compiler's own,
/// and another toolchain may have others: that they name the parameter to write is what its reader needs.
@Test func aCallThatSaysWhoseItsProgramIsAndNamesNoBoundIsRefusedByTheCompilerWhichNamesTheBound()
  throws
{
  let withNoInput = [".runsAsCleanup", "mark"].flatMap { mark in
    [
      "try run([\"true\"], \(toFiles), atASignal: \(mark))",
      "try attempt([\"true\"], atASignal: \(mark))",
      "try attemptInBytes([\"true\"], atASignal: \(mark))",
      "try attemptInOneLog([\"true\"], atASignal: \(mark))",
      "try answer([\"true\"], atASignal: \(mark))",
    ]
  }
  let calls = withNoInput + alsoWithAnInput(withNoInput, behind: "[\"true\"]")
  let (errors, text) = try compilersErrors(ofEach: calls.map { "_ = \($0)" })
  for (call, itsErrors) in zip(calls, errors) {
    #expect(!itsErrors.isEmpty, "\(call): \(text)")
    #expect(itsErrors.allSatisfy { $0.contains("stoppingAfter") }, "\(call): \(text)")
  }
}

/// What was written for a version before and would mean another thing by now, or nothing: each is refused by words that name
/// what to write: those of a declaration that says so, or the compiler's own, which another toolchain may write otherwise, so
/// that the one word is looked for that its reader needs. A result that is not used is a warning, as `End` says there what may
/// still run.
@Test func eachUseThatWentIsRefusedByTheCompilerWithWhatToWriteInItsPlace() throws {
  let stopped = "'stopped' has been renamed to 'stoppedByThisProcess': it holds a Stop"
  // the compiler says no message where a pattern has something in brackets: it names a type
  let itsType = "'End.IsNowStoppedByThisProcessWhichHoldsAStop'"
  let theTwo =
    "attempt gives the output and the errors apart, as (end, output, errors), for whoever reads the output; for both in one "
    + "text, in the order they were written, to show it to a reader, write attemptInOneLog, which gives (end, log)"
  let ofTheUnderscore = "'_' can only appear in a pattern or on the left side of an assignment"
  let timeAndTheTwo =
    "stoppingAfter: takes a Duration: write .seconds(60) for 60, which is all where output or errors is read of it; and \(theTwo)"
  let withNoInput: [(use: String, names: String)] = [
    ("_ = try program.wait()", "'stoppingAfter'"),
    ("_ = try program.wait(stoppingAfter: 60)", "'Duration'"),
    ("_ = try program.wait(upTo: 0.5)", "'Duration'"),
    ("_ = try answer([\"true\"], stoppingAfter: 60)", "'Duration'"),
    ("_ = try attempt([\"true\"], stoppingAfter: 60)", timeAndTheTwo),
    (
      "let (end, text) = try attempt([\"true\"], stoppingAfter: 60); print(end, text)",
      timeAndTheTwo
    ),
    ("print(try attempt([\"true\"], stoppingAfter: 60).text)", timeAndTheTwo),
    (
      "let result = try attempt([\"true\"], stoppingAfter: 60); print(result.text)", timeAndTheTwo
    ),
    (
      "let (end, text) = try attempt([\"true\"], stoppingAfter: 60, atASignal: mark); print(end, text)",
      timeAndTheTwo
    ),
    // of now but for its bound: the compiler takes the first for the call before, as its line alone may be one of either, and the
    // words say that the bound is all
    (
      "let result = try attempt([\"true\"], stoppingAfter: 60); print(result.output)", timeAndTheTwo
    ),
    ("print(try attempt([\"true\"], stoppingAfter: 60).output)", "'Duration'"),
    (
      "let (end, output, errors) = try attempt([\"true\"], stoppingAfter: 60); print(end, output, errors)",
      "'Duration'"
    ),
    ("_ = try Running([\"true\"], \(toFiles), endingWithin: 60)", "'Duration'"),
    ("print(try attempt([\"true\"]).text)", theTwo),
    ("let (end, text) = try attempt([\"true\"]); print(end, text)", theTwo),
    ("let (end, _) = try attempt([\"true\"]); print(end)", theTwo),
    ("if case (.exited(0), let text) = try attempt([\"true\"]) { print(text) }", theTwo),
    (
      "let (end, text) = try attempt([\"true\"], \(marked)); print(end, text)",
      theTwo
    ),
    // by its first line alone it is the call of now, and the compiler says what that gives
    (
      "let result = try attempt([\"true\"]); print(result.text)",
      "'(end: End, output: String, errors: String)' has no member 'text'"
    ),
    ("print(\"\\(programBound) s\")", "'programTimeBound': it is a Duration"),
    ("_ = try program.wait(stoppingAfter: programBound)", "'programTimeBound'"),
    ("_ = Running.secondsToEnd", "'timeToEnd'"),
    ("_ = told.seconds", "'timeToEnd'"),
    ("_ = told.stillRuns", "write mayStillRun != nil"),
    ("if case .stopped = end { print(end) }", stopped),
    ("if case .stopped? = refused.end { print(end) }", stopped),
    ("switch end { case .exited, .signaled: break; case .stopped: print(end) }", stopped),
    ("if case .stopped(let seconds) = end { print(\"\\(seconds) s\") }", itsType),
    ("if case let .stopped(seconds) = end { print(\"\\(seconds) s\") }", itsType),
    ("if case .stopped(let seconds)? = refused.end { print(seconds) }", itsType),
    ("if case .stopped(after: let seconds) = end { print(\"\\(seconds) s\") }", itsType),
    (
      "switch end { case .exited, .signaled: break; case .stopped(let seconds): print(seconds) }",
      itsType
    ),
    ("if case .stopped(_) = end { print(end) }", itsType),
    ("if case .stopped(after: _) = end { print(end) }", itsType),
    ("if case .stopped(_)? = refused.end { print(end) }", itsType),
    // in a switch the compiler says that much alone, whatever is declared by the name: what is written next is case .stopped, whose
    // words are above
    (
      "switch end { case .exited, .signaled: break; case .stopped(_): print(end) }", ofTheUnderscore
    ),
    (
      "switch end { case .exited, .signaled: break; case .stopped(after: _): print(end) }",
      ofTheUnderscore
    ),
    ("switch end { case .stopped(after: 0): break; default: print(end) }", itsType),
    ("_ = end == .stopped(after: 60)", itsType),
    ("_ = Refused(\"\", end: .stopped(after: 60))", itsType),
    // its notes name the type
    ("if case .stopped(after: 60) = end { print(end) }", "'stopped'"),
    ("if case .stoppedByThisProcess(let stop) = end { let more: Duration = stop }", "'Stop'"),
    ("try program.killAlone()", "'killThenEndWhatItStarted()'"),
    (
      "try program.endAfterWhatItStarted()",
      "'endWhatItStartedThenItself(where:)': it gives the program's end, which says what may still run"
    ),
    ("try program.endAfterWhatItStarted { $0 != 1 }", "'endWhatItStartedThenItself(where:)'"),
    (
      "try program.endWhatItStartedThenItself()",
      "'endWhatItStartedThenItself(where:)' is unused"
    ),
    ("try program.end()", "'end()' is unused"),
    (
      "_ = refused.whyTheProcessesWereNotRead",
      "read whyItsProcessesCannotBeNamed?.why of what Running.processes() throws, and mayStillRun?.notKnown?.why of each other refusal"
    ),
    ("_ = isInterrupted", "write interruptingSignal != nil"),
    ("_ = try programOnPath(\"git\", path: \"/bin\")", "write environment:"),
    ("let asked = program; asked.askToEnd()", "'asked' is a 'let' constant"),
    ("handleSignals()", "'try'"),
  ]
  // a call with an input is told the same of what is wrong in it
  let uses =
    withNoInput
    + withNoInput.filter { $0.use.contains(/(?:attempt|answer|Running)\(\["true"\]/) }.map {
      (use: $0.use.replacing("[\"true\"]", with: "[\"true\"], input: \"names\""), names: $0.names)
    }
  let (errors, text) = try compilersErrors(ofEach: uses.map(\.use))
  for ((use, names), itsErrors) in zip(uses, errors) {
    #expect(!itsErrors.isEmpty, "\(use): \(text)")
    #expect(itsErrors.contains { $0.contains(names) }, "\(use): \(itsErrors)")
    // a switch with no case for a stop is refused for that too, and one whose case binds a value for that
    let beside = [
      "switch must be exhaustive", "'let' binding pattern cannot appear in an expression",
      "value of tuple type '(end: End, text: String)' has no member 'output'",
    ]
    #expect(
      itsErrors.allSatisfy { $0.contains(names) || beside.contains($0) }, "\(use): \(itsErrors)")
  }
}
