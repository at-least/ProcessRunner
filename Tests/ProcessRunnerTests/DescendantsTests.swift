import Foundation
import ProcessTable
import SharedByTheTests
import Testing

@testable import ProcessRunner

/// A signal to a group reaches each process of it, so one that is to be left would be ended with the one beside it.
@Test func aGroupThatHoldsAProcessNotChosenIsLeft() throws {
  let running = try Running(
    [
      "sh", "-c",
      #"perl -e 'setpgrp(0, 0); exec("sh", "-c", "sleep \#(secondsThatAProgramRuns) & sleep \#(secondsThatAProgramRuns); true")' & wait"#,
    ], output: .file("/dev/null"), errors: .file("/dev/null"))
  var started = try running.processes()
  let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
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

/// Another error is given in the system's words. What was not done, and in the refusal how to look, is in the description alone; the cause is
/// a value of the refusal too, as a stop has it.
/// Where it was as a signal came nothing is wrong that is to be mended.
@Test func whyTheProcessesWereNotReadIsGivenInTheSystemsWordsAndWithWhenThatWas() {
  let mend = "Look for why the system refuses them to this process: on Linux they are read in /proc"
  let now = ProcessesNotRead(error: EACCES)
  #expect(
    now.refusal("they cannot be named").description
      == "they cannot be named, as the system's processes could not be read (Permission denied): look for it with ps -eo "
      + "pid,ppid,pgid,args. \(mend)")
  #expect(now.refusal("they cannot be named").whyItsProcessesCannotBeNamed == now.notKnown)
  #expect(now.notKnown == MayStillRun.NotKnown(why: "Permission denied", mend: mend))
  #expect(
    ProcessesNotRead(error: EACCES, when: .asItWasAskedToEnd).notKnown
      == MayStillRun.NotKnown(
        why: "Permission denied", when: .asItWasAskedToEnd, mend: mend))
  #expect(
    ProcessesNotRead(error: EACCES, when: .asTheSignalCame).notKnown
      == MayStillRun.NotKnown(why: "Permission denied", when: .asTheSignalCame))
}

#if canImport(Darwin)
  private let howTheLimitOfTheSystemIsRaised =
    "sysctl kern.num_files kern.maxfiles shows how many are open and the limit, and sysctl kern.maxfiles=, with a larger number behind it, run as root, "
    + "raises the limit until the system starts anew; where sysctl does not start either, as no file is left for it, end a program first"
#else
  private let howTheLimitOfTheSystemIsRaised =
    "cat /proc/sys/fs/file-nr shows how many are open, how many of those are unused, and the limit, and sysctl "
    + "fs.file-max=, with a larger number behind it, raises the limit until the system starts anew: the second needs root, and so does the first while "
    + "no file is left, as root alone is given one then"
#endif

/// No test can take the last file of the whole system.
@Test func whereTheWholeSystemHasNoFileLeftTheRefusalSaysWhatFreesOneThere() {
  let refused = ProcessesNotRead(error: ENFILE).refusal("it was ended, but another may still run")
  #expect(
    refused.description
      == "it was ended, but another may still run, as the system's processes could not be read (Too many open files in "
      + "system): look for it with ps -eo pid,ppid,pgid,args. End programs that hold many files open, as it is the whole "
      + "system that has none left, or raise its limit (\(howTheLimitOfTheSystemIsRaised))")
}

/// This process and the one that started it are two at least, and there is room for one. The one that was read is not given
/// as if it were all: what a program had started may be among those that were not.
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
/// Others' processes run on that machine too, so nobody is told to end any but their own. Nor one that others have been handed
/// to as their parent ended: Linux hands them to the nearest process that asked for that, as each user's systemd does, which
/// may have the most then, is that user's, and takes all their services with it.
@Test func whereMoreProcessesRunThanThereIsRoomForTheRefusalSaysHowMany() {
  let refused = ProcessesNotRead(error: EOVERFLOW).refusal(
    "it was ended, but another may still run")
  #expect(
    refused.description
      == "it was ended, but another may still run, as the system's processes could not be read (more than 262144 processes "
      + "are there, and this library has room for no more): look for it with ps -eo pid,ppid,pgid,args. Look for what "
      + "started so many: ps -e -o ppid= | sort | uniq -c | sort -n | tail gives the parents with the most, each number behind "
      + "how many it has, and ps -o user,args -p with that number shows whose it is and what it is. Where it is a program of "
      + "yours that you know to have started them, end it and what it started, which runs on where it alone is ended. Never end "
      + "1, nor on Linux a systemd --user: under these stand also those whose parent has ended, beside services. ps -e -o "
      + "ppid,user,pid,args shows each process behind its parent's number: of those under these two end only what is yours and "
      + "what you know to be too many. This library finds what a program started only where it has room for all"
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

/// Rows of which one was read before its number was given again, and another after that. In each the process 10 had started 11, which had
/// started 12, and each leads a group of its own.
private let looksThatHoldACycle: [(what: String, rows: [ProcessRow])] = [
  (
    "12 has started the one that has the first's number",
    [leading(11, startedBy: 10), leading(12, startedBy: 11), leading(10, startedBy: 12)]
  ),
  (
    "12 has started one that has the number of 11",
    [leading(11, startedBy: 10), leading(12, startedBy: 11), leading(11, startedBy: 12)]
  ),
  (
    "the first is its own parent",
    [leading(10, startedBy: 10), leading(11, startedBy: 10), leading(12, startedBy: 11)]
  ),
  (
    "12 is its own parent",
    [leading(11, startedBy: 10), leading(12, startedBy: 11), leading(12, startedBy: 12)]
  ),
]

private func leading(_ pid: Int32, startedBy parent: Int32) -> ProcessRow {
  ProcessRow(pid: pid, parent: parent, group: pid, hasEnded: 0, started: 1)
}

/// In a process of its own, which the system ends where a walk goes round: it would take all the memory there is.
@Test func aWalkFromParentToChildComesToEachNumberOnceWhereTheRowsHoldACycle() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        _ = try LimitOfThisProcess.ofSecondsOfTheProcessor.lower(to: 10)
        for (what, rows) in looksThatHoldACycle {
          #expect(processes(startedBy: 10, among: rows).map(\.pid) == [11, 12], "\(what)")
          #expect(otherGroups(startedBy: 10, among: rows) == [11, 12], "\(what)")
          #expect(
            otherGroups(startedBy: 10, among: rows, where: { $0 == 12 }) == [12], "\(what)")
          #expect(
            groupsLeft(of: [leading(11, startedBy: 10)], to: rows).subtracting([10]) == [11, 12],
            "\(what)")
        }
      })
  }
}

/// The program 10, as it is found by a look after a signal and by the one that the handler made as that came. In that the process 10 had
/// started 11, which leads a group of its own.
private let looksAtTheProgram:
  [(what: String, then: ProcessRow?, now: ProcessRow?, is11Its: Bool)] =
    [
      ("it ran as the signal came", running(10), running(10), true),
      ("it ran as the signal came, and has ended", running(10), ended(10), true),
      ("its number was another's as the signal came", running(10), ended(10, startedAt: 2), false),
      ("the handler's look holds no row of it", nil, running(10), true),
      ("the look of now holds no row of it", running(10), nil, true),
    ]

/// A start under way on another thread may be given the number of a process that ended after the handler had read the processes:
/// what that one had started would be ended with the program.
@Test(arguments: looksAtTheProgram)
private func whatAnotherProcessOfTheProgramsNumberHadStartedAsTheSignalCameIsNotTheProgramsOwn(
  what: String, then: ProcessRow?, now: ProcessRow?, is11Its: Bool
) {
  let its = ProcessRow(pid: 11, parent: 10, group: 11, hasEnded: 0, started: 1)
  let itsNow = ProcessRow(pid: 11, parent: 1, group: 11, hasEnded: 0, started: 1)
  let after = [now].compactMap { $0 } + [itsNow]
  let found = processes(
    startedBy: 10, asTheSignalCame: [then].compactMap { $0 } + [its], now: after)
  #expect(otherGroupsLeft(by: 10, of: found, to: after) == (is11Its ? [11] : []), "\(what)")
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

/// Each process of the group had ended as it was first asked for, and one was not waited for yet, so that the system found it.
/// That one is waited for before the look reads it: the look holds no process of the group then, as it holds none of another
/// user's on macOS.
@Test func aGroupThatIsGoneByTheLookAtItIsNotToldAsLeft() throws {
  let program = try Running(["true"], output: .file("/dev/null"), errors: .file("/dev/null"))
  let pid = program.pid
  let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
  while try program.howItEnded() == nil {
    try #require(ContinuousClock.now < limit, "true has not ended")
    usleep(1_000)
  }
  #expect(isThere(pid))
  let left = groupsLeft(of: [pid]) { () throws(ProcessesNotRead) in
    waitpid(pid, nil, 0)
    return try processesNow()
  }
  #expect(left.known == [])
  #expect(left.notRead == nil)
}

#if os(Linux)
  /// glibc ends a thread that is to be cancelled as it opens or reads a file, in a signal's handler too, and every wait of
  /// the process would then wait for good for the programs to be asked to end.
  @Test func theProcessesAreReadOnAThreadThatIsToBeCancelled() throws {
    // how many were read, in memory that lasts until the thread is joined
    let given = UnsafeMutablePointer<Int32>.allocate(capacity: 1)
    unsafe given.initialize(to: 0)
    defer { unsafe given.deallocate() }
    var thread = pthread_t()
    let status = unsafe pthread_create(
      &thread, nil,
      { argument in
        guard let given = unsafe argument?.assumingMemoryBound(to: Int32.self) else { return nil }
        pthread_cancel(pthread_self())
        // far more than run here: fewer than there are would be an error
        let room = 1 << 18
        let rows = UnsafeMutablePointer<ProcessRow>.allocate(capacity: room)
        unsafe given.pointee = readProcessTable(rows, Int32(room))
        pthread_setcancelstate(Int32(PTHREAD_CANCEL_DISABLE), nil)
        unsafe rows.deallocate()
        return nil
      }, given)
    try #require(status == 0)
    pthread_join(thread, nil)
    let read = unsafe given.pointee
    #expect(read > 0)
  }

  /// The processes found, or the error, where /proc were a folder that holds this process's own file as that of one process, and
  /// that of another, which `make` makes at the path it is given. The first is given as 1 and the other as 2, whatever their numbers: the
  /// other is the one that the system names last, so that it is met with the first read.
  private func processes(
    inRoomFor room: Int = 3, besideOneMadeBy make: (String) throws -> Void
  ) throws -> (found: [Int32], error: Int32) {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "process-runner-tests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    for process in ["1", "2"] {
      try FileManager.default.createDirectory(
        at: folder.appending(path: process), withIntermediateDirectories: true)
    }
    let inTurn = try numbersInTurn(in: folder.path)
    try #require(inTurn.count == 2)
    try Data(contentsOf: URL(fileURLWithPath: "/proc/self/stat")).write(
      to: folder.appending(path: "\(inTurn[0])/stat"))
    try make(folder.appending(path: "\(inTurn[1])/stat").path)
    let rows = UnsafeMutablePointer<ProcessRow>.allocate(capacity: room)
    defer { unsafe rows.deallocate() }
    errno = 0
    let read = unsafe readProcessTableIn(folder.path, rows, Int32(room))
    let error = errno
    if read < 0 { return ([], error) }
    let found = unsafe UnsafeBufferPointer(start: rows, count: Int(read)).map(\.pid)
    return (found.map { $0 == inTurn[0] ? 1 : 2 }, 0)
  }

  /// As the system names them, which hangs on the file system.
  private func numbersInTurn(in folder: String) throws -> [Int32] {
    guard let opened = unsafe opendir(folder) else {
      throw Refused("\(folder) cannot be read: \(errno)")
    }
    defer { unsafe closedir(opened) }
    var numbers: [Int32] = []
    while let entry = unsafe readdir(opened) {
      let name = unsafe withUnsafePointer(to: &entry.pointee.d_name) {
        unsafe $0.withMemoryRebound(to: CChar.self, capacity: 256) { unsafe String(cString: $0) }
      }
      if let number = Int32(name) { numbers.append(number) }
    }
    return numbers
  }

  /// There are more than there is room for only where one more is read: one that is gone, or whose own error is the word of the look,
  /// is met here once there is no room left.
  @Test func moreProcessesThanThereIsRoomForAreThoseThatAreRead() throws {
    let gone = try processes(inRoomFor: 1, besideOneMadeBy: { _ in })
    #expect(gone.found == [1])
    #expect(gone.error == 0)
    let notRead = try processes(
      inRoomFor: 1,
      besideOneMadeBy: {
        try FileManager.default.createSymbolicLink(atPath: $0, withDestinationPath: $0)
      })
    #expect(notRead.error == ELOOP)
    let oneMore = try processes(
      inRoomFor: 1,
      besideOneMadeBy: {
        try Data(contentsOf: URL(fileURLWithPath: "/proc/self/stat")).write(
          to: URL(fileURLWithPath: $0))
      })
    #expect(oneMore.error == EOVERFLOW)
  }

  /// One left out is taken for one that is gone, so what it had started would be left running with no word of it. Its file is
  /// one that links to itself, which cannot be opened, a folder, which can be opened and not be read, or one that does not
  /// say what is asked of it.
  @Test(arguments: [
    ("a link to itself", ELOOP), ("a folder", EISDIR), ("", EBADMSG), ("2 (sh) S 1 2", EBADMSG),
  ])
  func aProcessThatCannotBeReadIsAnErrorOfTheWholeLook(fileOrItsText: String, wanted: Int32) throws
  {
    let (found, error) = try processes(besideOneMadeBy: { file in
      switch fileOrItsText {
      case "a link to itself":
        try FileManager.default.createSymbolicLink(atPath: file, withDestinationPath: file)
      case "a folder":
        try FileManager.default.createDirectory(atPath: file, withIntermediateDirectories: false)
      case let text: try Data(text.utf8).write(to: URL(fileURLWithPath: file))
      }
    })
    #expect(found == [])
    #expect(error == wanted)
  }

  /// The system refused nothing there, so neither its words of that error, "Bad message", nor a look for why it refuses says
  /// what is wrong.
  @Test func whereAFileOfProcSaysNothingOfAProcessTheRefusalSaysThatAndSendsToWhatIsMountedThere() {
    let refused = ProcessesNotRead(error: EBADMSG).refusal(
      "it was ended, but another may still run")
    #expect(
      refused.description
        == "it was ended, but another may still run, as the system's processes could not be read (a file of /proc did not say "
        + "what is asked of a process): look for it with ps -eo pid,ppid,pgid,args. The /proc of this process is not the "
        + "kernel's own, or is one of a kernel that writes it otherwise than this library reads it. Look at what is mounted "
        + "there with stat -f -c %T /proc, which gives proc for the kernel's own, and at what a file there says with cat "
        + "/proc/self/stat, which is to give a number, a name in brackets, a letter and 19 numbers or more. Where it is not "
        + "the kernel's own, as in a container that has other files there, give this process that one. Where it is, what mends "
        + "it is not known here. ps reads the same /proc, so until then it may not show what still runs"
    )
  }

  /// Its folder may be there still as the file in it is gone.
  @Test func aProcessThatIsGoneAsItIsReadIsLeftOut() throws {
    let (found, error) = try processes(besideOneMadeBy: { _ in })
    #expect(found == [1])
    #expect(error == 0)
  }

  /// With EACCES, as a file is refused whose rights keep this user from it. A /proc that is mounted with hidepid refuses the processes of
  /// others with another error, which `aProcessThatProcIsMountedToHideFromThisUserIsLeftOutOfTheLook` holds.
  @Test(.enabled(if: geteuid() != 0, "the rights of files hold for no root"))
  func aProcessWhoseFileThisUserHasNoRightToReadIsLeftOut() throws {
    let (found, error) = try processes(besideOneMadeBy: { file in
      try Data().write(to: URL(fileURLWithPath: file))
      try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file)
    })
    #expect(found == [1])
    #expect(error == 0)
  }
#endif
