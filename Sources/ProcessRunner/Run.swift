import Foundation
import Synchronization

/// Runs a program to its end, as `Running` starts it and `wait` waits for it, with what it prints written where
/// `output` and `errors` say; another end than exit status 0 is refused. What the program started runs on after that
/// end; where the program runs past `seconds`, it is ended together with what it started, and refused with what may still run
/// where that could not be looked for, as `Running.wait(stoppingAfter:)` says. The first call takes four signals for this
/// process: see `handleSignals()`. After one of them no program of the work's is started, and one that runs then is ended:
/// see `AtASignal`.
public func run(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  output: OutputDestination, errors: OutputDestination,
  stoppingAfter seconds: Int = programBound, atASignal: AtASignal = .endsAsWork
) throws {
  let end = try Running(
    words, in: folder, environment: environment, output: output, errors: errors,
    atASignal: atASignal
  ).wait(stoppingAfter: seconds)
  guard end == .exited(0) else {
    throw Refused("\(Running.firstWords(of: words)) ended with \(end.saidToTheCaller)", end: end)
  }
}

/// How a program ended, and all it printed, its errors among its output, with no line end after the last. What the
/// program started runs on after that end; where the program runs past `seconds`, it is ended together with what it
/// started, and refused where that could not be looked for, as `Running.wait(stoppingAfter:)` says. The first call takes
/// four signals for this process: see `handleSignals()`. After one of them no program of the work's is started, and one
/// that runs then is ended: see `AtASignal`.
public func attempt(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  stoppingAfter seconds: Int = programBound,
  atASignal: AtASignal = .endsAsWork
) throws -> (end: End, text: String) {
  try inScratch { scratch in
    let output = "\(scratch)/output"
    let end = try Running(
      words, in: folder, environment: environment, output: .file(output),
      errors: .file(output), atASignal: atASignal
    ).wait(stoppingAfter: seconds)
    return (end, try trimmedText(ofFile: output))
  }
}

/// What a program printed up to its end, its errors apart. What the program started runs on after that end; where the
/// program runs past `seconds`, it is ended together with what it started. Refused where it ended otherwise than with
/// exit status 0, with the last of its errors, or of its output where it wrote no error; but without them where what it
/// started could not be looked for past `seconds`, as `Running.wait(stoppingAfter:)` says. The first call takes four
/// signals for this process: see `handleSignals()`. After one of them no program of the work's is started, and one that
/// runs then is ended: see `AtASignal`.
public func answer(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  stoppingAfter seconds: Int = programBound,
  atASignal: AtASignal = .endsAsWork
) throws -> String {
  try inScratch { scratch in
    let (output, errors) = ("\(scratch)/output", "\(scratch)/errors")
    let end = try Running(
      words, in: folder, environment: environment, output: .file(output),
      errors: .file(errors), atASignal: atASignal
    ).wait(stoppingAfter: seconds)
    guard end == .exited(0) else {
      let written = try trimmedText(ofFile: errors)
      let said = lastLines(of: written.isEmpty ? try trimmedText(ofFile: output) : written)
      throw Refused(
        "\(said.isEmpty ? "" : "\(said)\n")\(Running.firstWords(of: words)) ended with \(end.saidToTheCaller)",
        end: end)
    }
    return try trimmedText(ofFile: output)
  }
}

private func lastLines(of text: String) -> String {
  let shown = 40
  let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
  if lines.count <= shown { return text }
  return "(the first \(lines.count - shown) of the \(lines.count) lines it printed are left out)\n"
    + lines.suffix(shown).joined(separator: "\n")
}

/// A program's output need be no UTF-8.
private func trimmedText(ofFile path: String) throws -> String {
  var text = Substring(
    decoding: try Data(contentsOf: URL(fileURLWithPath: path)), as: UTF8.self)
  while text.last?.isNewline == true { text.removeLast() }
  return String(text)
}

/// Counts the folders of `inScratch`. With no file left for this process to open each `UUID()` is the same on Linux, and two
/// programs would print into one folder.
private let scratchFolders = Atomic<Int>(0)

/// A folder for one program's output, deleted after.
private func inScratch<Made>(_ work: (String) throws -> Made) throws -> Made {
  let number = scratchFolders.wrappingAdd(1, ordering: .relaxed).newValue
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-\(getpid())-\(number)-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let made = Result { try work(folder.path) }
  do {
    try FileManager.default.removeItem(at: folder)
  } catch {
    var first: (any Error)?
    if case .failure(let error) = made { first = error }
    let refused = first as? Refused
    throw Refused(
      "\(first.map { "\($0); and " } ?? "")\(folder.path) cannot be removed: \(error)",
      end: refused?.end, notOnThePath: refused?.notOnThePath)
  }
  return try made.get()
}
