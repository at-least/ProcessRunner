import Foundation
import ProcessRunner
import Testing

private func signalled(in place: String) throws -> (end: End, lines: [String], file: String?) {
  try inFolder { folder in
    let file = "\(folder)/file"
    let (end, text) = try attempt([try besideTheTests("signalled-program"), place, file])
    return (
      end, text.split(separator: "\n").map(String.init),
      try? String(contentsOfFile: file, encoding: .utf8)
    )
  }
}

/// The program is sent the signal and waited for, then the process cleans up and ends by itself.
@Test(arguments: ["in-a-wait", "before-a-wait"])
func aSignalReachesTheProgramAndEndsItsWaitAndTheProcessCleansUp(place: String) throws {
  let (end, lines, file) = try signalled(in: place)
  #expect(end == .exited(128 + SIGINT))
  #expect(file == "forwarded\n")
  #expect(lines.prefix(2) == ["came first", "passed on first"], "\(lines)")
  // the program's words are a script of many lines
  #expect(lines.contains { $0.hasPrefix("ended sh -c ") }, "\(lines)")
  #expect(lines.contains { $0.hasSuffix("killed false, still runs false") }, "\(lines)")
  #expect(lines.suffix(2) == ["refused: ended by signal 2", "cleaned up"], "\(lines)")
}

@Test func aProcessThatGivesNoReportHandlesASignalTheSameAndSaysNothing() throws {
  let (end, lines, file) = try signalled(in: "with-no-report")
  #expect(end == .exited(128 + SIGINT))
  #expect(file == "forwarded\n")
  #expect(lines == ["refused: ended by signal 2", "cleaned up"])
}

@Test func aProgramThatIgnoresTheSignalIsKilledAndToldSo() throws {
  let began = ContinuousClock.now
  let (end, lines, _) = try signalled(in: "ignored")
  #expect(end == .exited(128 + SIGINT))
  #expect(lines.contains { $0.hasSuffix("killed true, still runs false") }, "\(lines)")
  #expect(ContinuousClock.now - began < .seconds(30))
}

/// So that a cleanup meets nothing still writing in what it removes.
@Test func everyProcessOfTheProgramsGroupIsWaitedForBeforeTheCleanup() throws {
  let (end, lines, file) = try signalled(in: "group")
  #expect(end == .exited(128 + SIGINT))
  #expect(file == "late\n")
  #expect(lines.last == "cleaned up")
}

@Test func aSecondSignalKillsTheProgramAndEndsTheProcessAtOnce() throws {
  try inFolder { folder in
    let began = ContinuousClock.now
    let (end, text) = try attempt([
      try besideTheTests("signalled-program"), "twice", "\(folder)/pid",
    ])
    #expect(end == .signaled(SIGINT))
    #expect(text == "came first\npassed on first\ncame again\npassed on again")
    // the program it waited for ignores the signal, and is given 10 seconds after one
    #expect(ContinuousClock.now - began < .seconds(5))
    #expect(try !isRunning(processNamed(in: "\(folder)/pid")))
  }
}

@Test func aSignalBetweenProgramsIsRefusedByTheWorkThatAsks() throws {
  let (end, lines, _) = try signalled(in: "between-programs")
  #expect(end == .exited(128 + SIGTERM))
  #expect(
    lines == ["came first", "passed on first", "refused: ended by signal 15", "cleaned up"])
}

@Test func aReaderGoneAfterASignalDoesNotCutTheCleanupShort() throws {
  let (end, lines, _) = try signalled(in: "reader-gone")
  #expect(end == .exited(128 + SIGTERM))
  #expect(
    lines == ["came first", "passed on first", "refused: ended by signal 15", "cleaned up"])
}
