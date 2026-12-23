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
    throw Refused(
      "\(Running.firstWords(of: words)) ended with \(end.saidToTheCaller)"
        + whereItsWordsAre(after: end, output: output, errors: errors),
      end: end)
  }
}

/// Nothing where its errors went to this process's own, as they stand above the refusal then, and nothing of a program
/// stopped past its bound, whose end says its mend.
private func whereItsWordsAre(
  after end: End, output: OutputDestination, errors: OutputDestination
) -> String {
  if case .stopped = end { return "" }
  guard case .file(let errors) = errors else { return "" }
  // a pipe's and a terminal's size say nothing of what was written there
  let status = fileStatus(errors)
  let isEmpty = status.map { $0.st_mode & S_IFMT == S_IFREG && $0.st_size == 0 } ?? false
  let isNowhere = isOneFile(errors, "/dev/null")
  let whatItHolds =
    isEmpty ? ", which holds nothing" : isNowhere ? ", which keeps nothing" : ""
  let errorsFile = "\(fromTheRoot(errors))\(whatItHolds)"
  guard case .file(let output) = output else { return "; its errors went to \(errorsFile)" }
  if isOneFile(output, errors) { return "; its output and its errors went to \(errorsFile)" }
  let andItsOutput = isEmpty || isNowhere ? ", and its output to \(fromTheRoot(output))" : ""
  return "; its errors went to \(errorsFile)\(andItsOutput)"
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
      errors: .file(output), atASignal: atASignal, scratch: scratch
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
      errors: .file(errors), atASignal: atASignal, scratch: scratch
    ).wait(stoppingAfter: seconds)
    guard end == .exited(0) else {
      let written = try trimmedText(ofFile: errors)
      let holdsLineEnds = [output, errors].contains {
        fileStatus($0).map { $0.st_size > 0 } ?? false
      }
      let said = lastLines(of: written.isEmpty ? try trimmedText(ofFile: output) : written)
      throw Refused(
        "\(said.isEmpty ? "" : "\(said)\n")\(Running.firstWords(of: words)) ended with \(end.saidToTheCaller)"
          + (said.isEmpty ? "; it printed \(holdsLineEnds ? "line ends alone" : "nothing")" : ""),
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
    // a refusal says what is needed of it already; without one this takes the place of what the program printed
    let mend =
      "rm -rf \(quotedForAShell(folder.path)) removes it, run as root where that is refused too"
    let whatItHolds =
      refused == nil
      ? "what the program printed is in it: read it there, then \(mend)"
      : "nothing in it is needed any more, and \(mend)"
    throw Refused(
      "\(first.map { "\($0); and " } ?? "")\(folder.path) cannot be removed: \(error): \(whatItHolds)",
      end: refused?.end, notOnThePath: refused?.notOnThePath)
  }
  return try made.get()
}
