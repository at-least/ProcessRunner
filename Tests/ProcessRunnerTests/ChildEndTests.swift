import Foundation
import ProcessTable
import SharedByTheTests
import Testing

@testable import ProcessRunner

/// Holds until `ps` shows the process as stopped, or as one that is not.
private func wait(until isStopped: Bool, _ pid: pid_t) throws {
  let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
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
    [
      "sh", "-c", #": > "$1.ready"; "# + holdingInAShell(untilThereIs: #""$1""#) + "; exit 7", "sh",
      file.path,
    ],
    output: .file("/dev/null"), errors: .file("/dev/null"))
  let pid = try #require(try running.processes().first)
  func read() throws -> [Int32] {
    var end = ChildEnd()
    let status = unsafe readChildEnd(pid, &end)
    try #require(status == 0)
    return [end.hasEnded, end.isBySignal, end.number]
  }
  let atFirst = try read()
  #expect(atFirst == [0, 0, 0])
  // The /bin/sh of macOS is a small program that execs the real shell, and a SIGSTOP that comes while a process is in an exec is lost
  // there, though `kill` gives 0: the child would run on, and never be seen to be stopped. Once the shell runs its text, whose
  // first command makes this file, no exec of its own is left.
  try waitForFile("\(file.path).ready")
  try #require(kill(pid, SIGSTOP) == 0)
  try wait(until: true, pid)
  let onceStopped = try read()
  #expect(onceStopped == [0, 0, 0], "it is stopped")
  if isKilledAsItIsStopped {
    try #require(kill(pid, SIGKILL) == 0)
  } else {
    try #require(kill(pid, SIGCONT) == 0)
    try wait(until: false, pid)
    let onceGoingOn = try read()
    #expect(onceGoingOn == [0, 0, 0], "it goes on")
    try Data().write(to: file)
  }
  let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
  while try read()[0] == 0 {
    try #require(ContinuousClock.now < limit, "\(pid) has not ended")
    usleep(10_000)
  }
  let atItsEnd = try read()
  #expect(atItsEnd == (isKilledAsItIsStopped ? [1, 1, SIGKILL] : [1, 0, 7]))
}

#if os(Linux)
  /// glibc's own waitid ends a thread that is to be cancelled, in a signal's handler too, and every wait of the process would then
  /// wait for good for the programs to be asked to end.
  @Test func theEndOfAChildIsReadOnAThreadThatIsToBeCancelled() throws {
    let program = try Running(sleeping, output: .file("/dev/null"), errors: .file("/dev/null"))
    // the status is -2 until the call has given one. The memory lasts until the thread is joined
    let given = UnsafeMutablePointer<(pid: pid_t, status: Int32)>.allocate(capacity: 1)
    unsafe given.initialize(to: (program.pid, -2))
    defer { unsafe given.deallocate() }
    var thread = pthread_t()
    let status = unsafe pthread_create(
      &thread, nil,
      { argument in
        guard let given = unsafe argument?.assumingMemoryBound(to: (pid: pid_t, status: Int32).self)
        else { return nil }
        pthread_cancel(pthread_self())
        var end = ChildEnd()
        unsafe given.pointee.status = readChildEnd(given.pointee.pid, &end)
        pthread_setcancelstate(Int32(PTHREAD_CANCEL_DISABLE), nil)
        return nil
      }, given)
    try #require(status == 0)
    pthread_join(thread, nil)
    let read = unsafe given.pointee.status
    #expect(read == 0, "readChildEnd gives 0 or -1: -2 says that its thread was ended in it")
    let itsEnd = try program.howItEnded()
    #expect(itsEnd == nil)
  }
#endif
