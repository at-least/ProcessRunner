import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

private let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources")

private let fileOfTheRefusedCalls = "EnvironmentGivenAsADictionary.swift"

/// The compiler's words that build the library's sources as `mode` says, each file but those `without`, whose place another of the
/// test's takes. Each C target is given to it by a module map of the test's own in `folder`, so that nothing of the build folder is read.
private func compilersWords(_ mode: [String], without: Set<String> = [], in folder: String) throws
  -> [String]
{
  var words = ["swiftc"] + mode + ["-module-name", "ProcessRunner", "-swift-version", "6"]
  for target in ["ProcessTable", "SignalsAtTheStart", "VariablesOfThisProcess"] {
    let map = "\(folder)/\(target)"
    try FileManager.default.createDirectory(atPath: map, withIntermediateDirectories: false)
    let header = sources.appending(path: "\(target)/include/\(target).h").path
    try Data("module \(target) { header \"\(header)\" export * }\n".utf8)
      .write(to: URL(fileURLWithPath: "\(map)/module.modulemap"))
    words += ["-I", map]
  }
  let library = sources.appending(path: "ProcessRunner").path
  for file in try FileManager.default.contentsOfDirectory(atPath: library).sorted()
  where file.hasSuffix(".swift") && !without.contains(file) { words.append("\(library)/\(file)") }
  return words
}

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

/// The signal handler may have interrupted the thread that holds the lock of an allocation, and an array made there would then hold
/// the process for good, so seldom that no signal of a test tells of it. The error comes behind the check of the types, as the
/// compiler makes its own language of the bodies (`-emit-sil`). Without the array the same files build, so the refusal is the
/// array's. A compiler that the condition above `handleASignal` does not name refuses nothing, and fails this.
@Test func anArrayMadeInWhatTheSignalHandlerCallsIsRefusedByTheCompiler() throws {
  let name = "SignalHandler.swift"
  let place = "fileprivate func read() {"
  let array = " if [room].isEmpty { return }"
  let text = try String(
    contentsOf: sources.appending(path: "ProcessRunner/\(name)"), encoding: .utf8)
  let parts = text.split(separator: place, omittingEmptySubsequences: false)
  try #require(parts.count == 2, "\(name) is to hold this once, where the array goes: \(place)")
  let line = parts[0].split(separator: "\n", omittingEmptySubsequences: false).count
  func errors(with planted: String) throws -> (errors: [String], end: End, log: String) {
    try inFolder { folder in
      let words = try compilersWords(
        ["-emit-sil", "-wmo", "-o", "\(folder)/library.sil"], without: [name], in: folder)
      let file = "\(folder)/\(name)"
      try Data((parts[0] + place + planted + parts[1]).utf8).write(to: URL(fileURLWithPath: file))
      let (end, log) = try attemptInOneLog(
        words + [file], stoppingAfter: timeThatOnlyAFaultTakes)
      let errors = log.split(separator: "\n").filter { $0.contains(/^\/.+: error:/) }
      return (errors.map(String.init), end, log)
    }
  }
  let asItIs = try errors(with: "")
  #expect(asItIs.end == .exited(0), "\(asItIs.log)")
  let refused = try errors(with: array)
  try #require(
    refused.end != .exited(0),
    """
    \(name) builds with an array planted in "\(place)", so the compiler did not look there on the signal handler's behalf. Is \
    @_noLocks above handleASignal, under a condition that names this compiler? Does handleASignal still call that function? If \
    not, have this test plant the array in one that it calls.
    """
  )
  #expect(!refused.errors.isEmpty, "\(refused.log)")
  #expect(
    refused.errors.allSatisfy { $0.contains("/\(name):\(line):") && $0.contains("locks") },
    "the refusal is to be of line \(line), and of locks: \(refused.log)")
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

/// Read in the sources, as a call that is given no bound shows which it has only once that is over.
/// `wait` has none, so that who writes it chooses: the compiler refuses a call that names none.
@Test func eachCallThatNamesNoBoundHasTheProgramBound() throws {
  let library = sources.appending(path: "ProcessRunner")
  var bounds: [String: String] = [:]
  for file in try FileManager.default.contentsOfDirectory(atPath: library.path)
  where file.hasSuffix(".swift") && file != fileOfTheRefusedCalls {
    let text = try String(contentsOf: library.appending(path: file), encoding: .utf8)
    // one that takes `atASignal:` has no default, as the compiler's refusal above holds; and what attempt gave before is there for
    // the compiler's words alone
    for match in text.matches(of: /public (?:consuming )?func (\w+)\(([^{]*)/)
    where match.output.2.contains("stoppingAfter ") && !match.output.2.contains("atASignal:")
      && !match.output.2.contains("text: String)")
    {
      let bound = match.output.2.firstMatch(of: /stoppingAfter bound: Duration( = \w+)?/)
      bounds[String(match.output.1)] = bound.map { String($0.output.1 ?? " of none") }
    }
  }
  let hour = " = programTimeBound"
  #expect(
    bounds == [
      "run": hour, "attempt": hour, "attemptInBytes": hour, "attemptInOneLog": hour, "answer": hour,
      "wait": " of none",
    ])
}

/// Of both forms of each, as a bound of the output is one that no call is made to name.
@Test func eachCallThatGivesWhatAProgramPrintedHasTheBoundOfItUnlessItIsToldAnother() throws {
  let file = sources.appending(path: "ProcessRunner/Run.swift")
  let declarations = try String(contentsOf: file, encoding: .utf8)
    .matches(of: /public func (\w+)\(([^{]*)/)
    .filter { !$0.output.2.contains("text: String)") }
  let bounded = declarations.filter {
    $0.output.2.contains("outputUpTo bytes: Int = programOutputBound, stoppingAfter ")
  }
  let names = ["attempt", "attemptInBytes", "attemptInOneLog", "answer"].flatMap { [$0, $0] }
  #expect(bounded.map { String($0.output.1) } == names)
  #expect(declarations.filter { $0.output.1 != "run" }.count == names.count)
  #expect(programOutputBound == 64 * 1024 * 1024)
}

/// A parameter or a default that one of them lacks has the compiler refuse a dictionary by words of its own.
@Test func eachPublicCallThatTakesAnEnvironmentHasACopyThatRefusesADictionaryAndDiffersInThatAlone()
  throws
{
  let library = sources.appending(path: "ProcessRunner")
  var originals: Set<String> = []
  var copies: Set<String> = []
  for file in try FileManager.default.contentsOfDirectory(atPath: library.path)
  where file.hasSuffix(".swift") {
    let text = try String(contentsOf: library.appending(path: file), encoding: .utf8)
    let declarations = text.matches(of: /public (?:func \w+|init)\([^{]*/)
      .map { $0.output.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
      .filter { $0.contains(" environment: ") }
      // what attempt gave before is there for the compiler's words alone
      .filter { !$0.contains("text: String)") }
    if file == fileOfTheRefusedCalls {
      copies.formUnion(declarations)
    } else {
      originals.formUnion(
        declarations.map {
          $0.replacing(
            "environment: ProgramEnvironment = .ofThisProcess()",
            with: "environment: [String: String]")
        })
    }
  }
  #expect(
    originals.count == 12,
    "Running, programOnPath and the two forms of run, attempt, attemptInBytes, attemptInOneLog and answer take one: found \(originals)"
  )
  #expect(
    originals == copies,
    "\(fileOfTheRefusedCalls) holds a declaration for each, with the same parameters and defaults: write it so"
  )
}
