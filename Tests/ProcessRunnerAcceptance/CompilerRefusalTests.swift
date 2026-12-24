import Foundation
import ProcessRunner
import Testing

private let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources")

private let fileOfTheRefusedCalls = "EnvironmentGivenAsADictionary.swift"

/// The compiler's errors of each call and all it said, on the sources as they are and calls that no test can hold, as they do
/// not build. Each is a statement, which may name a `program`, an `end`, what a report was `told` and what was thrown, as `refused`. Each C target is given to it by a module map of the test's own, so that nothing of the build folder is read.
private func compilersErrors(
  ofEach calls: [String]
) throws -> (errors: [[String]], text: String) {
  try inFolder { folder in
    var words = ["swiftc", "-typecheck", "-module-name", "ProcessRunner", "-swift-version", "6"]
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
    where file.hasSuffix(".swift") { words.append("\(library)/\(file)") }
    let lines = calls.enumerated().map {
      "func call\($0)(_ mark: AtASignal, _ program: consuming Running, _ end: End, _ told: EndedProgram, _ refused: Refused) throws { \($1) }\n"
    }
    let file = "\(folder)/call.swift"
    try Data(lines.joined().utf8).write(to: URL(fileURLWithPath: file))
    let text = try attempt(words + [file], stoppingAfter: timeThatOnlyAFaultTakes).text
    let errors = calls.indices.map { index in
      text.split(separator: "\n").filter { $0.contains("call.swift:\(index + 1):") }
        .compactMap { $0.firstMatch(of: /: (?:error|warning): (.+)/).map { String($0.output.1) } }
    }
    return (errors, text)
  }
}

private let toFiles = "output: .ofThisProcess, errors: .ofThisProcess"

@Test func aDictionaryGivenAsTheEnvironmentIsRefusedByTheCompilerWithTheWordsToWrite() throws {
  let dictionary = "environment: [\"A\": \"1\"]"
  let marked = "stoppingAfter: .seconds(60), atASignal: .runsAsCleanup"
  let calls = [
    "try run([\"true\"], \(dictionary), \(toFiles))",
    "try run([\"true\"], \(dictionary), \(toFiles), \(marked))",
    "try attempt([\"true\"], \(dictionary))",
    "try attempt([\"true\"], \(dictionary), \(marked))",
    "try answer([\"true\"], \(dictionary))",
    "try answer([\"true\"], \(dictionary), \(marked))",
    "try Running([\"true\"], \(dictionary), \(toFiles))",
    "try programOnPath(\"true\", \(dictionary))",
  ]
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
  let calls = [".runsAsCleanup", "mark"].flatMap { mark in
    [
      "try run([\"true\"], \(toFiles), atASignal: \(mark))",
      "try attempt([\"true\"], atASignal: \(mark))",
      "try answer([\"true\"], atASignal: \(mark))",
    ]
  }
  let (errors, text) = try compilersErrors(ofEach: calls.map { "_ = \($0)" })
  for (call, itsErrors) in zip(calls, errors) {
    #expect(!itsErrors.isEmpty, "\(call): \(text)")
    #expect(itsErrors.allSatisfy { $0.contains("stoppingAfter") }, "\(call): \(text)")
  }
}

/// The calls of a version before. Each is refused by words that name what to write: those of a declaration that says so, or the
/// compiler's own, which another toolchain may write otherwise, so that the one word is looked for that its reader needs. A result
/// that is not used is a warning, as `End` says there what may still run.
@Test func eachCallThatWentIsRefusedByTheCompilerWithWhatToWriteInItsPlace() throws {
  let calls: [(call: String, names: String)] = [
    ("_ = try program.wait()", "'stoppingAfter'"),
    ("_ = try program.wait(stoppingAfter: 60)", "'Duration'"),
    ("_ = try program.wait(upTo: 0.5)", "'Duration'"),
    ("_ = try attempt([\"true\"], stoppingAfter: 60)", "'Duration'"),
    ("_ = try Running([\"true\"], \(toFiles), endingWithin: 60)", "'Duration'"),
    ("_ = Running.secondsToEnd", "'timeToEnd'"),
    ("_ = told.seconds", "'timeToEnd'"),
    ("_ = told.stillRuns", "write mayStillRun != nil"),
    (
      "_ = end == .stopped(after: 60)",
      "read the bound by case .stopped(let stop), as stop.after; make one"
    ),
    ("if case .stopped(after: 60) = end { print(end) }", "'Stop'"),
    ("if case .stopped(let bound) = end { let more: Duration = bound; print(more) }", "'Stop'"),
    ("try program.killAlone()", "'killThenEndWhatItStarted()'"),
    ("try program.endAfterWhatItStarted()", "'endAfterWhatItStarted(where:)' is unused"),
    ("try program.end()", "'end()' is unused"),
    ("_ = refused.whyTheProcessesWereNotRead", "read mayStillRun?.notKnown?.why"),
    ("_ = isInterrupted", "write interruptingSignal != nil"),
    ("_ = try programOnPath(\"git\", path: \"/bin\")", "write environment:"),
    ("let asked = program; asked.askToEnd()", "'asked' is a 'let' constant"),
    ("handleSignals()", "'try'"),
  ]
  let (errors, text) = try compilersErrors(ofEach: calls.map(\.call))
  for ((call, names), itsErrors) in zip(calls, errors) {
    #expect(itsErrors.count == 1, "\(call): \(text)")
    #expect(itsErrors.first?.contains(names) == true, "\(call): \(itsErrors)")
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
    // one that takes `atASignal:` has no default, as the compiler's refusal above holds
    for match in text.matches(of: /public (?:consuming )?func (\w+)\(([^{]*)/)
    where match.output.2.contains("stoppingAfter ") && !match.output.2.contains("atASignal:") {
      let bound = match.output.2.firstMatch(of: /stoppingAfter bound: Duration( = \w+)?/)
      bounds[String(match.output.1)] = bound.map { String($0.output.1 ?? " of none") }
    }
  }
  let hour = " = programBound"
  #expect(bounds == ["run": hour, "attempt": hour, "answer": hour, "wait": " of none"])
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
    originals.count == 8,
    "Running, programOnPath and the two forms of run, attempt and answer take one: found \(originals)"
  )
  #expect(
    originals == copies,
    "\(fileOfTheRefusedCalls) holds a declaration for each, with the same parameters and defaults: write it so"
  )
}
