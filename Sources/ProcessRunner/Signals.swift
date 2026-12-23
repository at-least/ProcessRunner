public import Foundation
import SignalsAtTheStart
import Synchronization

/// Written by the signal handler and read between programs, each set once for good: the first signal, and whether it was
/// passed on to the programs that ran.
private let interruption = Atomic<Int32>(0)
private let interruptionIsPassedOn = Atomic<Bool>(false)

public var isInterrupted: Bool { interruptingSignal != nil }

/// The first signal that asked this process to end.
public var interruptingSignal: Int32? {
  let signal = interruption.load(ordering: .sequentiallyConsistent)
  return signal == 0 ? nil : signal
}

/// Whether a signal came, and was passed on to the programs that ran: one that another thread is passing on is waited
/// for, as it would reach a program started now too, and as the refusal says whether the processes could be read, which
/// is known once it is passed on.
func aSignalWasPassedOn() -> Bool {
  while isInterrupted {
    if interruptionIsPassedOn.load(ordering: .sequentiallyConsistent) { return true }
    usleep(1_000)
  }
  return false
}

/// What a start does where a signal has asked this process to end by the time it is about to make its program. A signal
/// that comes later is sent to the program whichever is given, but not to one that `Running.askToEnd()` asked to end
/// before; the program's wait throws in either case.
public enum AfterASignal: Sendable {
  /// The program is started, as the cleanup's: it is sent none of that signal, no wait for it and no `howItEnded()`
  /// throws for the signal, and a wait that gives its end leaves what it left running. For a start of the cleanup's
  /// alone.
  case startsAsCleanup
  /// The start throws, and starts nothing: its refusal names the signal, the program that was not started, and
  /// `afterASignal: .startsAsCleanup`, which a start of the cleanup's is given. A start given no `afterASignal` is
  /// refused so.
  case isRefused
}

/// Throws once a signal has asked this process to end: for work that starts no program. Where another thread is still in
/// the handler of that signal, it holds until `SignalReport`'s `came` has returned and the signal was passed on to the
/// programs, and then throws. Called by that `came` itself it never returns. No start and no wait needs a call of this
/// before it: after the signal a start is refused by itself, unless it is the cleanup's, and the wait for a program that
/// was started before the signal throws.
public func refuseIfInterrupted() throws(Refused) {
  if aSignalWasPassedOn() { throw refusalOfTheSignal() }
}

/// With `words` for a start alone: those of the program it did not start, for a cleanup that prints the refusal to say
/// what it left undone.
func refusalOfTheSignal(toStart words: [String]? = nil) -> Refused {
  let signal = interruption.load(ordering: .sequentiallyConsistent)
  let notStarted =
    words.map {
      ": \(Running.firstWords(of: $0)) was not started, as no work is begun after a signal: where this start is the "
        + "cleanup's, give it afterASignal: .startsAsCleanup"
    } ?? ""
  return Refused(
    "ended by signal \(signal)\(notStarted)"
      + (theProcessesCouldNotBeReadAtTheSignal()
        ? "; what the programs had started in groups of their own may still run, as the system's processes could not be "
          + "read as the signal came (no file was left to open): look for it with ps -eo pid,ppid,pgid,args"
        : ""))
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

/// A program that this process had started and not given up as a signal came: one that ran, and was ended for it or was
/// being ended as it came, or one that had ended before, as `Running.howItEnded()` finds it, and was let go of, or its wait
/// threw, after the signal.
public struct EndedProgram: Sendable {
  /// As `Running.firstWords(of:)` gives them.
  public let words: String
  public let pid: Int32
  /// As it, or a process of its group, still ran `seconds` after it was let go of or its wait met the signal.
  public let isKilled: Bool
  /// A process of its group ran on `seconds` after it was killed.
  public let stillRuns: Bool
  public let seconds: Int
}

/// What a process says of a signal. The first two are called in the signal handler, which may have interrupted any
/// thread at any place: they call the system alone, and neither allocate nor take a lock.
@safe public struct SignalReport: Sendable {
  public typealias Came =
    @convention(c) (
      _ signal: Int32, _ isFirst: Bool, _ info: UnsafeMutablePointer<siginfo_t>?
    ) -> Void
  public typealias PassedOn = @convention(c) (_ signal: Int32, _ isFirst: Bool) -> Void

  fileprivate let came: Came
  fileprivate let passedOn: PassedOn
  fileprivate let ended: @Sendable (EndedProgram) -> Void

  /// - Parameters:
  ///   - came: before the signal is passed on to the programs that ran as it came, as passing it on may end the process
  ///     that sent it, one of the programs or of what they started: what is to be read of the sender is read here. A
  ///     program whose start was under way on another thread as the signal came may be sent it while this still runs, as
  ///     its start sends it the signal as soon as it is made. At the first signal every wait holds until this
  ///     returns, and so do `howItEnded()`, `refuseIfInterrupted()` and a start that comes to make its program meanwhile.
  ///   - passedOn: after the programs were sent it and, at a second signal, killed.
  ///   - ended: later, in no handler, for each program as `EndedProgram` says.
  public init(
    came: @escaping Came, passedOn: @escaping PassedOn,
    ended: @escaping @Sendable (EndedProgram) -> Void
  ) {
    unsafe self.came = unsafe came
    self.passedOn = passedOn
    self.ended = ended
  }
}

/// The address of the report, 0 for none: never freed, as the handler may be reading it.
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
/// taken though it ignores them. The signals are taken once, at the first start or the first call of this: what this
/// process sets for one of them later takes the place of that. Each program starts with every signal ignored when this
/// process began still ignored, and every other at its default, though this process ignores it.
///
/// The first signal is passed on to the programs that run, but to none that `Running.askToEnd()` asked to end before, and
/// each wait under way ends its program and throws. It ends this process no more than that: a start after the signal is
/// refused, unless its `afterASignal` says that it is the cleanup's, and work that starts no program asks
/// `refuseIfInterrupted()`. A second signal kills the programs and ends this process at once, with its cleanup undone;
/// what they started in groups of their own runs on, and so does a program that another thread is just starting, whose
/// number is not known yet. A SIGPIPE after the first signal does nothing: each line a cleanup writes after the reader is
/// gone raises one.
public func handleSignals() { _ = handlersInstalled }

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

private let handlersInstalled: Void = {
  // each made here, as making one in the handler would allocate or wait for the thread that makes it
  makeProgramSlots()
  makeRoomForTheProcessesAtTheSignal()
  _ = isInterrupted
  _ = interruptionIsPassedOn.load(ordering: .sequentiallyConsistent)
  _ = unsafe reportNow()
  var action = sigaction()
  let handler:
    @convention(c) (Int32, UnsafeMutablePointer<siginfo_t>?, UnsafeMutableRawPointer?) -> Void = {
      signal, info, _ in
      let errorBefore = errno
      defer { errno = errorBefore }
      let (isFirst, _) = interruption.compareExchange(
        expected: 0, desired: signal, ordering: .sequentiallyConsistent)
      // each line the cleanup says after its reader is gone raises one more, which asks for nothing new, and would end
      // the cleanup's own programs
      if !isFirst, signal == SIGPIPE { return }
      let report = unsafe reportNow()
      unsafe report?.pointee.came(signal, isFirst, info)
      if isFirst {
        // a program may end at once at the signal, and nothing names what it had started then
        readTheProcessesAtTheSignal()
        signalProgramsOnce(signal)
        interruptionIsPassedOn.store(true, ordering: .sequentiallyConsistent)
        unsafe report?.pointee.passedOn(signal, true)
        return
      }
      signalPrograms(signal)
      signalPrograms(SIGKILL)
      unsafe report?.pointee.passedOn(signal, false)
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
  var taken = signalsNotIgnoredWhenThisProcessBegan
  for signal in signalsThatEnd where unsafe sigismember(&taken, signal) == 1 {
    // ignoring SIGPIPE is how a process says that it reads the error of the write instead. One that ignores another of
    // the four does it most often to take the signal by another way, as a dispatch source; left alone, its programs,
    // which lead groups of their own, would outlive it
    if signal == SIGPIPE, signalIsIgnoredNow(SIGPIPE) == 1 { continue }
    unsafe sigaction(signal, &action, nil)
  }
}()
