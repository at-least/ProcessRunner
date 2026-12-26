import Foundation
import ProcessTable
import SignalsAtTheStart
import Synchronization

// The handler of the four signals, and all that it reads, writes and calls in Swift. It may have interrupted any thread at any
// place, one too that holds the lock of an allocation: a call that allocates or takes a lock would then hold this process at a
// Ctrl-C for good, and so seldom that no test would tell. So the compiler is to refuse one, by `@_noLocks` on `handleASignal`: that
// refuses an allocation too, and a use of a global that is made at its first use, as that holds a lock. The compiler follows
// each call that it can see the body of. A debug build shows it one file at a time, so it refuses a call of a function in
// another file: what the handler calls stands in this one, or in C with the mark that ProcessTable.h tells of. A generic
// function of this library's own is not to be called here: that a debug build makes a version of it for the one type, which
// needs nothing made as it runs, was seen of 6.4 alone.
//
// The attribute's name begins with "_", so no version of Swift promises it, and one that has it may refuse what another takes, which
// would break the build of who uses this library. So it is there for 6.4 alone. With any other compiler nothing looks at the
// handler, and what 6.4 found in these lines does not say what that one makes of them. The version is asked for, as
// `hasAttribute(_noLocks)` is false with a compiler that has it.
#if compiler(>=6.4) && compiler(<6.5)
  @_noLocks
#endif
func handleASignal(
  _ signal: Int32, _ info: UnsafeMutablePointer<siginfo_t>?, _ context: UnsafeMutableRawPointer?
) {
  let errorBefore = errorNumber()
  defer { setErrorNumber(errorBefore) }
  let shared = unsafe sharedWithTheSignalHandler().assumingMemoryBound(
    to: SharedWithTheHandler.self)
  let isFirst = unsafe shared.pointee.recordWhereNoneCameBefore(signal)
  // neither asks for the end to be forced, as handleSignals() says: one taken for a second signal would kill the
  // programs in their cleanup, the cleanup's own too, and end this process
  if !isFirst, signal == SIGPIPE || signal == SIGHUP { return }
  let report = unsafe shared.pointee.reportNow()
  if let report = unsafe report {
    let came = unsafe unsafeBitCast(report.pointee.came, to: (@convention(c) () -> Void).self)
    unsafe callCame(came, signal, isFirst, info)
  }
  if isFirst {
    // a program may end at once as it is asked, and nothing names what it had started then
    unsafe shared.pointee.processes.read()
    unsafe shared.pointee.programs.signalTheWorksOnce(signalThatAsksToEnd(atTheFirst: signal))
    unsafe shared.pointee.sayThatTheWorksProgramsWereAskedToEnd()
  } else {
    unsafe shared.pointee.programs.kill()
  }
  if let report = unsafe report {
    unsafe callProgramsSignaled(report.pointee.programsSignaled, signal, isFirst)
  }
  if !isFirst { raiseAtItsDefault(signal) }
}

/// Made at its first use, so the compiler refuses a use of it in the handler, which is given it by
/// `giveToTheSignalHandler`. Never freed, as the handler may be reading it.
nonisolated(unsafe) let sharedWithTheHandler: UnsafeMutablePointer<SharedWithTheHandler> = {
  let made = UnsafeMutablePointer<SharedWithTheHandler>.allocate(capacity: 1)
  unsafe made.initialize(to: SharedWithTheHandler())
  return unsafe made
}()

/// All that the handler shares with the rest of this library, in one value: what makes it makes each part of it.
struct SharedWithTheHandler: ~Copyable {
  // one-owner: signal-handler: the handler of the four signals writes the first that comes, and reads by it that a later one is not the first
  private let interruption = Atomic<Int32>(0)
  // one-owner: signal-handler: the handler of the four signals writes it once it has asked the programs, which other threads hold for
  private let worksProgramsWereAsked = Atomic<Bool>(false)
  // one-owner: signal-handler: the handler of the four signals reads it, to call the first two functions of the report
  private let report = Atomic<UInt>(0)
  let processes = ProcessesAtTheSignal(room: rowsOfATable)
  let programs = ProgramSlots()

  /// 0 where none came. Set once for good.
  var firstSignal: Int32 { interruption.load(ordering: .sequentiallyConsistent) }

  /// Whether the work's programs that ran were asked to end for the first signal. Set once for good.
  var worksProgramsWereAskedToEnd: Bool {
    worksProgramsWereAsked.load(ordering: .sequentiallyConsistent)
  }

  /// Nil where none was given.
  func reportNow() -> UnsafeMutablePointer<SignalReport>? {
    unsafe UnsafeMutablePointer(bitPattern: report.load(ordering: .sequentiallyConsistent))
  }

  /// One that is never freed, as the handler may be reading it.
  func give(report new: UnsafeMutablePointer<SignalReport>) {
    report.store(UInt(bitPattern: new), ordering: .sequentiallyConsistent)
  }

  /// By the handler, once for each signal: writes it as the first, and gives whether it is that. One that comes after another
  /// changes nothing.
  fileprivate func recordWhereNoneCameBefore(_ signal: Int32) -> Bool {
    interruption.compareExchange(
      expected: 0, desired: signal, ordering: .sequentiallyConsistent
    ).exchanged
  }

  /// By the handler.
  fileprivate func sayThatTheWorksProgramsWereAskedToEnd() {
    worksProgramsWereAsked.store(true, ordering: .sequentiallyConsistent)
  }
}

/// The system's processes as the first signal came, which the handler reads before the programs are asked to end.
@safe struct ProcessesAtTheSignal: ~Copyable {
  /// Made with the value, as the handler may not allocate. Written once, by the handler.
  private let rows: UnsafeMutablePointer<ProcessRow>
  private let room: Int32
  /// Below 0 where they could not be read: the system's number of its error, negated.
  // one-owner: signal-handler: the handler of the first signal writes it once it has read the processes, which other threads read after
  private let count = Atomic<Int>(0)

  init(room: Int) {
    self.room = Int32(room)
    unsafe rows = .allocate(capacity: room)
  }

  /// By the handler.
  fileprivate func read() {
    let read = unsafe readProcessTable(rows, room)
    count.store(
      read < 0 ? min(-1, -Int(errorNumber())) : Int(read), ordering: .sequentiallyConsistent)
  }

  /// Nil too where no signal has come.
  func whyNotRead() -> ProcessesNotRead? {
    let count = count.load(ordering: .sequentiallyConsistent)
    return count < 0 ? ProcessesNotRead(error: Int32(-count), when: .asTheSignalCame) : nil
  }

  /// None where no signal has come.
  func asRead() throws(ProcessesNotRead) -> [ProcessRow] {
    if let notRead = whyNotRead() { throw notRead }
    let count = count.load(ordering: .sequentiallyConsistent)
    return unsafe Array(UnsafeBufferPointer(start: rows, count: count))
  }
}

/// What the work's programs are sent at the first signal, from the handler and from a start under way as it came.
/// SIGHUP and SIGPIPE say something of this process alone, that its terminal or its reader is gone; what its programs
/// are to be told is to end. A program may ignore either, as one does that reads the error of its writes or that nohup
/// started, or read its settings anew at a SIGHUP, as a server does: sent that, it would run on until it is killed,
/// with its cleanup undone. SIGINT asks to end, and is kept, as a program may clean up at that one alone: Python's
/// default does, and ends at once at a SIGTERM. A shell without job control, as one that runs a script, starts what it
/// runs by & with SIGINT ignored, so at a SIGINT nothing asks such a process of the group of one of them to end, unless
/// it takes that signal by itself, and it is killed once the program's time to end is over. The library still sends no
/// SIGTERM after the SIGINT: that would be a second signal to a program that handles them as this library does, and end
/// it at once with its cleanup undone.
///
/// Where this process began with SIGTERM ignored, its programs start with it ignored too, and one that does not take it by
/// itself would be asked by nothing. There each is sent the signal that came: this process did not begin with that one
/// ignored, as the handler took it, so a program starts with it at its default. What that costs: a program that takes
/// SIGTERM by itself and not the signal that came ends at once there, with its cleanup undone.
func signalThatAsksToEnd(atTheFirst signal: Int32) -> Int32 {
  signal == SIGINT ? signal : signalThatAsksAnotherGroupToEnd(atTheFirst: signal)
}

/// What each group that a program of the work's had started beside its own is sent once that program has ended, where a signal has come
/// by then. It is a SIGTERM at a SIGINT too, as what a shell runs by & ignores the SIGINT. What that costs, whichever of the two is sent:
/// the program may have asked the group itself, and one that handles signals as this library does then takes a second SIGINT, or
/// SIGTERM, as the word to end at once, with its cleanup undone.
///
/// Where this process began with SIGTERM ignored the group ignores that as its program does, and is sent the signal that came. What that
/// costs: a group that takes SIGTERM by itself and not the signal that came ends at once there, with its cleanup undone, or, where it
/// ignores that one, as what a shell runs by & does a SIGINT, is asked by nothing, and is killed once its time to end is over.
func signalThatAsksAnotherGroupToEnd(atTheFirst signal: Int32) -> Int32 {
  signalWasIgnoredWhenTheProcessBegan(SIGTERM) == 1 ? signal : SIGTERM
}

/// The handler asks each program of the work's to end, as a signal sent to this process alone would leave them running. A slot is
/// taken by a start that has the `RightToStart`, and given up by the one that holds its program, which waits for nothing.
@safe struct ProgramSlots: ~Copyable {
  static let count = 256
  /// Made with the value, as the handler may not allocate, and never freed.
  let block: UnsafeMutablePointer<ProgramSlot>

  init() {
    unsafe block = .allocate(capacity: Self.count)
    for slot in 0..<Self.count { unsafe (block + slot).initialize(to: ProgramSlot()) }
  }

  /// By the handler: two words read of each slot, and two calls to the system.
  fileprivate func kill() {
    for slot in 0..<Self.count { unsafe block[slot].kill() }
  }

  /// By the handler, as `kill()`: at the first signal, by what `signalThatAsksToEnd` gives for it.
  fileprivate func signalTheWorksOnce(_ signal: Int32) {
    for slot in 0..<Self.count { unsafe block[slot].signalOnceWhereItIsTheWorks(signal) }
  }
}

/// What a signal handler reads of a program started and not yet waited for.
struct ProgramSlot: ~Copyable {
  /// 0 where the slot is free, and below 0 for a program that was sent a signal to end.
  // one-owner: signal-handler: the handler of the four signals reads which program to signal, and marks the one that it has asked to end
  private let number = Atomic<pid_t>(0)
  /// Not to be asked to end at the first signal. Written while the slot is free, before the number, and left as it is
  /// when the slot is given up: it says something only of the program whose number was read before it.
  // one-owner: signal-handler: the handler of the first signal reads whether it is to leave the program alone
  private let isOfTheCleanup = Atomic<Bool>(false)
  /// Whether this library has waited for the program, as it ends it. Its number stands for what is left of its group then, and
  /// for that alone, which a signal asks to end, unless it was asked before, and a second one kills.
  // one-owner: signal-handler: the handler of a signal tells by it an end that this library took from one that is gone by another way
  private let isWaitedForByThisLibrary = Atomic<Bool>(false)

  private var isFree: Bool { number.load(ordering: .sequentiallyConsistent) == 0 }

  /// Of a slot that is free, by the `RightToStart` alone.
  private func take(for pid: pid_t, isOfTheCleanup isMarked: Bool) {
    // before the number: another thread's handler that finds the number reads what this says of it
    isOfTheCleanup.store(isMarked, ordering: .sequentiallyConsistent)
    isWaitedForByThisLibrary.store(false, ordering: .sequentiallyConsistent)
    number.store(pid, ordering: .sequentiallyConsistent)
  }

  /// By the one that holds its program, and once: another start may take it from then on.
  func free() { number.store(0, ordering: .sequentiallyConsistent) }

  func markAsWaitedFor() {
    isWaitedForByThisLibrary.store(true, ordering: .sequentiallyConsistent)
  }

  /// Sends it the signal where it holds the slot, unless it was sent one this way before: the
  /// handler, a start under way on another thread as the signal came, `askToEnd()` and the end of one let go of may each ask
  /// it to end, and one that handles signals as this library does would end at once at a second, its cleanup undone.
  func signalOnce(_ signal: Int32, to pid: pid_t) {
    let (isMarked, _) = number.compareExchange(
      expected: pid, desired: -pid, ordering: .sequentiallyConsistent)
    if isMarked { sendWhereItIsItsOwn(signal, to: pid) }
  }

  /// By the handler, at the first signal.
  fileprivate func signalOnceWhereItIsTheWorks(_ signal: Int32) {
    // the number first: a slot may be given up and taken meanwhile, and the mark is then that of a later program, for
    // which this number no longer stands there
    let pid = number.load(ordering: .sequentiallyConsistent)
    if pid > 0, !isOfTheCleanup.load(ordering: .sequentiallyConsistent) {
      signalOnce(signal, to: pid)
    }
  }

  /// By the handler.
  fileprivate func kill() {
    let pid = number.load(ordering: .sequentiallyConsistent)
    if pid != 0 { sendWhereItIsItsOwn(SIGKILL, to: pid < 0 ? -pid : pid) }
  }

  /// Not where the program's end was taken by another way. Where this library took it, as it ends what the program left in its
  /// group, that is what gets the signal. The system is asked first and the mark is read after: the library stores the mark before
  /// it takes the end, so an end that it took is never found with the mark not there yet. What that costs: where another thread takes the
  /// end in the few instructions between the library's mark and its own wait, the mark stands beside an end that the library did not
  /// take, and the signal goes to the number, whosever that is by then, until the library's wait has failed and it has given up the slot.
  private func sendWhereItIsItsOwn(_ signal: Int32, to pid: pid_t) {
    if !endIsTaken(of: pid) || isWaitedForByThisLibrary.load(ordering: .sequentiallyConsistent) {
      sendToTheGroup(pid, signal)
    }
  }
}

extension ProgramSlot {
  /// What one start at a time may do: choose a free slot, have its program scored to die first (`scoredToDieFirst`, in
  /// Running.swift) and put it into the slot. The value is in a lock and is not copied, and nothing else makes one: who was not
  /// given it by `whileNoOtherStarts` has none of the three to call.
  struct RightToStart: ~Copyable {
    /// Held by a start from its look for a free slot until its program is in it, which is as long as the system takes to make the
    /// program: a pipe with a name among its files holds that until its other end is opened. Two starts at once would find the same
    /// slot free; and on Linux one would take the raised score for this process's own and leave it with that. macOS has no such
    /// score, and there it is the choice of the free slot alone that takes one start at a time. It guards no data: what is
    /// known of a program is held by its `Running`, and the handler reads the slots without it. It is a lock, as a start is made in a
    /// `defer` or a `deinit` and on threads that have no task, where no owner can be waited for.
    // one-owner: outside-the-process: this process's own score for the kernel's choice out of memory, one for the whole process, which a start on Linux raises, makes its program under and writes back
    private static let oneStartAtATime = Mutex(RightToStart())

    private init() {}

    /// Runs `start` with the right, while no other start has it.
    static func whileNoOtherStarts<Made: Sendable>(
      _ start: (borrowing RightToStart) throws(Refused) -> Made
    ) throws(Refused) -> Made {
      try oneStartAtATime.withLock { right throws(Refused) in try start(right) }
    }

    /// A slot that was looked at and found free, which nothing but `freeSlot()` makes, and which is used up as it is taken.
    struct FreeSlot: ~Copyable {
      let place: Int
      fileprivate init(at place: Int) { self.place = place }
    }

    /// Nil where each has a program.
    func freeSlot() -> FreeSlot? {
      let place = (0..<ProgramSlots.count).first {
        unsafe sharedWithTheHandler.pointee.programs.block[$0].isFree
      }
      guard let place else { return nil }
      return FreeSlot(at: place)
    }

    func take(_ slot: consuming FreeSlot, for pid: pid_t, isOfTheCleanup: Bool) {
      unsafe sharedWithTheHandler.pointee.programs.block[slot.place].take(
        for: pid, isOfTheCleanup: isOfTheCleanup)
    }
  }
}

/// Whether this process has waited for the program by another way than this library, as by a wait for any child: its number may
/// be another process's from then on, and is sent nothing. Asked directly before each first signal, as nothing else tells it:
/// another thread may take the end at any time. The few instructions between the two cannot be closed by `kill`, which takes a
/// number, whosever that is.
private func endIsTaken(of pid: pid_t) -> Bool {
  var end = ChildEnd()
  return unsafe readChildEnd(pid, &end) != 0 && errorNumber() == ECHILD
}
