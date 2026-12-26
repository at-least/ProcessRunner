import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

private let fileOfTheRefusedCalls = "EnvironmentGivenAsADictionary.swift"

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

/// Read in the sources, as a call that is given no bound shows which it has only once that is over.
/// `wait` has none, so that who writes it chooses: the compiler refuses a call that names none.
@Test func eachCallThatNamesNoBoundHasTheProgramBound() throws {
  let library = sources.appending(path: "ProcessRunner")
  var bounds: [String: String] = [:]
  for file in try FileManager.default.contentsOfDirectory(atPath: library.path)
  where file.hasSuffix(".swift") && file != fileOfTheRefusedCalls {
    let text = try String(contentsOf: library.appending(path: file), encoding: .utf8)
    // one that takes `atASignal:` has no default, as
    // `aCallThatSaysWhoseItsProgramIsAndNamesNoBoundIsRefusedByTheCompilerWhichNamesTheBound` holds; and what attempt gave before is
    // there for the compiler's words alone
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
