public import Foundation
import SignalsAtTheStart
import Synchronization

/// The first signal, 0 where none came. Set once for good.
// one-owner: signal-handler: the handler of the four signals writes the first that comes, and reads by it that a later one is not the first
private let interruption = Atomic<Int32>(0)

/// Whether the work's programs that ran were asked to end for it. Set once for good.
// one-owner: signal-handler: the handler of the four signals writes it once it has asked the programs, which other threads hold for
private let worksProgramsWereAskedToEndAtTheSignal = Atomic<Bool>(false)

@available(*, unavailable, message: "write interruptingSignal != nil")
public var isInterrupted: Bool { fatalError("no call of it compiles") }

/// The first signal that asked this process to end.
public var interruptingSignal: Int32? {
  let signal = interruption.load(ordering: .sequentiallyConsistent)
  return signal == 0 ? nil : signal
}

/// Whether a signal came, and the work's programs that ran were asked to end for it. Where another thread is still in
/// its handler this holds until they were, as the refusal says whether the processes could be read, which is known by
/// then, and as what the programs had started is looked for among those. Asked for the work's alone: nothing of the
/// cleanup's holds for the handler.
func theWorksProgramsWereAskedToEndAtASignal() -> Bool {
  while interruptingSignal != nil {
    if worksProgramsWereAskedToEndAtTheSignal.load(ordering: .sequentiallyConsistent) {
      return true
    }
    usleep(1_000)
  }
  return false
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
///
/// The handler may call it: it compares the signal it is given and reads whether SIGTERM was ignored as this process began,
/// and does no more.
func signalThatAsksToEnd(atTheFirst signal: Int32) -> Int32 {
  signal == SIGINT || signalWasIgnoredWhenTheProcessBegan(SIGTERM) == 1 ? signal : SIGTERM
}

/// Whether a program is the work's or the cleanup's, which its start says and which holds for as long as it runs: what
/// becomes of it at the first signal that asks this process to end, whether that comes before its start, during it or
/// while the program runs. A second SIGINT or SIGTERM kills the programs of both, as `handleSignals()` says. A signal that
/// was ignored as this process began, as SIGINT and SIGHUP are under `nohup … &` of a sh, is not heard: it asks nothing and
/// forces no end, as is said there too.
public enum AtASignal: Sendable {
  /// The program is the work's, as that of a start given no `atASignal` is. Where it runs as the signal comes it is asked
  /// to end, unless `Running.askToEnd()` asked it before, every wait for it ends it and throws, and `howItEnded()` throws.
  /// After the signal the start throws, and starts nothing: its refusal names the signal and the program that was not
  /// started. That is as it should be for a program of the work's. Where the refusal names a program of the cleanup's,
  /// what that was to do is left undone, as its start did not say whose it is: give that start
  /// `atASignal: .runsAsCleanup`, and where it is `run`, `attempt`, `attemptInOneLog` or `answer` its `stoppingAfter:` with it.
  case endsAsWork
  /// The program is the cleanup's, and runs to its end: it is started after the signal too, it is sent nothing for the
  /// signal, no wait for it and no `howItEnded()` throws for that, a wait that gives its end leaves what it left running,
  /// and the `ended` of a `SignalReport` is not told of it. Letting go of it, a wait past its time and
  /// `Running.askToEnd()` ask it to end as ever.
  ///
  /// For a start of the cleanup's alone. One that hangs is not ended by the first signal, and where nobody sends a second
  /// SIGINT or SIGTERM it runs until the bound of its wait, and without end where that is `Running.waitWithNoBound()`. So
  /// `run`, `attempt`, `attemptInOneLog` and `answer` take the mark only together with a bound, as
  /// `Running.wait(stoppingAfter:)` always does. Its wait does not stop the work either, where one is made in the midst of
  /// that: the next start of the work's does, or `refuseIfInterrupted()`.
  ///
  /// So too for a server that the work runs beside its other programs, where a signal is not to end the look at it nor the
  /// waits for the others by it: it is ended by `Running.end()` once those are over, which is this process's to call after a
  /// signal too.
  ///
  /// One that writes where the reader is gone, as to this process's own output or errors after a SIGPIPE, is ended by a
  /// SIGPIPE of its own, unless this process was started with that signal ignored (on a closed terminal its write fails
  /// and no signal ends it): give one that prints a `.file` for both, as `.file("/dev/null")`, or start it by `attempt`,
  /// `attemptInOneLog` or `answer`, which have it write into files.
  ///
  /// Its start and its waits do not hold for a handler that another thread is still in. A process that exits right after
  /// its cleanup, while other threads still run programs of the work's, may so be gone before those were asked to end,
  /// and they run on, as they do with no signal come where a process exits without waiting for them. Call
  /// `refuseIfInterrupted()` before that exit: once a signal came it holds until they were asked, and then throws.
  case runsAsCleanup
}

/// Throws once a signal has asked this process to end: for work that starts no program. Where another thread is still
/// in the handler of that signal, it holds until `SignalReport`'s `came` has returned and the programs were asked to
/// end, and then throws. Called by that `came` itself it never returns. No start of the work's and no wait for one of
/// its programs needs a call of this before it, as each throws by itself then. A start and a wait of the cleanup's do
/// not throw for the signal: work that goes on after one, and starts no program of its own next, calls this. So does a
/// process before it exits while other threads still run programs of the work's, as `AtASignal.runsAsCleanup` says.
public func refuseIfInterrupted() throws(Refused) {
  if theWorksProgramsWereAskedToEndAtASignal() { throw refusalOfTheSignal() }
}

/// With `words` for a start alone: those of the program it did not start, for a cleanup that prints the refusal to say
/// what it left undone. With `mayStillRun` of a program that was ended for the signal, and its first words where it was `killed`:
/// with no `mayStillRun` it is of the programs of the work's that ran as the signal came, where the handler could not read what
/// they had started. Its words leave out what mends that the processes could not be read, which the value has.
func refusalOfTheSignal(
  toStart words: [String]? = nil, killed: String? = nil, mayStillRun ofOne: MayStillRun? = nil
) -> Refused {
  let signal = interruption.load(ordering: .sequentiallyConsistent)
  let notStarted =
    words.map {
      ": \(Running.firstWords(of: $0)) was not started, as no work is begun after a signal"
    } ?? ""
  let mayStillRun =
    ofOne
    ?? whyTheProcessesWereNotReadAtTheSignal().map {
      MayStillRun(program: nil, notKnown: $0.notKnown)
    }
  let kill = killed.map { ". \(Stop.saidOfTheKill(of: $0))" } ?? ""
  return Refused(
    "ended by signal \(signal)\(notStarted)\(kill)\(mayStillRun.map { ". \($0.withoutTheMend)" } ?? "")",
    mayStillRun: mayStillRun)
}

/// SIGPIPE too, as a process whose reader is gone ends with its cleanup done.
let signalsThatEnd = [SIGINT, SIGTERM, SIGHUP, SIGPIPE]

func signalsHandled() -> sigset_t {
  var set = sigset_t()
  unsafe sigemptyset(&set)
  for signal in signalsThatEnd {
    unsafe sigaddset(&set, signal)
  }
  return set
}

/// A program of the work's that this process had started and not given up as a signal came, and none of the cleanup's,
/// which the first signal does not end: one that ran, and was ended for it or was being ended as it came, or one that
/// had ended before, as `Running.howItEnded()` finds it, and was let go of, or its wait threw, after the signal.
public struct EndedProgram: Sendable {
  /// As `Running.firstWords(of:)` gives them.
  public let words: String
  public let pid: Int32
  /// How the program itself ended, which is never `.stoppedByThisProcess`: `isKilled` and `mayStillRun` say the rest. Nil where
  /// that is not known, as where it was not over once it had been waited for, or where this process waited for it by another
  /// way: nothing is sent to it from then on, and what it left runs on.
  public let end: End?
  /// As it, or a process of its group, still ran `timeToEnd` after it was let go of or its wait met the signal, or as
  /// `Running.killThenEndWhatItStarted()` killed it.
  public let isKilled: Bool
  /// What of it was still there 10 seconds after it was killed, however long it had to end, in its group and in those that
  /// it had started, or that this is not known, or that nothing is sent to it any more, as this process waited for the
  /// program by another way.
  public let mayStillRun: MayStillRun?

  @available(*, unavailable, message: "write mayStillRun != nil, or say what mayStillRun says")
  public var stillRuns: Bool { fatalError("no call of it compiles") }
  /// The time that its start gave it to end by itself, by `endingWithin:` or as `Running.timeToEnd`.
  public let timeToEnd: Duration

  @available(*, unavailable, renamed: "timeToEnd")
  public var seconds: Int { fatalError("no call of it compiles") }
}

/// What a process says of a signal. The first two are called in the signal handler, which may have interrupted any
/// thread at any place: they call the system alone, and neither allocate nor take a lock.
@safe public struct SignalReport: Sendable {
  public typealias Came =
    @convention(c) (
      _ signal: Int32, _ isFirst: Bool, _ info: UnsafeMutablePointer<siginfo_t>?
    ) -> Void
  public typealias ProgramsSignaled = @convention(c) (_ signal: Int32, _ isFirst: Bool) -> Void

  fileprivate let came: Came
  fileprivate let programsSignaled: ProgramsSignaled
  fileprivate let ended: @Sendable (EndedProgram) -> Void

  /// - Parameters:
  ///   - came: at the first signal, before the work's programs that ran as it came are asked to end. At a second SIGINT
  ///     or SIGTERM, before every program is killed, the cleanup's too. Either may end the process that sent the
  ///     signal, one of the programs or of what they started, so what is to be read of the sender is read here. A
  ///     program of the work's whose start was under way on another thread as the signal came may be asked while this
  ///     still runs, as its start asks it as soon as it is made. At the first signal every wait for a program of the
  ///     work's holds until this returns, and so do `howItEnded()` of one, `refuseIfInterrupted()` and a start of the
  ///     work's that comes to make its program meanwhile. Nothing of the cleanup's on another thread holds for it.
  ///   - programsSignaled: after the work's programs were asked to end at the first signal, and after every program was
  ///     killed at a second SIGINT or SIGTERM. Its `signal` is the one that came to this process, not what the programs
  ///     were sent, which is SIGTERM where the first is a SIGHUP or a SIGPIPE, unless this process began with SIGTERM
  ///     ignored: they are sent the one that came then.
  ///   - ended: later, in no handler, for each program as `EndedProgram` says, once that and each group that it had started
  ///     is over, or was killed and has had its 10 seconds to be over.
  public init(
    came: @escaping Came, programsSignaled: @escaping ProgramsSignaled,
    ended: @escaping @Sendable (EndedProgram) -> Void
  ) {
    unsafe self.came = unsafe came
    self.programsSignaled = programsSignaled
    self.ended = ended
  }
}

/// The address of the report, 0 for none: never freed, as the handler may be reading it.
// one-owner: signal-handler: the handler of the four signals reads it, to call the first two functions of the report
private let report = Atomic<UInt>(0)

private func reportNow() -> UnsafeMutablePointer<SignalReport>? {
  unsafe UnsafeMutablePointer(bitPattern: report.load(ordering: .sequentiallyConsistent))
}

/// Gives what is said of each signal from now on, in place of any given before.
public func setSignalReport(_ new: SignalReport) {
  let made = UnsafeMutablePointer<SignalReport>.allocate(capacity: 1)
  unsafe made.initialize(to: new)
  report.store(UInt(bitPattern: made), ordering: .sequentiallyConsistent)
}

func tell(of program: EndedProgram) {
  unsafe reportNow()?.pointee.ended(program)
}

/// Takes SIGINT, SIGTERM, SIGHUP and SIGPIPE for this process from now on; the first start of a program does it too.
/// One of the four that was ignored when this process began, as under nohup (SIGHUP) or as a program a shell starts in
/// the background (SIGINT), is not taken and stays ignored. A SIGPIPE that this process ignores itself as the
/// signals are taken is not taken either, as a process does that reads the error of the write instead; the other three are
/// taken though it ignores them. Each program starts with every signal ignored when this process began still ignored, and
/// every other at its default, though this process ignores it.
///
/// Throws, and takes none of them, where one that it would take has a handler by then, which this process has set or a library
/// in it, as one that reports crashes: that handler would be called no more, with no word of it. Every start is refused for the
/// same until that is mended. Either call this before that handler is set, which then takes the place of this library's: at that
/// signal nothing asks the programs to end, no wait throws and `interruptingSignal` stays nil. Or set none, and have its work
/// done as the signal comes by a `SignalReport`, or after it by what a throwing wait or start leaves to be done.
///
/// The signals are taken once. A second call does nothing, also where this process has set a handler for one of them since:
/// that has taken the place of this library's.
///
/// At the first signal the work's programs that run are asked to end, by SIGINT where the signal is that and by SIGTERM
/// at any other, but none that `Running.askToEnd()` asked before, and each wait under way for one ends it and throws.
/// It ends this process no more than that: a start of the work's after the signal is refused, and work that starts no
/// program asks `refuseIfInterrupted()`. The programs whose start says by `atASignal` that they are the cleanup's run
/// on, and are started after the signal too.
///
/// Where this process began with SIGTERM ignored, its programs ignore it too, so there they are asked by the signal that
/// came, whichever of the other three it was, and one that cleans up at SIGTERM alone ends at once with its cleanup undone.
/// Letting go of a program, a wait past its time and `Running.askToEnd()` send SIGTERM there too: one that does not take
/// it by itself is not asked by it, and is killed once its time to end is over.
///
/// A SIGINT or a SIGTERM after the first signal, whichever that was, kills the programs, the cleanup's too, and ends this
/// process at once, with its cleanup undone. A folder of `attempt`, `attemptInOneLog` or `answer` stays then, with what the
/// program printed: it is process-runner-…, in the temporary folder, and open to this user alone. What the programs started in
/// groups of their own runs on, and so does a program that another thread is just starting, whose number is not known yet. A
/// SIGPIPE or a SIGHUP after the first signal does nothing, and the report is not told of it, as nobody asks by either for the
/// end to be forced: each line a cleanup writes after the reader is gone raises a SIGPIPE, and as its terminal is closed a
/// program of an interactive bash is sent two SIGHUP, one by the system and one by bash.
public func handleSignals() throws(Refused) {
  try handlersOfTheSystem.withLock { areTaken throws(Refused) in
    if areTaken { return }
    try takeTheSignals()
    areTaken = true
  }
}

/// Whether the four signals were taken. The system holds one handler for each signal of the whole process, and gives no way to
/// set one only where none is: a second thread that begins its first start is not to find some of them taken, or to look at one
/// as this library sets it. Beside those handlers it guards its own value, whether they were set, by which a second call does
/// nothing. Nothing under it waits. It is a lock, as a start is
/// made in a `defer` and on threads that have no task, where no owner can be waited for.
// one-owner: outside-the-process: the system's own table of what is done at each signal, one for the whole process, is read and then written by one thread at a time
private let handlersOfTheSystem = Mutex<Bool>(false)

/// The signals a program starts at their default: all but those ignored when this process began, which a program
/// starts with ignored too, as one a shell starts does.
let signalsNotIgnoredWhenThisProcessBegan: sigset_t = {
  var set = sigset_t()
  unsafe sigfillset(&set)
  for signal in 1..<signalNumbersEnd() where signalWasIgnoredWhenTheProcessBegan(signal) == 1 {
    unsafe sigdelset(&set, signal)
  }
  return set
}()

/// The names by which a refusal says them.
private let namesOfSignalsThatEnd = [
  SIGINT: "SIGINT", SIGTERM: "SIGTERM", SIGHUP: "SIGHUP", SIGPIPE: "SIGPIPE",
]

/// Whether the system calls a function of this process at the signal, which it does not where that is at its default or ignored.
private func hasAHandler(_ signal: Int32) -> Bool {
  var now = sigaction()
  guard unsafe sigaction(signal, nil, &now) == 0 else { return false }
  #if canImport(Darwin)
    let handler = unsafe now.__sigaction_u.__sa_handler
  #else
    let handler = unsafe now.__sigaction_handler.sa_handler
  #endif
  let address = unsafe unsafeBitCast(handler, to: UInt.self)
  return unsafe address != unsafeBitCast(SIG_DFL, to: UInt.self)
    && address != unsafeBitCast(SIG_IGN, to: UInt.self)
}

private func takeTheSignals() throws(Refused) {
  var notIgnored = signalsNotIgnoredWhenThisProcessBegan
  let toTake = signalsThatEnd.filter { signal in
    // ignoring SIGPIPE is how a process says that it reads the error of the write instead. One that ignores another of
    // the four does it most often to take the signal by another way, as a dispatch source; left alone, its programs,
    // which lead groups of their own, would outlive it
    unsafe sigismember(&notIgnored, signal) == 1
      && !(signal == SIGPIPE && signalIsIgnoredNow(SIGPIPE) == 1)
  }
  let handled = toTake.filter(hasAHandler).compactMap { namesOfSignalsThatEnd[$0] }
  if !handled.isEmpty {
    throw Refused(
      "this process has a handler for \(handled.joined(separator: " and for ")) already, its own or one that a library in it has set, "
        + "as one that reports crashes, and what this library does at a signal would take its place, with no word of it: call "
        + "handleSignals() before that handler is set, which has that signal for itself then, so that this library asks no program "
        + "to end at it; or set none, and do its work by what the part on signals in this library's README.md names: "
        + "setSignalReport(_:) as the signal comes, and a start with atASignal: .runsAsCleanup after it"
    )
  }
  // each made here, as making one in the handler would allocate or wait for the thread that makes it
  makeProgramSlots()
  makeRoomForTheProcessesAtTheSignal()
  _ = interruptingSignal
  _ = worksProgramsWereAskedToEndAtTheSignal.load(ordering: .sequentiallyConsistent)
  _ = unsafe reportNow()
  var action = sigaction()
  let handler:
    @convention(c) (Int32, UnsafeMutablePointer<siginfo_t>?, UnsafeMutableRawPointer?) -> Void = {
      signal, info, _ in
      let errorBefore = errno
      defer { errno = errorBefore }
      let (isFirst, _) = interruption.compareExchange(
        expected: 0, desired: signal, ordering: .sequentiallyConsistent)
      // neither asks for the end to be forced, as handleSignals() says: one taken for a second signal would kill the
      // programs in their cleanup, the cleanup's own too, and end this process
      if !isFirst, signal == SIGPIPE || signal == SIGHUP { return }
      let report = unsafe reportNow()
      unsafe report?.pointee.came(signal, isFirst, info)
      if isFirst {
        // a program may end at once as it is asked, and nothing names what it had started then
        readTheProcessesAtTheSignal()
        signalTheWorksProgramsOnce(signalThatAsksToEnd(atTheFirst: signal))
        worksProgramsWereAskedToEndAtTheSignal.store(true, ordering: .sequentiallyConsistent)
        unsafe report?.pointee.programsSignaled(signal, true)
        return
      }
      killPrograms()
      unsafe report?.pointee.programsSignaled(signal, false)
      var none = sigaction()
      unsafe sigaction(signal, &none, nil)
      raise(signal)
    }
  #if canImport(Darwin)
    unsafe action.__sigaction_u.__sa_sigaction = handler
  #else
    unsafe action.__sigaction_handler.sa_sigaction = handler
  #endif
  // without SA_RESTART: the pause between a wait's two looks is cut short
  action.sa_flags = Int32(SA_SIGINFO)
  // one at a time on a thread, as both tell of theirs
  action.sa_mask = signalsHandled()
  for signal in toTake { unsafe sigaction(signal, &action, nil) }
}
