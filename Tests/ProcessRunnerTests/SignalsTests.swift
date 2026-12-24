import Foundation
import Testing

@testable import ProcessRunner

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

@Test func theCompilerOfTheGateHoldsTheSignalHandlerToTakeNoLock() {
  #expect(
    compilerHoldsTheSignalHandler,
    "this compiler builds handleASignal without @_noLocks: have the condition above it, in Sources/ProcessRunner/SignalHandler.swift, take this version too, and see that swift build then refuses an array made in the handler"
  )
}
