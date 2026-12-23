import Foundation
import ProcessRunner
import Testing

private let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources")

private let fileOfTheRefusedCalls = "EnvironmentGivenAsADictionary.swift"

/// By the compiler, on the sources as they are and calls that no test can hold, as they do not build. Each C target is
/// given to it by a module map of the test's own, so that nothing of the build folder is read.
@Test func aDictionaryGivenAsTheEnvironmentIsRefusedByTheCompilerWithTheWordsToWrite() throws {
  try inFolder { folder in
    var words = ["swiftc", "-typecheck", "-module-name", "ProcessRunner", "-swift-version", "6"]
    for target in ["ProcessTable", "SignalsAtTheStart"] {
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
    let files = "output: .ofThisProcess, errors: .ofThisProcess"
    let calls = [
      "func callsRun() throws { try run([\"true\"], environment: [\"A\": \"1\"], \(files)) }",
      "func callsAttempt() throws { _ = try attempt([\"true\"], environment: [\"A\": \"1\"]) }",
      "func callsAnswer() throws { _ = try answer([\"true\"], environment: [\"A\": \"1\"]) }",
      "func callsRunning() throws { _ = try Running([\"true\"], environment: [\"A\": \"1\"], \(files)) }",
    ]
    let call = "\(folder)/call.swift"
    try Data((calls.joined(separator: "\n") + "\n").utf8).write(to: URL(fileURLWithPath: call))
    let (end, text) = try attempt(words + [call], stoppingAfter: secondsThatOnlyAFaultTakes)
    #expect(end == .exited(1), "\(text)")
    let errors = text.split(separator: "\n").filter { $0.contains(": error: ") }
    #expect(errors.count == calls.count, "\(text)")
    let toWrite =
      "a dictionary does not say whether the program has this process's other variables too: write environment: "
      + ".ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone"
    for line in 1...calls.count {
      #expect(
        errors.contains { $0.contains("call.swift:\(line):") && $0.hasSuffix(toWrite) },
        "no error with those words for \(calls[line - 1]): \(text)")
    }
  }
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
  #expect(originals.count == 4, "run, attempt, answer and Running take one: found \(originals)")
  #expect(
    originals == copies,
    "\(fileOfTheRefusedCalls) holds a declaration for each, with the same parameters and defaults: write it so"
  )
}
