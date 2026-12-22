import Foundation
import Testing

@testable import ProcessRunner

/// The handler, a start and the end of one let go of may each ask it to end, and a second signal cuts a cleanup short.
@Test func aProgramAskedTwiceToEndIsSentOneSignal() throws {
  let file = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)")
  defer { try? FileManager.default.removeItem(at: file) }
  // the shell runs the traps of the signals it was sent lowest first, so SIGWINCH ends it with each SIGURG written
  let running = try Running(
    [
      "sh", "-c",
      #"trap 'echo sent >> "$1"' URG; trap 'exit 0' WINCH; : > "$1"; while :; do sleep 0.05; done"#,
      "sh", file.path,
    ], output: .ofThisProcess, errors: .ofThisProcess)
  func written() -> String? { try? String(contentsOf: file, encoding: .utf8) }
  while written() == nil { usleep(10_000) }
  let pid = try #require(running.processes().first)
  signalOnce(SIGURG, to: pid)
  while written() != "sent\n" { usleep(10_000) }
  signalOnce(SIGURG, to: pid)
  kill(pid, SIGWINCH)
  #expect(try running.wait(stoppingAfter: 60) == .exited(0))
  #expect(written() == "sent\n")
}

@Test(arguments: [
  "README.md", "Sources/ProcessRunner/Running.swift", "Sources/ProcessRunner/Signals.swift",
])
func theSignalsTakenAreTheOnesTheTextsName(file: String) throws {
  let names = [SIGHUP: "SIGHUP", SIGINT: "SIGINT", SIGPIPE: "SIGPIPE", SIGTERM: "SIGTERM"]
  let taken = try signalsThatEnd.map { signal in
    try #require(
      names[signal], "give the name of signal \(signal), which signalsThatEnd holds, here")
  }
  let said = "takes " + taken.dropLast().joined(separator: ", ") + " and " + (taken.last ?? "")
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  let text = try String(contentsOf: root.appending(path: file), encoding: .utf8).lowercased()
  #expect(text.contains(said.lowercased()), "\(file) does not say signalsThatEnd: write \(said)")
}
