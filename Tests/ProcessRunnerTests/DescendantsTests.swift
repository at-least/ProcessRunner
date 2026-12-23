import Foundation
import ProcessTable
import Synchronization
import Testing

@testable import ProcessRunner

/// A signal to a group reaches each process of it, so one that is to be left would be ended with the one beside it.
@Test func aGroupThatHoldsAProcessNotChosenIsLeft() throws {
  let running = try Running(
    [
      "sh", "-c",
      #"perl -e 'setpgrp(0, 0); exec("sh", "-c", "sleep 300 & sleep 300; true")' & wait"#,
    ], output: .file("/dev/null"), errors: .file("/dev/null"))
  var started = running.processes()
  // far more than a machine that is held takes for the three it starts
  let limit = ContinuousClock.now + .seconds(120)
  while started.count < 4 {
    try #require(
      ContinuousClock.now < limit,
      "4 processes are wanted, the program and the three it starts: found \(started)")
    usleep(10_000)
    started = running.processes()
  }
  let (program, leader, beside) = (started[0], started[1], started[2])
  let now = try processesNow()
  #expect(otherGroups(startedBy: program, among: now) == [leader])
  #expect(otherGroups(startedBy: program, among: now, where: { $0 == leader }) == [leader])
  #expect(otherGroups(startedBy: program, among: now, where: { $0 == beside }) == [])
}

/// Of a program 10 that a signal ended at once: what it had started has another parent since, and a number whose process
/// has ended since may be a stranger's.
@Test func whatAnEndedProgramHadStartedIsKnownByItsNumberAndItsStart() {
  let before = [
    ProcessRow(pid: 10, parent: 1, group: 10, hasEnded: 0, started: 1),
    ProcessRow(pid: 11, parent: 10, group: 10, hasEnded: 0, started: 2),
    ProcessRow(pid: 12, parent: 11, group: 12, hasEnded: 0, started: 3),
    ProcessRow(pid: 13, parent: 10, group: 13, hasEnded: 0, started: 4),
    ProcessRow(pid: 14, parent: 1, group: 14, hasEnded: 0, started: 5),
  ]
  let now = [
    ProcessRow(pid: 12, parent: 1, group: 12, hasEnded: 0, started: 3),
    // it leads a group of its own, begun after the signal
    ProcessRow(pid: 15, parent: 12, group: 15, hasEnded: 0, started: 6),
    ProcessRow(pid: 13, parent: 2, group: 13, hasEnded: 0, started: 7),
    ProcessRow(pid: 14, parent: 1, group: 14, hasEnded: 0, started: 5),
  ]
  #expect(groupsLeft(of: processes(startedBy: 10, among: before), to: now) == [12, 15])
}

#if os(Linux)
  /// glibc ends a thread that is to be cancelled as it opens or reads a file, in a signal's handler too, and every wait of
  /// the process would then wait for good for the programs to be asked to end.
  @Test func theProcessesAreReadOnAThreadThatIsToBeCancelled() {
    var thread = pthread_t()
    let status = unsafe pthread_create(
      &thread, nil,
      { _ in
        pthread_cancel(pthread_self())
        let rows = UnsafeMutablePointer<ProcessRow>.allocate(capacity: 16)
        rowsReadToBeCancelled.store(
          Int(unsafe readProcessTable(rows, 16)), ordering: .sequentiallyConsistent)
        pthread_setcancelstate(Int32(PTHREAD_CANCEL_DISABLE), nil)
        unsafe rows.deallocate()
        return nil
      }, nil)
    #expect(status == 0)
    pthread_join(thread, nil)
    #expect(rowsReadToBeCancelled.load(ordering: .sequentiallyConsistent) > 0)
  }

  private let rowsReadToBeCancelled = Atomic<Int>(0)
#endif
