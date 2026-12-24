import Foundation
import Testing

@testable import ProcessRunner

/// README.md, for people, and `handleSignals()`, which each other comment names in the place of the four.
@Test(arguments: ["README.md", "Sources/ProcessRunner/Signals.swift"])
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
