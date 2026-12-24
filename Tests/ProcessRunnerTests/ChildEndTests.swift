import Foundation
import ProcessTable
import Testing

@testable import ProcessRunner

/// Holds until `ps` shows the process as stopped, or as one that is not. Far more time than a machine that is held takes for that
/// fails the test.
private func wait(until isStopped: Bool, _ pid: pid_t) throws {
  let limit = ContinuousClock.now + .seconds(120)
  while true {
    let state = try answer(["ps", "-o", "stat=", "-p", "\(pid)"])
    if state.hasPrefix("T") == isStopped { return }
    try #require(
      ContinuousClock.now < limit, "\(pid) is to be stopped: \(isStopped), and is \(state)")
    usleep(10_000)
  }
}

/// macOS answers for a stopped child where its end alone is asked for, and Linux gives nothing. One that is killed as it is stopped
/// has ended.
@Test(arguments: [true, false])
func aStoppedChildHasNotEndedAndItsEndIsReadOnceItHas(isKilledAsItIsStopped: Bool) throws {
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: folder) }
  let file = folder.appending(path: "file")
  let running = try Running(
    ["sh", "-c", #"while [ ! -e "$1" ]; do sleep 0.01; done; exit 7"#, "sh", file.path],
    output: .file("/dev/null"), errors: .file("/dev/null"))
  let pid = try #require(try running.processes().first)
  func read() throws -> [Int32] {
    var end = ChildEnd()
    try #require(unsafe readChildEnd(pid, &end) == 0)
    return [end.hasEnded, end.isBySignal, end.number]
  }
  #expect(try read() == [0, 0, 0])
  try #require(kill(pid, SIGSTOP) == 0)
  try wait(until: true, pid)
  #expect(try read() == [0, 0, 0], "it is stopped")
  if isKilledAsItIsStopped {
    try #require(kill(pid, SIGKILL) == 0)
  } else {
    try #require(kill(pid, SIGCONT) == 0)
    try wait(until: false, pid)
    #expect(try read() == [0, 0, 0], "it goes on")
    try Data().write(to: file)
  }
  let limit = ContinuousClock.now + .seconds(120)
  while try read()[0] == 0 {
    try #require(ContinuousClock.now < limit, "\(pid) has not ended")
    usleep(10_000)
  }
  #expect(try read() == (isKilledAsItIsStopped ? [1, 1, SIGKILL] : [1, 0, 7]))
}
