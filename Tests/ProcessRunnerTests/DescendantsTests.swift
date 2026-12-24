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
  var started = try running.processes()
  // far more than a machine that is held takes for the three it starts
  let limit = ContinuousClock.now + .seconds(120)
  while started.count < 4 {
    try #require(
      ContinuousClock.now < limit,
      "4 processes are wanted, the program and the three it starts: found \(started)")
    usleep(10_000)
    started = try running.processes()
  }
  let (program, leader, beside) = (started[0], started[1], started[2])
  let now = try processesNow()
  #expect(otherGroups(startedBy: program, among: now) == [leader])
  #expect(otherGroups(startedBy: program, among: now, where: { $0 == leader }) == [leader])
  #expect(otherGroups(startedBy: program, among: now, where: { $0 == beside }) == [])
}

/// Another error is given in the system's words. What it is that the caller did, what may still run and the mend are in the
/// description alone.
@Test func whyTheProcessesWereNotReadIsGivenInTheSystemsWordsAndAsTheSignalCameWhereItWasThen() {
  let now = ProcessesNotRead(error: EACCES).refusal("it was ended")
  #expect(now.whyTheProcessesWereNotRead == "Permission denied")
  let atTheSignal = ProcessesNotRead(error: EACCES, isAtTheSignal: true).refusal("it was ended")
  #expect(atTheSignal.whyTheProcessesWereNotRead == "Permission denied as the signal came")
}

/// No test can take the last file of the whole system.
@Test func whereTheWholeSystemHasNoFileLeftTheRefusalSaysWhatFreesOneThere() {
  let refused = ProcessesNotRead(error: ENFILE).refusal("it was ended, but another may still run")
  #expect(refused.whyTheProcessesWereNotRead == "Too many open files in system")
  #expect(
    refused.description
      == "it was ended, but another may still run, as the system's processes could not be read (Too many open files in "
      + "system): look for it with ps -eo pid,ppid,pgid,args. End programs that hold many files open, as it is the whole "
      + "system that has none left, or raise its limit")
}

/// This process and the one that started it are two at least. As many as there is room for were given as if they were all,
/// and what a program had started was then not found, with no word of it.
@Test func moreProcessesThanThereIsRoomForAreAnErrorOfTheLook() {
  let rows = UnsafeMutablePointer<ProcessRow>.allocate(capacity: 1)
  defer { unsafe rows.deallocate() }
  errno = 0
  let read = unsafe readProcessTable(rows, 1)
  let error = errno
  #expect(read == -1)
  #expect(error == EOVERFLOW)
}

/// By their number, as the system's words of that error, "Value too large for defined data type", tell nobody what it is.
@Test func whereMoreProcessesRunThanThereIsRoomForTheRefusalSaysHowMany() {
  let refused = ProcessesNotRead(error: EOVERFLOW).refusal(
    "it was ended, but another may still run")
  #expect(
    refused.whyTheProcessesWereNotRead
      == "more than 262144 processes are there, and this library has room for no more")
  #expect(
    refused.description
      == "it was ended, but another may still run, as the system's processes could not be read (more than 262144 processes "
      + "are there, and this library has room for no more): look for it with ps -eo pid,ppid,pgid,args. End some of the "
      + "processes that ps -e shows, as this library finds what a program started only where it has room for all"
  )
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

/// The rows of the group 10 in two looks, the second made after the first.
private let twoLooksAtAGroup:
  [(what: String, first: [ProcessRow], second: [ProcessRow], hasEnded: Bool)] = [
    ("all have ended in both", [ended(10), ended(11)], [ended(10), ended(11)], true),
    ("one was waited for between the two", [ended(10), ended(11)], [ended(10)], true),
    ("one was started between the two, and has ended", [ended(10)], [ended(10), ended(11)], false),
    (
      "one of a number given again between the two has ended", [ended(10), ended(11)],
      [ended(10), ended(11, startedAt: 2)], false
    ),
    ("one runs in the first alone", [ended(10), running(11)], [ended(10), ended(11)], false),
    ("one runs in the second alone", [ended(10)], [ended(10), running(11)], false),
    ("neither look holds a process of it", [], [], false),
    ("the first look alone holds one", [ended(10)], [], false),
  ]

/// One that is in the second alone was started since the first read its place: some process of the group ran then, and may
/// have started another in its turn, which neither look holds.
@Test(arguments: twoLooksAtAGroup)
private func aGroupHasEndedWhereAllOfItHaveInTwoLooksAndTheSecondHoldsNoOther(
  what: String, first: [ProcessRow], second: [ProcessRow], hasEnded: Bool
) {
  // of another group, which runs throughout
  let beside = ProcessRow(pid: 20, parent: 1, group: 20, hasEnded: 0, started: 1)
  #expect(
    groupsEnded(of: [10, 20], first: first + [beside], second: second + [beside])
      == (hasEnded ? [10] : []), "\(what)")
}

private func ended(_ pid: Int32, startedAt start: UInt64 = 1) -> ProcessRow {
  ProcessRow(pid: pid, parent: 1, group: 10, hasEnded: 1, started: start)
}

private func running(_ pid: Int32) -> ProcessRow {
  ProcessRow(pid: pid, parent: 1, group: 10, hasEnded: 0, started: 1)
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
        // far more than run here: fewer than there are would be an error
        let room = 1 << 18
        let rows = UnsafeMutablePointer<ProcessRow>.allocate(capacity: room)
        rowsReadToBeCancelled.store(
          Int(unsafe readProcessTable(rows, Int32(room))), ordering: .sequentiallyConsistent)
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
