import Foundation

/// Runs a program to its end, as `Running` starts it and `wait` waits for it, with what it prints written where `output`
/// and `errors` say; another end than exit status 0 is refused. The first call takes four signals for this process: see
/// `handleSignals()`. After one of them the start is refused, unless `afterASignal` says that it is the cleanup's: see
/// `AfterASignal`.
public func run(
  _ words: [String], in folder: String? = nil, environment: [String: String] = [:],
  without left: [String] = [], output: OutputDestination, errors: OutputDestination,
  stoppingAfter seconds: Int = programBound, afterASignal: AfterASignal = .isRefused
) throws {
  let end = try Running(
    words, in: folder, environment: environment, without: left, output: output, errors: errors,
    afterASignal: afterASignal
  ).wait(stoppingAfter: seconds)
  guard end == .exited(0) else {
    throw Refused("\(Running.firstWords(of: words)) ended with \(end.saidToTheCaller)", end: end)
  }
}

/// How a program ended, and all it printed, its errors among its output, with no line end after the last. The first
/// call takes four signals for this process: see `handleSignals()`. After one of them the start is refused, unless
/// `afterASignal` says that it is the cleanup's: see `AfterASignal`.
public func attempt(
  _ words: [String], in folder: String? = nil, environment: [String: String] = [:],
  without left: [String] = [], stoppingAfter seconds: Int = programBound,
  afterASignal: AfterASignal = .isRefused
) throws -> (end: End, text: String) {
  try inScratch { scratch in
    let output = "\(scratch)/output"
    let end = try Running(
      words, in: folder, environment: environment, without: left, output: .file(output),
      errors: .file(output), afterASignal: afterASignal
    ).wait(stoppingAfter: seconds)
    return (end, try trimmedText(ofFile: output))
  }
}

/// What a program printed, its errors apart. Refused where it ended otherwise than with exit status 0, with the last of
/// its errors, or of its output where it wrote no error. The first call takes four signals for this process: see
/// `handleSignals()`. After one of them the start is refused, unless `afterASignal` says that it is the cleanup's: see
/// `AfterASignal`.
public func answer(
  _ words: [String], in folder: String? = nil, environment: [String: String] = [:],
  without left: [String] = [], stoppingAfter seconds: Int = programBound,
  afterASignal: AfterASignal = .isRefused
) throws -> String {
  try inScratch { scratch in
    let (output, errors) = ("\(scratch)/output", "\(scratch)/errors")
    let end = try Running(
      words, in: folder, environment: environment, without: left, output: .file(output),
      errors: .file(errors), afterASignal: afterASignal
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

/// A folder for one program's output, deleted after.
private func inScratch<Made>(_ work: (String) throws -> Made) throws -> Made {
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-\(getpid())-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let made = Result { try work(folder.path) }
  do {
    try FileManager.default.removeItem(at: folder)
  } catch {
    let before = if case .failure(let first) = made { "\(first); and " } else { "" }
    throw Refused("\(before)\(folder.path) cannot be removed: \(error)")
  }
  return try made.get()
}
