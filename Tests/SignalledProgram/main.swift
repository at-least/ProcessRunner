import Foundation
import ProcessRunner
import SignalsAtTheStart
import Synchronization

/// What a process of its own does for a test, by the first word: each starts a program, which the second word names a
/// file to write for, and cleans up after. That word is a folder for `readmes-cleanup`, a signal's name for
/// `ignored-by-itself`, its number for `raises-a-signal-it-ignored-itself`, and what the names of two files begin with
/// for `during-a-start`, `during-a-start-of-the-cleanup`, `asked-to-end-during-another-start`, `let-go-during-another-start`,
/// `ended-after-what-it-started-during-another-start`, `starts-one-as-another-thread-takes-the-last-files`,
/// `starts-one-whose-score-cannot-be-written-back` and
/// `starts-a-script-of-no-interpreter-whose-first-pipe-has-no-other-end-left` (`.input` and `.output` follow it), for
/// `says-who-locks` (`.input`, `.output` and `.errors`) and for
/// `writes-into-files-and-ends-with-another-status-than-0` (`.output` and `.errors`). The third word of
/// `starts-a-script-of-no-interpreter-whose-first-pipe-has-no-other-end-left` is what the program has the first pipe as,
/// input or output. The second word of `names-a-path-that-is-read-in-the-folder-it-runs-in` is what the path is of, as
/// `nameAPathReadInThisFolder` names it. The third word of
/// `ignored-from-the-start`, `before-a-wait-for-one-that-ignores-the-signal`,
/// `before-a-wait-for-one-that-writes-its-signals`, `before-a-wait-as-the-terminal-is-closed`, `during-a-start`,
/// `during-a-start-of-the-cleanup`, `one-of-each-kind-runs-as-the-signal-comes` and
/// `ends-the-cleanups-program-that-ran-as-the-signal-came` is a signal's name, as INT, and so are the third and the
/// fourth of `twice` and of `twice-as-the-cleanups-program-runs`, the first signal and the second. The fourth of
/// `one-of-each-kind-runs-as-the-signal-comes` and of `ends-the-cleanups-program-that-ran-as-the-signal-came` is the
/// call that the place makes, as its `switch` names them. The third of
/// `lets-go-of-one-that-leaves-what-nobody-waits-for` is what the program does first in perl, as setpgrp(0, 0), or
/// empty. That of `ends-one-with-no-file-left-to-open` and of `refused-after-a-signal-with-still-no-file-left-to-open`
/// is the call that the place makes, as the `switch` of each names it. That of
/// `gives-what-one-printed-past-its-bound-that-has-ended`, of `gives-a-text-that-is-made-shorter-as-it-is-read`, of
/// `prints-with-few-files-left-to-open`, of `prints-after-a-signal-with-no-file-left-to-open` and of
/// `cannot-read-back-what-its-program-printed` is attempt, attemptInOneLog or answer.
/// The fourth of `prints-with-few-files-left-to-open` is how many files are left, and that of
/// `gives-what-one-printed-past-its-bound-that-has-ended` and of `cannot-read-back-what-its-program-printed` is the exit status of
/// its program. Of `cannot-read-back-what-its-program-printed` the fifth is a script in perl by which that writes
/// the path of the folder it prints into, to the second word with `.folder` after it; and the sixth is the file there that it
/// prints into, output or errors; and the seventh is for-writing or closed, as its function reads it. The third of
/// `attempts-one-that-sends-the-signal` is the script in perl of its program, which is given the second. The third of
/// `ends-one-after-what-it-started-with-no-file-left-to-open` is when no file is left, and that of
/// `ends-one-after-what-it-started-as-a-signal-comes` when the signal comes, as the `switch` of each names it.
/// The third of `ends-one-that-had-ended-with-no-file-left-to-open` is the call that ends it, and the fourth is by-itself,
/// by-itself-and-was-asked-then, once-it-was-asked or once-it-was-asked-with-files-left-to-open-then: how it had ended.
/// The third of `ends-one-of-which-a-process-cannot-be-ended` is which process that is and when, as its function reads it.
/// `says-its-peak-of-memory` takes no second word, and five after it, as `sayThePeakOfMemory` says.
/// `names-files-in-its-own-folder-for-a-program-in-another` takes no second word, and uses the folder it runs in.
/// `started-with-SIGCHLD-ignored`, `starts-env-with-its-own-variables`,
/// `starts-env-with-its-own-variables-after-a-change` (its variable CHANGE names that), `changes-a-variable-named-by-one-letter`,
/// `answers-with-a-letter-of-many-marks`, `reads-a-path-of-a-letter-of-many-marks`, `starts-one-in-the-folder-it-runs-in-by-its-path` and
/// `ends-one-where-proc-holds-no-process` take none too; with an empty folder as its second word, the last has that as the
/// root, where no /proc is.
/// `starts-one-whose-errors-go-to-the-output-as-that-of-this-process-is-closed` takes none too, or a file to write for:
/// it starts a script of no interpreter then, whose output goes to a file.
/// The third word of `starts-one-whose-score-cannot-be-written-back` is starts or is-refused: what becomes of its program.
/// That of `holds-back-the-end-of-the-program-of-another-place` is how that other ends it: let-go or
/// end-with-no-file-left-to-open.
/// Package.swift says why it is a process of its own. Its output and its errors are files, as each test starts it, so a
/// program that a place leaves running holds no pipe of `swift test` open.
let words = CommandLine.arguments.dropFirst()
let place = words.first ?? ""
let file = words.dropFirst().first ?? "/dev/null"

/// The seconds to end of a program that ends by itself once it is asked to, and those that a look for what a program has
/// done has: far more than a machine that is held takes for either, so that only a fault has the program killed or the look
/// find nothing. They have to stay below the 300 seconds that the programs run for (`sleep 300`, `runningFor300Seconds`), so
/// that one which a fault left alone is not taken for one that ended as it was asked, and below `boundOfAPlace` of
/// Tests/ProcessRunnerAcceptance/SignalTests.swift, twice the 120 that the tests have by this name too, so that a look which
/// finds nothing says so before the place is stopped.
let timeThatOnlyAFaultTakes: Duration = .seconds(120)

/// The looks of 10 milliseconds each that take that time. Made here, as the handler looks too.
let looksThatOnlyAFaultTakes = Int(timeThatOnlyAFaultTakes / .milliseconds(10))

/// Of a wait for a program that ends once a file is there. More than the look has that is made before that file is written,
/// so that the look says first what it did not find, and less than `boundOfAPlace`, so that the wait still says its end.
let boundOfAWaitBesideALook: Duration = .seconds(180)

/// By the system alone, as the report calls it in the signal handler.
private func write(_ text: StaticString) {
  #if canImport(Darwin)
    _ = unsafe Darwin.write(STDOUT_FILENO, text.utf8Start, text.utf8CodeUnitCount)
  #else
    _ = unsafe Glibc.write(STDOUT_FILENO, text.utf8Start, text.utf8CodeUnitCount)
  #endif
}

/// Whether the handler takes its time, for the main thread to go on while the programs are not asked to end yet.
let isHandledSlowly = [
  "ends-as-the-signal-comes", "refused-as-the-signal-comes",
  "refused-as-the-signal-comes-with-no-file-left-to-open",
  "asks-as-the-signal-comes-with-no-file-left-to-open",
  "asked-how-it-ended-as-the-signal-comes",
].contains(place)

/// Whether the handler goes on to ask the programs to end only once the program of the place is ready.
let isHandledOnceTheProgramIsReady = place == "cleanup-as-the-signal-comes"

/// Written by a program of the place once it takes its signals. Made here, as the handler may not allocate.
nonisolated(unsafe) let pathOfReady: UnsafeMutablePointer<CChar>? = unsafe strdup("\(file).ready")

/// In the signal handler, by the system alone: for `timeThatOnlyAFaultTakes` at the most.
func holdUntilTheProgramIsReady() {
  guard let path = unsafe pathOfReady else { return write("there is no path to look at\n") }
  for _ in 0..<looksThatOnlyAFaultTakes {
    if unsafe access(path, F_OK) == 0 { return }
    usleep(10_000)
  }
  write("the program was not ready as the handler had to go on\n")
}

#if os(Linux)
  /// Whether the handler, on another thread, takes the end of the place's program as the main thread holds for it.
  let isTheEndTakenInTheHandler = place == "waited-for-elsewhere-as-it-is-killed-first"

  /// Set once the main thread does nothing more before its call that holds for the handler: no pause of the place's own.
  let isMainThreadAtItsCall = Atomic<Bool>(false)

  /// What /proc says of a thread in clock_nanosleep, by which glibc's usleep pauses: the number of that call in
  /// <asm/unistd.h>, which Swift's Glibc leaves out, and a space. Both are made here, as the handler may not allocate.
  #if arch(x86_64)
    nonisolated(unsafe) let beginningOfAPause: UnsafeMutablePointer<CChar>? = unsafe strdup("230 ")
  #else
    nonisolated(unsafe) let beginningOfAPause: UnsafeMutablePointer<CChar>? = unsafe strdup("115 ")
  #endif
  /// Of the main thread, in whichever thread it is read.
  nonisolated(unsafe) let pathOfItsSystemCall: UnsafeMutablePointer<CChar>? =
    unsafe strdup("/proc/self/syscall")

  /// By the system alone. False too where that cannot be read.
  func isTheMainThreadInAPause() -> Bool {
    guard let path = unsafe pathOfItsSystemCall, let pause = unsafe beginningOfAPause else {
      return false
    }
    let file = unsafe open(path, O_RDONLY | O_CLOEXEC)
    if file == -1 { return false }
    defer { close(file) }
    var beginning: UInt32 = 0
    return unsafe read(file, &beginning, 4) == 4 && memcmp(&beginning, pause, 4) == 0
  }

  /// In the signal handler, by the system alone. The library holds for the handler by one short pause after another, and
  /// goes on only once the programs were asked to end, which is after this returns: a main thread that is seen in a pause
  /// is in that hold.
  func takeTheEndOnceTheMainThreadHolds() {
    for _ in 0..<looksThatOnlyAFaultTakes {
      if isMainThreadAtItsCall.load(ordering: .sequentiallyConsistent), isTheMainThreadInAPause() {
        if waitpid(-1, nil, 0) <= 0 { write("there was no end to take\n") }
        return
      }
      usleep(10_000)
    }
    write("the main thread did not hold for the handler\n")
  }
#endif

if place != "with-no-report" {
  unsafe setSignalReport(
    SignalReport(
      came: { _, isFirst, _ in
        write(isFirst ? "came first\n" : "came again\n")
        if isHandledSlowly { usleep(500_000) }
        if isHandledOnceTheProgramIsReady { holdUntilTheProgramIsReady() }
        #if os(Linux)
          if isTheEndTakenInTheHandler { takeTheEndOnceTheMainThreadHolds() }
        #endif
        if place == "asked-how-it-ended-as-the-signal-comes" { write("came is over\n") }
      },
      programsSignaled: { _, isFirst in
        write(isFirst ? "programs signaled first\n" : "programs signaled again\n")
      },
      ended: {
        let (end, mayStillRun) = (
          $0.end.map { "\($0)" } ?? "an end not known", $0.mayStillRun.map { "\($0)" } ?? "nothing"
        )
        print("ended \($0.words) with \(end), killed \($0.isKilled), may still run: \(mayStillRun)")
        if place.hasPrefix("ignored") { print("its time to end was \($0.timeToEnd)") }
        startInTheEndedOfTheReport()
      }))
}

/// What the report of `gives-a-second-report` was told: who sent the signal, and which program ended for it.
let senderOfTheSignal = Atomic<Int32>(0)
let programThatEnded = Atomic<Int32>(0)

func giveASecondReport() {
  unsafe setSignalReport(
    SignalReport(
      came: { _, _, info in
        #if canImport(Darwin)
          let sender = unsafe info?.pointee.si_pid
        #else
          let sender = unsafe info?.pointee._sifields._kill.si_pid
        #endif
        senderOfTheSignal.store(sender ?? -1, ordering: .sequentiallyConsistent)
        write("came to the second\n")
      },
      programsSignaled: { _, _ in write("programs signaled to the second\n") },
      ended: {
        programThatEnded.store($0.pid, ordering: .sequentiallyConsistent)
        print("ended to the second")
      }))
}

/// For a shell, to run for some 300 seconds and end with 5, so that one left running ends. In short turns, as a shell does
/// what it traps for a signal only between two programs.
let runningFor300Seconds =
  "i=0; while [ $i -lt 6000 ]; do sleep 0.05; i=$((i + 1)); done; exit 5"

/// Its trap says that the signal reached it.
let trapping = """
  trap 'echo forwarded > "$1"; exit 1' INT
  : > "$1.ready"
  [ "$2" = asks ] && kill -INT $PPID
  \(runningFor300Seconds)
  """

/// Takes a signal as a program that uses this library does: it cleans up at the first and ends at once at a second.
let cleaningUp = """
  trap 'trap - INT TERM; [ "$2" = asks ] && kill -INT $PPID; sleep 0.3; echo cleaned > "$1"; exit 0' INT TERM
  : > "$1.ready"
  \(runningFor300Seconds)
  """

/// Ignores the signal of its second word, as one started by nohup does a SIGHUP and one that reads the error of its
/// writes a SIGPIPE, and cleans up at SIGTERM.
let ignoringTheSignalAndCleaningUpAtSIGTERM = """
  trap '' "$2"
  trap 'echo cleaned > "$1"; exit 0' TERM
  : > "$1.ready"
  \(runningFor300Seconds)
  """

/// Cleans up at a signal, and is done with that only once it finds the file that says so.
let cleaningUpOnceAFileIsThere = """
  trap 'i=0; while [ ! -e "$1.may-end" ]; do [ $i -lt 6000 ] || exit 5; sleep 0.05; i=$((i + 1)); done
    echo cleaned > "$1"; exit 0' INT TERM
  : > "$1.ready"
  \(runningFor300Seconds)
  """

/// Writes each signal it is sent and goes on, so that a second one is seen, and so that a file never made says that none
/// was sent. It ends with 4 once it finds the file that `letItEnd` makes, and with 5 after 300 seconds without it, so that
/// one left running ends. In perl, as a shell that waits for a program takes a SIGINT by how that one ended.
let writingItsSignals = #"""
  for my $name ("INT", "TERM", "HUP", "PIPE") {
    $SIG{$name} = sub { open(F, ">>$ARGV[0]"); print F "$name\n"; close F };
  }
  my $end = time + 300;
  open(F, ">$ARGV[0].ready"); close F;
  until (-e "$ARGV[0].may-end") {
    exit 5 if time > $end;
    select(undef, undef, undef, 0.05);
  }
  exit 4;
  """#

/// Runs the program of its first word, in perl, on the file of its second, in a group of its own, and ends with 4 once that
/// has ended. It writes each signal that it is sent itself beside that file.
let startingAnotherGroup = #"""
  my ($program, $file) = @ARGV;
  for my $name ("INT", "TERM", "HUP", "PIPE") {
    $SIG{$name} = sub { open(F, ">>$file.itself"); print F "$name\n"; close F };
  }
  defined(my $child = fork) or exit 5;
  if ($child == 0) { setpgrp(0, 0); exec("perl", "-e", $program, $file) or exit 5 }
  # a signal cuts the wait short
  until (waitpid($child, 0) == $child) { exit 5 if $!{ECHILD} }
  exit 4;
  """#

/// Runs the program of its first word, in perl, on the file of its second, in the group of this one, which ends at any signal.
let startingOneInItsGroup = #"""
  my ($program, $file) = @ARGV;
  defined(my $child = fork) or exit 5;
  if ($child == 0) {
    # before it says that it is ready
    open(F, ">$file.pid"); print F $$; close F;
    exec("perl", "-e", $program, $file) or exit 5;
  }
  sleep 300;
  """#

/// Lets a program that writes its signals end once it has written what it was sent, so that nothing hangs on how long that
/// takes.
func letItEndOnceItsFileHoldsText() {
  Thread {
    do {
      try untilItsFileHoldsText()
      try letItEnd()
    } catch {
      print("it was sent nothing: \(error)")
      // so that the place ends by itself, with this printed, before the test stops it
      do { try letItEnd() } catch { print("it is not let end: \(error)") }
    }
  }.start()
}

func letItEnd() throws { try Data().write(to: URL(fileURLWithPath: "\(file).may-end")) }

/// Asked by a program of the cleanup's, as a signal has come by then.
func isRunning(_ pid: Int32) throws -> Bool {
  let state = try attempt(
    ["ps", "-o", "stat=", "-p", "\(pid)"], stoppingAfter: timeThatOnlyAFaultTakes,
    atASignal: .runsAsCleanup
  )
  .output
  return !state.isEmpty && !state.hasPrefix("Z")
}

/// It ends with 0 once it finds the file that `letItEnd` makes, so a signal raised before that comes while it runs, and with
/// 5 after some 300 seconds without it, so that one left running ends.
let runningUntilItIsLetEnd = [
  "sh", "-c",
  #"i=0; while [ ! -e "$1.may-end" ]; do [ $i -lt 6000 ] || exit 5; sleep 0.05; i=$((i + 1)); done"#,
  "sh", file,
]

/// Its file is there once it ran.
let writing = ["sh", "-c", #"echo ran > "$1""#, "sh", file]

/// For the two places that start a program there: on the thread of the wait that ended the first.
func startInTheEndedOfTheReport() {
  do {
    switch place {
    case "starts-in-the-ended-of-its-report":
      try run(writing, output: .ofThisProcess, errors: .ofThisProcess)
    case "starts-in-the-ended-of-its-report-as-cleanup":
      try run(
        writing, output: .ofThisProcess, errors: .ofThisProcess,
        stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
    default: return
    }
    print("ended started its program")
  } catch {
    print("ended was refused: \(error)")
  }
}

/// Its exit status is the word after these, or 0.
let writingToBothOutputs = [
  "sh", "-c", "echo the program\\'s output; echo the program\\'s error >&2; exit ${1:-0}", "sh",
]

#if canImport(Darwin)
  let filesALimitIsOf = RLIMIT_NOFILE
#else
  let filesALimitIsOf = __rlimit_resource_t(RLIMIT_NOFILE.rawValue)
#endif

/// Holds until the program has written the file, and refuses after `timeThatOnlyAFaultTakes`.
func waitForTheFile(_ path: String, _ isWritten: () throws -> Bool) throws {
  let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
  while try !isWritten() {
    if ContinuousClock.now > limit {
      throw Refused(
        "\(path) is not written after \(timeThatOnlyAFaultTakes): look at the program of \(place)"
      )
    }
    usleep(10_000)
  }
}

func untilReady() throws {
  let ready = "\(file).ready"
  try waitForTheFile(ready) { FileManager.default.fileExists(atPath: ready) }
}

/// The file is there before what is written into it is.
func untilItsFileHoldsText() throws {
  try waitForTheFile(file) {
    (try? String(contentsOfFile: file, encoding: .utf8))?.isEmpty == false
  }
}

/// For each place that needs SIGINT, raised here or sent by the program it starts: where it is not taken, the place would
/// wait for it, as `group` until the test stops it, or end with nothing said of a signal that never came.
func refuseWhereSIGINTIsNotTaken() throws { try refuseWhereIsNotTaken(SIGINT, named: "SIGINT") }

func refuseWhereIsNotTaken(_ signal: Int32, named name: String) throws {
  guard signalWasIgnoredWhenTheProcessBegan(signal) == 0 else {
    throw Refused(
      "\(name) was ignored as this process began, so the library does not take it. nohup leaves SIGHUP (\(SIGHUP)) so, and "
        + "a shell without job control SIGINT (\(SIGINT)) for what it starts by &: start the tests in the foreground, and "
        + "not by nohup. systemd leaves SIGPIPE (\(SIGPIPE)) so for a service: write IgnoreSIGPIPE=no in its unit. "
        + "Otherwise what started this process ignored it: look there."
    )
  }
}

/// On the thread that calls it, which goes on once the signal is handled.
func raiseSIGINT() throws {
  try refuseWhereSIGINTIsNotTaken()
  raise(SIGINT)
}

func signalOfTheThirdWord() throws -> (number: Int32, name: String) {
  try signalNamed(by: words.dropFirst(2).first, "third")
}

/// Refused where it is one that the library does not take here, as `refuseWhereIsNotTaken` says.
func signalNamed(by word: String?, _ which: String) throws -> (number: Int32, name: String) {
  let name = word ?? ""
  let signals = ["INT": SIGINT, "TERM": SIGTERM, "HUP": SIGHUP, "PIPE": SIGPIPE]
  guard let number = signals[name] else {
    throw Refused(
      "the \(which) word of \(place) is \(name): give one of \(signals.keys.sorted().joined(separator: ", "))"
    )
  }
  try refuseWhereIsNotTaken(number, named: "SIG\(name)")
  return (number, name)
}

func fourthWord() throws -> String {
  guard let word = words.dropFirst(3).first else { throw Refused("\(place) takes a fourth word") }
  return word
}

/// Raises the signal once `isTime` says so, on a thread of its own, which alone takes it: the main thread, that starts
/// and waits for the program, goes on while it is handled.
func interruptOnAThreadOfItsOwn(
  by signal: (number: Int32, name: String) = (SIGINT, "INT"),
  when isTime: @escaping @Sendable () -> Bool = { true },
  then after: @escaping @Sendable () -> Void = {}
) throws {
  try refuseWhereIsNotTaken(signal.number, named: "SIG\(signal.name)")
  let number = signal.number
  var raised = sigset_t()
  unsafe sigemptyset(&raised)
  unsafe sigaddset(&raised, number)
  unsafe pthread_sigmask(SIG_BLOCK, &raised, nil)
  Thread {
    var raised = sigset_t()
    unsafe sigemptyset(&raised)
    unsafe sigaddset(&raised, number)
    unsafe pthread_sigmask(SIG_UNBLOCK, &raised, nil)
    while !isTime() { usleep(1_000) }
    raise(number)
    after()
  }.start()
}

func pipesOfAStart() throws -> (input: String, output: String) {
  let (input, output) = ("\(file).input", "\(file).output")
  for pipe in [input, output] {
    guard unsafe mkfifo(pipe, 0o600) == 0 else { throw Refused("cannot make \(pipe)") }
  }
  return (input, output)
}

/// Opens the other end of the pipe that holds a start, its program's output, once `isTime` is signalled, or after
/// `timeThatOnlyAFaultTakes` where it is not: as long as a program is held in its start it holds every ps of a Mac.
/// `say` is told which before the start goes on.
func letAStartGoOn(
  ofTheOutput output: String, once isTime: DispatchSemaphore,
  _ say: @escaping @Sendable (_ isInTime: Bool) -> Void
) {
  Thread {
    say(
      isTime.wait(timeout: .now() + .seconds(Int(timeThatOnlyAFaultTakes / .seconds(1))))
        == .success)
    _ = unsafe open(output, O_RDONLY)
  }.start()
}

/// Begins the start of another program on a thread of its own, and returns once that is under way. It goes on as
/// `letAStartGoOn` says, once `programEnded` is signalled. `otherEnded` is once the other program has ended.
func holdAnotherStartUntilTheProgramHasEnded() throws -> (
  otherEnded: DispatchSemaphore, programEnded: DispatchSemaphore
) {
  let (input, output) = try pipesOfAStart()
  let otherEnded = DispatchSemaphore(value: 0)
  Thread {
    do {
      _ = try Running(["true"], input: input, output: .file(output), errors: .ofThisProcess).wait(
        stoppingAfter: programTimeBound)
    } catch {
      print("the other start: \(error)")
    }
    otherEnded.signal()
  }.start()
  while unsafe open(input, O_WRONLY | O_NONBLOCK) == -1 { usleep(1_000) }
  let programEnded = DispatchSemaphore(value: 0)
  letAStartGoOn(ofTheOutput: output, once: programEnded) { isInTime in
    print(isInTime ? "it ended during the other start" : "the other start had to end first")
  }
  return (otherEnded, programEnded)
}

/// The files of a program whose start a signal comes during: the system opens a program's files as it starts it, and a
/// pipe with a name once its other end is opened too, so the start is under way once the input opens, and until the
/// output is.
func signalDuringTheStartOfAProgramOfTheseFiles() throws -> (input: String, output: String) {
  let signal = try signalOfTheThirdWord()
  let (input, output) = try pipesOfAStart()
  try handleSignals()
  let isHandled = DispatchSemaphore(value: 0)
  try interruptOnAThreadOfItsOwn(
    by: signal,
    when: { unsafe open(input, O_WRONLY | O_NONBLOCK) != -1 },
    then: { isHandled.signal() })
  letAStartGoOn(ofTheOutput: output, once: isHandled) { isInTime in
    if !isInTime { print("the signal was not handled before the start had to go on") }
  }
  return (input, output)
}

/// Waits for a program whose start the signal came during, and says which signal ended it before the library's wait asks
/// it to end, where nothing had: so it says what its start sent it.
func sayWhatEndedThenWait(for program: consuming Running) throws {
  let pid = program.pid
  var end = unsafe siginfo_t()
  // it is read and left, so that the library's wait takes the child and gives up a program that its start asked
  guard unsafe waitid(P_PID, id_t(pid), &end, WEXITED | WNOWAIT) == 0 else {
    throw Refused("cannot wait for \(pid): \(errno)")
  }
  #if canImport(Darwin)
    let number = unsafe end.si_status
  #else
    let number = unsafe end._sifields._sigchld.si_status
  #endif
  if unsafe end.si_code == CLD_EXITED {
    print("the start's program ended by itself with exit status \(number)")
  } else {
    print("the start's program was ended by signal \(number)")
  }
  _ = try program.wait(stoppingAfter: programTimeBound)
}

/// None but `left`, for a call that opens files of its own before its program is started. Gives what lets files be opened again.
func leaveNoFileToOpen(but left: Int = 0) -> () -> Void {
  var files = rlimit()
  unsafe getrlimit(filesALimitIsOf, &files)
  let before = files.rlim_cur
  // the numbers a start names, its three files and the first it closes: under a limit below them it is refused as it is
  // prepared, before it looks for a signal, so they are allowed and each is taken
  files.rlim_cur = 4 + rlim_t(left)
  unsafe setrlimit(filesALimitIsOf, &files)
  var taken: [Int32] = []
  while case let descriptor = unsafe open("/dev/null", O_RDONLY), descriptor != -1 {
    taken.append(descriptor)
  }
  for _ in 0..<left { if let descriptor = taken.popLast() { close(descriptor) } }
  return { [taken] in
    for descriptor in taken { close(descriptor) }
    files.rlim_cur = before
    unsafe setrlimit(filesALimitIsOf, &files)
  }
}

func withNoFileLeftToOpen(but left: Int = 0, _ work: () throws -> Void) rethrows {
  let letFilesBeOpened = leaveNoFileToOpen(but: left)
  // the cleanup's program opens files again
  defer { letFilesBeOpened() }
  try work()
}

/// Of this process, as the call of the third word gives or refuses what its program printed: as many MiB to its output as the
/// fourth word says and to its errors as the fifth does, in lines and by turns, before it ends with the status of the sixth. The
/// seventh is the byte that its lines are of, in hexadecimal.
func sayThePeakOfMemory() throws {
  let more = Array(words.dropFirst(2))
  guard more.count == 5 else {
    throw Refused(
      "\(place) takes a call, two numbers of MiB, a status and a byte from the third word on")
  }
  let itsWords =
    [
      "perl", "-e",
      #"$_ = (chr(hex $ARGV[3]) x 1023 . "\n") x 1024; "#
        + #"for my $i (1 .. $ARGV[0] + $ARGV[1]) { print if $i <= $ARGV[0]; print STDERR if $i <= $ARGV[1] } exit $ARGV[2]"#,
    ] + more[1...]
  do {
    let given = try textsThatTheCallOfTheThirdWordGives(of: itsWords)
    print("it gave \(given.map(\.utf8.count)) bytes")
  } catch { print("refused: \(error)") }
  print("the peak of its memory was \(try peakOfMemory()) KiB")
}

/// In KiB, of all this process has held in memory since it began.
private func peakOfMemory() throws -> Int {
  #if os(Linux)
    // not by getrusage, which has the peak of the process that started this one too, as that is kept over an exec
    let status = try String(contentsOfFile: "/proc/self/status", encoding: .utf8)
    guard let peak = status.firstMatch(of: /VmHWM:\s+([0-9]+) kB/).flatMap({ Int($0.output.1) })
    else { throw Refused("/proc/self/status has no VmHWM: \(status)") }
    return peak
  #else
    var used = rusage()
    guard unsafe getrusage(RUSAGE_SELF, &used) == 0 else {
      throw Refused("getrusage gives nothing: \(errno)")
    }
    // in bytes on macOS
    return used.ru_maxrss / 1024
  #endif
}

/// By the call of the third word, of a program that prints to the file of the sixth, output or errors, and ends with the status of
/// the fourth. Once the program has printed, the descriptor that the library has of that file is one that may not be read: by the
/// seventh word it is open for-writing alone, or closed.
func readBackByADescriptorThatIsNotOpenForThat() throws {
  let more = Array(words.dropFirst(4))
  guard more.count == 3 else { throw Refused("\(place) takes a fifth, a sixth and a seventh word") }
  let (writingThePathOfItsFolder, printedInto) = (more[0], more[1])
  let itsWords = [
    "sh", "-c",
    #"perl -e "$3" "$1.folder" || exit 6; "#
      + #"echo printed >&2; : > "$1.ready"; i=0; while [ ! -e "$1.may-end" ]; do [ $i -lt 6000 ] || exit 5; sleep 0.05; "#
      + #"i=$((i + 1)); done; exit "$2""#, "sh", file, try fourthWord(), writingThePathOfItsFolder,
  ]
  print("its words are \(Running.firstWords(of: itsWords))")
  Thread {
    do {
      try untilReady()
      let folder = try String(contentsOfFile: "\(file).folder", encoding: .utf8)
      let itsDescriptor = try descriptorOfThisProcess(of: "\(folder)/\(printedInto)")
      // by its new name, so that no file is opened by the number that is free from then on
      try Data().write(to: URL(fileURLWithPath: "\(file).lets-it-end"))
      if more[2] == "closed" {
        close(itsDescriptor)
      } else {
        let another = unsafe open("\(folder)/\(printedInto)", O_WRONLY)
        dup2(another, itsDescriptor)
        close(another)
      }
      unsafe rename("\(file).lets-it-end", "\(file).may-end")
    } catch { print("the descriptor is read: \(error)") }
  }.start()
  try sayWhatTheCallOfTheThirdWordGives(of: itsWords)
}

private func descriptorOfThisProcess(of path: String) throws -> Int32 {
  var file = stat()
  guard unsafe stat(path, &file) == 0 else { throw Refused("\(path) is not there: \(errno)") }
  let its = (0..<Int32(256)).first { descriptor in
    var found = stat()
    return unsafe fstat(descriptor, &found) == 0 && found.st_dev == file.st_dev
      && found.st_ino == file.st_ino
  }
  guard let its else { throw Refused("no descriptor of this process is one of \(path)") }
  return its
}

func sayWhatTheCallOfTheThirdWordGives(
  of itsWords: [String], outputUpTo bytes: Int = programOutputBound
) throws {
  do {
    print("it gave \(try textsThatTheCallOfTheThirdWordGives(of: itsWords, outputUpTo: bytes))")
  } catch let refused as Refused {
    print("the end of its refusal: \(refused.end.map { "\($0)" } ?? "none")")
    throw refused
  }
}

/// It has ended by itself, with the status of the fourth word, by the time that this process first looks at how much it has
/// printed, which is 3000 bytes of the 2000 that it may: it holds this process before it prints (SIGSTOP), and leaves a process
/// that lets it go on once the program has ended.
func sayWhatIsGivenOfOnePastItsBoundThatHasEnded() throws {
  let script = #"""
    my ($own, $itself) = (getppid, $$);
    sub holds { for (1 .. 6000) { return if `ps -o stat= -p $_[0]` =~ $_[1]; select undef, undef, undef, 0.01 } }
    unless (fork) { holds($itself, qr/Z/); kill CONT => $own; exit 0 }
    kill STOP => $own; holds($own, qr/T/);
    syswrite STDOUT, "x" x 3000;
    exit $ARGV[0];
    """#
  try sayWhatTheCallOfTheThirdWordGives(
    of: ["perl", "-e", script, try fourthWord()], outputUpTo: 2000)
}

private func textsThatTheCallOfTheThirdWordGives(
  of itsWords: [String], outputUpTo bytes: Int = programOutputBound
) throws -> [String] {
  switch words.dropFirst(2).first ?? "" {
  case "attempt":
    let (_, output, errors) = try attempt(itsWords, outputUpTo: bytes)
    return [output, errors]
  case "attemptInOneLog": return [try attemptInOneLog(itsWords, outputUpTo: bytes).log]
  case "answer": return [try answer(itsWords, outputUpTo: bytes)]
  case let other:
    throw Refused(
      "the third word of \(place) is \(other): give attempt, attemptInOneLog or answer")
  }
}

#if os(Linux)
  /// Its program prints 60 MiB and leaves a process, which makes the file shorter once the call has read some of it: it holds this
  /// process at short intervals (SIGSTOP), and reads in /proc how much that has read by then. It writes to the second word
  /// whether it came to that before all was read.
  func giveATextThatIsMadeShorterAsItIsRead() throws {
    let script = #"""
      my ($own, $size) = (getppid, 60 << 20);
      sub say_it { open(my $f, ">", "$ARGV[0].part"); print $f $_[0]; close $f; rename "$ARGV[0].part", $ARGV[0] }
      sub too_late { say_it("too late"); exit 0 }
      sub of_it { open(my $f, "<", "/proc/$own/$_[0]") or too_late(); join "", <$f> }
      sub read_by_it { of_it("io") =~ /^rchar: (\d+)/m or too_late(); $1 }
      syswrite STDOUT, "x" x (1 << 20) for 1 .. 60;
      my $before = read_by_it();
      exit 0 if fork;
      for (1 .. 100000) {
        kill STOP => $own;
        1 until of_it("stat") =~ /\) ([TZ]) /;
        too_late() if $1 eq "Z";
        my $read = read_by_it() - $before;
        if ($read > 1 << 20) {
          truncate STDOUT, 5 if $read < $size;
          say_it($read < $size ? "in time" : "too late");
          kill CONT => $own;
          exit 0;
        }
        kill CONT => $own;
        select undef, undef, undef, 0.001;
      }
      """#
    let given = try textsThatTheCallOfTheThirdWordGives(of: ["perl", "-e", script, file])
    print("it gave \(given.map(\.utf8.count)) bytes")
  }
#endif

/// The work begins while the programs are not asked to end yet, where the signal is handled slowly, and no file is left to
/// open until it is handled, however soon the work ends.
func asASignalComesWithNoFileLeftToOpen(_ work: () throws -> Void) throws {
  try handleSignals()
  try withNoFileLeftToOpen {
    let handlerReturned = DispatchSemaphore(value: 0)
    try interruptOnAThreadOfItsOwn(then: { handlerReturned.signal() })
    defer { handlerReturned.wait() }
    while interruptingSignal == nil { usleep(1_000) }
    try work()
  }
}

#if os(Linux)
  /// A process whose parent has ended is this one's from then on, which waits for the programs it starts alone. It is made so
  /// by prctl.
  func takeWhatLosesItsParentAsTheFirstProcessOfAContainerDoes() throws {
    let prctl = try ofTheCLibrary("prctl", as: Prctl.self)
    // <linux/prctl.h>, which Swift's Glibc leaves out
    let setChildSubreaper: Int32 = 36
    guard prctl(setChildSubreaper, 1, 0, 0, 0) == 0 else {
      throw Refused("this process cannot be made the parent of what loses its own: \(errno)")
    }
  }
#endif

#if os(Linux)
  /// Swift does not take either from the C library, as each is of as many arguments as its caller gives.
  func ofTheCLibrary<Function>(_ name: String, as type: Function.Type) throws -> Function {
    guard let found = unsafe dlsym(dlopen(nil, RTLD_NOW), name) else {
      throw Refused("the C library names no \(name)")
    }
    return unsafe unsafeBitCast(found, to: type)
  }

  typealias Ptrace = @convention(c) (Int, pid_t, Int, Int) -> Int
  typealias Prctl = @convention(c) (Int32, UInt, UInt, UInt, UInt) -> Int32

  /// Holds the process at its end, where a kill has it go to and no further: it is there and is no zombie, as one that waits for a
  /// disk that does not answer. By a thread of its own, as the system knows who traces by the thread. Gives what lets it end.
  func holdAtItsEnd(_ process: pid_t) throws -> () -> Void {
    let ptrace = try ofTheCLibrary("ptrace", as: Ptrace.self)
    // <linux/ptrace.h>, which Swift's Glibc leaves out
    let (seize, goOn, stopAtTheEnd) = (0x4206, 7, 0x40)
    let (isSeized, mayEnd, hasEnded) = (
      DispatchSemaphore(value: 0), DispatchSemaphore(value: 0), DispatchSemaphore(value: 0)
    )
    Thread {
      if ptrace(seize, process, 0, stopAtTheEnd) != 0 {
        print("it cannot be traced: \(errno): /proc/sys/kernel/yama/ptrace_scope has to be below 2")
      }
      isSeized.signal()
      mayEnd.wait()
      _ = ptrace(goOn, process, 0, 0)
      waitpid(process, nil, 0)
      hasEnded.signal()
    }.start()
    isSeized.wait()
    return {
      mayEnd.signal()
      hasEnded.wait()
    }
  }

  /// The system refuses this thread each signal to the group from now on, as it does where another user's processes are all that it
  /// holds: no test has the right to start one as another user. By a filter of the system calls, for kill with that first argument.
  func refuseThisThreadEachSignal(toTheGroup group: pid_t) throws {
    let prctl = try ofTheCLibrary("prctl", as: Prctl.self)
    // <linux/prctl.h>, <linux/seccomp.h>, <linux/bpf_common.h> and <asm/unistd.h>, which Swift's Glibc leaves out
    let (setNoNewRights, setFilter, byAFilter): (Int32, Int32, UInt) = (38, 22, 2)
    let (load, returned, jumpWhereEqual): (UInt64, UInt64, UInt64) = (0x20, 0x06, 0x15)
    #if arch(x86_64)
      let numberOfKill: UInt64 = 62
    #else
      let numberOfKill: UInt64 = 129
    #endif
    func step(_ code: UInt64, _ value: UInt64, orSkip skipped: UInt64 = 0) -> UInt64 {
      code | skipped << 24 | value << 32
    }
    let steps = [
      step(load, 0), step(jumpWhereEqual, numberOfKill, orSkip: 3),
      step(load, 16), step(jumpWhereEqual, UInt64(UInt32(bitPattern: -group)), orSkip: 1),
      step(returned, 0x0005_0000 | UInt64(EPERM)), step(returned, 0x7fff_0000),
    ]
    let isSet = steps.withUnsafeBufferPointer { steps in
      // the number of the steps, and where they are
      let filter: [UInt] = [UInt(steps.count), UInt(bitPattern: steps.baseAddress)]
      return filter.withUnsafeBufferPointer { filter in
        prctl(setNoNewRights, 1, 0, 0, 0) == 0
          && prctl(setFilter, byAFilter, UInt(bitPattern: filter.baseAddress), 0, 0) == 0
      }
    }
    if !isSet { throw Refused("no filter of the system calls can be set: \(errno)") }
  }

  /// One process of the program cannot be ended, in the program's own group or in another, as the third word says.
  func endOneOfWhichAProcessCannotBeEnded() throws {
    let which = words.dropFirst(2).first ?? ""
    let isInAnotherGroup = which.hasPrefix("another-group")
    let child =
      (isInAnotherGroup ? "setpgrp(0, 0); " : "")
      + #"open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]); exec("sleep", "300")"#
    let itsEnd =
      which == "of-one-that-had-ended"
      ? #"while [ ! -e "$2" ]; do sleep 0.05; done; exit 4"# : "wait"
    let program = try Running(
      ["sh", "-c", #"perl -e "$1" "$2" & "# + itsEnd, "sh", child, file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: isInAnotherGroup ? .seconds(1) : .zero)
    try untilItsFileHoldsText()
    guard let process = pid_t(try String(contentsOfFile: file, encoding: .utf8)) else {
      throw Refused("\(file) holds no number of a process")
    }
    print("the program is \(program.pid) and the process \(process)")
    var letItEnd: () -> Void = { kill(process, SIGKILL) }
    if which == "another-group-of-another-user" {
      try refuseThisThreadEachSignal(toTheGroup: process)
    } else {
      letItEnd = try holdAtItsEnd(process)
    }
    defer { letItEnd() }
    if which == "after-a-signal" { try raiseSIGINT() }
    if which == "of-one-that-had-ended" { try holdUntilItHasEnded(program.pid) }
    do {
      let end =
        which == "of-one-that-had-ended"
        ? try program.end() : try program.wait(stoppingAfter: .milliseconds(100))
      if case .stoppedByThisProcess(let stop) = end { sayTheGroups(of: stop.mayStillRun) }
      print("it ended with \(end)")
    } catch let refused as Refused {
      sayTheGroups(of: refused.mayStillRun)
      sayTheEnd(of: refused)
      throw refused
    }
  }

  func sayTheGroups(of mayStillRun: MayStillRun?) {
    let groups = (mayStillRun?.groups ?? []).map {
      "\($0.number)\($0.isOfAnotherUser ? " of another user" : "")"
    }
    print(
      "its groups are \(groups.joined(separator: ", ")), and more is known not to be: \(mayStillRun?.notKnown == nil)"
    )
  }

  /// Holds back the end of a program that `goOnPastAKilledProgramThatIsNotOver` kills: Linux gives the end of a process that
  /// is traced to who traces it, and to its parent only after that. So it is as one that takes long to be over.
  func holdBackTheEndOfTheProgramOfAnotherPlace() throws {
    guard let call = words.dropFirst(2).first else {
      throw Refused("\(place) takes a third word: let-go or end-with-no-file-left-to-open")
    }
    let ptrace = try ofTheCLibrary("ptrace", as: Ptrace.self)
    let other = try Running(
      [CommandLine.arguments[0], "goes-on-past-a-killed-program-that-is-not-over", file, call],
      output: .ofThisProcess, errors: .ofThisProcess)
    try untilItsFileHoldsText()
    guard let program = pid_t(try String(contentsOfFile: file, encoding: .utf8)) else {
      throw Refused("\(file) holds no number of a program")
    }
    // <linux/ptrace.h>, which Swift's Glibc leaves out. A process may seize what it has started, and what that started
    let seize = 0x4206
    guard ptrace(seize, program, 0, 0) == 0 else {
      throw Refused(
        "the program cannot be traced: \(errno): /proc/sys/kernel/yama/ptrace_scope has to be below 2"
      )
    }
    try letItEnd()
    try waitForTheFile("\(file).let-go") {
      FileManager.default.fileExists(atPath: "\(file).let-go")
    }
    guard waitpid(program, nil, 0) == program else {
      throw Refused("cannot wait for the program that is traced: \(errno)")
    }
    try Data().write(to: URL(fileURLWithPath: "\(file).is-over"))
    print("the other place ended with \(try other.wait(stoppingAfter: timeThatOnlyAFaultTakes))")
  }

  let scoreOfThisProcess = URL(fileURLWithPath: "/proc/self/oom_score_adj")

  /// Starts a program with this process's score at 500, and has `meanwhile` done on another thread once the start has raised it
  /// and has opened the program's input. The start goes on once that thread opens the output, whose path it is given. What
  /// `meanwhile` gives is done once the start is over. The score as it is then is printed, and of a start that is refused
  /// whether its program is no child of this process any more.
  func startOneOfTheseWords(
    _ itsWords: [String],
    and meanwhile: @escaping @Sendable (_ output: String) throws -> () -> Void
  ) throws {
    try Data("500".utf8).write(to: scoreOfThisProcess)
    let (input, output) = try pipesOfAStart()
    let (isOver, isDone) = (DispatchSemaphore(value: 0), DispatchSemaphore(value: 0))
    Thread {
      while unsafe open(input, O_WRONLY | O_NONBLOCK) == -1 { usleep(1_000) }
      do {
        let after = try meanwhile(output)
        isOver.wait()
        after()
      } catch {
        print("meanwhile: \(error)")
        _ = unsafe open(output, O_RDONLY)
      }
      isDone.signal()
    }.start()
    defer {
      isDone.wait()
      let score = (try? String(contentsOf: scoreOfThisProcess, encoding: .utf8)) ?? "not read"
      print("the score is \(score.split(separator: "\n").joined())")
    }
    do {
      defer { isOver.signal() }
      let program = try Running(
        itsWords, input: input, output: .file(output), errors: .ofThisProcess)
      // one that a fault leaves running is stopped at once
      let isToEndItself = itsWords == ["true"]
      print(
        "the program ended with \(isToEndItself ? try program.wait(stoppingAfter: timeThatOnlyAFaultTakes) : try program.end())"
      )
    } catch {
      print("no child is left: \(waitpid(-1, nil, WNOHANG) == -1 && errno == ECHILD)")
      print("its number is \(getpid())")
      throw error
    }
  }

  /// The one by which a start writes the score back, for as long as it is under way.
  func descriptorOfTheScore() throws -> Int32? {
    try FileManager.default.contentsOfDirectory(atPath: "/proc/self/fd").first {
      let file = try? FileManager.default.destinationOfSymbolicLink(atPath: "/proc/self/fd/\($0)")
      return file?.hasSuffix("/oom_score_adj") == true
    }.flatMap { Int32($0) }
  }

  /// That descriptor is one of a file that is open for reading alone from then on.
  func haveTheScoreNotWrittenBack() throws {
    guard let descriptor = try descriptorOfTheScore() else {
      throw Refused("the start holds no descriptor of the score")
    }
    let another = unsafe open("/dev/null", O_RDONLY)
    dup2(another, descriptor)
    close(another)
  }

  func goOnPastAKilledProgramThatIsNotOver() throws {
    let program = try Running(
      ["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .zero)
    let pid = program.pid
    try Data("\(pid)".utf8).write(to: URL(fileURLWithPath: file), options: .atomic)
    try waitForTheFile("\(file).may-end") {
      FileManager.default.fileExists(atPath: "\(file).may-end")
    }
    let began = ContinuousClock.now
    if words.dropFirst(2).first == "let-go" {
      _ = consume program
    } else {
      let letFilesBeOpened = leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      print("the program \(pid) ended with \(try program.end())")
    }
    print("it was given 10 seconds to be over: \(ContinuousClock.now - began >= .seconds(10))")
    try Data().write(to: URL(fileURLWithPath: "\(file).let-go"))
    // nothing of the library is called from here on
    try waitForTheFile("\(file).is-over") {
      FileManager.default.fileExists(atPath: "\(file).is-over")
    }
    try waitForTheFile("the number of the program that is over") {
      kill(pid, 0) == -1 && errno == ESRCH
    }
    print("it was waited for with no further call")
  }
#endif

/// Written by a program, as this process would hold it open for writing otherwise.
func writeScriptOfNoInterpreter() throws {
  try run(
    ["sh", "-c", #"echo '#!/no-such-folder-of-the-tests/sh' > "$1"; chmod +x "$1""#, "sh", file],
    output: .ofThisProcess, errors: .ofThisProcess)
}

#if os(Linux)
  /// It writes its own number and that of the one it starts, which leads a group of its own, to the file. Its words are
  /// said as a refusal says them.
  func startOneThatStartsAnotherGroup() throws -> Running {
    let child =
      #"setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F getppid(), " $$"; close F; "#
      + #"rename("$ARGV[0].part", $ARGV[0]); exec("sleep", "300")"#
    let words = ["sh", "-c", #"perl -e "$1" "$2" & wait"#, "sh", child, file]
    let program = try Running(
      words, output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilItsFileHoldsText()
    print("its words are \(Running.firstWords(of: words))")
    return program
  }
#endif

/// As the refusal gives it by its value, in quotes, and as the end does.
func sayWhyTheProcessesWereNotRead(_ error: any Error) {
  sayWhyTheProcessesWereNotRead((error as? Refused)?.mayStillRun)
}

func sayWhyTheProcessesWereNotRead(_ mayStillRun: MayStillRun?) {
  let said = mayStillRun?.notKnown.map { notKnown in
    let when =
      switch notKnown.when {
      case .atThisCall: ""
      case .asItWasAskedToEnd: " as the program was asked to end"
      case .asTheSignalCame: " as the signal came"
      }
    return "\"\(notKnown.why)\(when)\""
  }
  print("why the processes were not read: \(said ?? "nil")")
}

func sayTheEnd(of refused: Refused) {
  print("its end is given: \(refused.end.map { "\($0)" } ?? "nil")")
}

/// A program that a signal ends, so that what comes after finds it so. It is left to be waited for.
func holdUntilItHasEnded(_ program: Int32) throws {
  var end = unsafe siginfo_t()
  guard unsafe waitid(P_PID, id_t(program), &end, WEXITED | WNOWAIT) == 0 else {
    throw Refused("cannot wait for \(program): \(errno)")
  }
}

func say(_ end: End) {
  if case .stoppedByThisProcess(let stop) = end { sayWhyTheProcessesWereNotRead(stop.mayStillRun) }
  print("it ended with \(end)")
}

/// The second word says what the path is of. With / put before it, "bin" and "bin/sh" would name what is there.
func nameAPathReadInThisFolder() throws {
  let nowhere = OutputDestination.file("/dev/null")
  let ending = ["sh", "-c", "exit 0"]
  switch file {
  case "program": try run(["./tool"], output: nowhere, errors: nowhere)
  case "program-of-bin": try run(["bin/sh", "-c", "exit 0"], output: nowhere, errors: nowhere)
  case "PATH":
    try run(ending, environment: .only(["PATH": "bin"]), output: nowhere, errors: nowhere)
  case "empty-PATH":
    try run(ending, environment: .only(["PATH": ""]), output: nowhere, errors: nowhere)
  case "programOnPath":
    print("it is \(try programOnPath("sh", environment: .only(["PATH": "bin"])))")
  // the system's own "true" prints nothing
  case "program-of-the-PATH":
    let itsPath = ProgramEnvironment.only(["PATH": "folder:/usr/bin:/bin"])
    print("it says \(try answer(["true"], environment: itsPath))")
  case "program-of-an-empty-entry":
    let itsPath = ProgramEnvironment.only(["PATH": ":/usr/bin:/bin"])
    print("it says \(try answer(["true"], environment: itsPath))")
    print("and in folder \(try answer(["true"], in: "folder", environment: itsPath))")
  case "programOnPath-that-is-there":
    for path in ["folder:/usr/bin:/bin", ":/usr/bin:/bin"] {
      print("it is \(try programOnPath("true", environment: .only(["PATH": path])))")
    }
    print("it is \(try programOnPath("folder/true"))")
  case "program-that-is-a-link": print("it says \(try answer(["./link"]))")
  case "empty-input":
    _ = try Running(ending, input: "", output: nowhere, errors: nowhere)
  case "input":
    let program = try Running(ending, input: "input", output: nowhere, errors: nowhere)
    print("it ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case "output": try run(ending, output: .file("output"), errors: nowhere)
  case "output-by-a-link-to-nothing": try run(ending, output: .file("dangling"), errors: nowhere)
  case "output-that-is-a-folder": try run(ending, output: .file("folder"), errors: nowhere)
  case "output-in-a-closed-folder": try run(ending, output: .file("closed/output"), errors: nowhere)
  case "closed-folder": try run(ending, in: "closed", output: nowhere, errors: nowhere)
  case "folder": try run(ending, in: "folder", output: nowhere, errors: nowhere)
  case "program-of-no-interpreter": try run(["./of-none"], output: nowhere, errors: nowhere)
  case "program-that-is-a-text-in-a-folder":
    try run(["./text"], in: "folder", output: nowhere, errors: nowhere)
  case "in-its-own-path":
    try run(
      ["true"], in: FileManager.default.currentDirectoryPath, output: nowhere, errors: nowhere)
  case "no-program-in-a-folder":
    try run(["./none"], in: "folder", output: nowhere, errors: nowhere)
  case "program-in-a-folder": try run(["./tool"], in: "folder", output: nowhere, errors: nowhere)
  case "errors-of-a-refused-end":
    // a shell there may say that it cannot find where it is
    try run(["false"], output: nowhere, errors: .file("errors"))
  case let other:
    throw Refused("the second word of \(place) is \(other): name a case of its switch")
  }
}

func work() throws {
  switch place {
  case "in-a-wait", "with-no-report":
    try refuseWhereSIGINTIsNotTaken()
    _ = try Running(
      ["sh", "-c", trapping, "sh", file, "asks"], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes
    ).wait(stoppingAfter: programTimeBound)
  case "in-the-wait-of-run":
    try refuseWhereSIGINTIsNotTaken()
    try run(
      ["sh", "-c", "kill -INT $PPID; exec sleep 300"], output: .ofThisProcess,
      errors: .ofThisProcess)
  case "attempts-one-that-sends-the-signal":
    try refuseWhereSIGINTIsNotTaken()
    guard let script = words.dropFirst(2).first else {
      throw Refused("\(place) takes a third word")
    }
    print("it gave \(try attempt(["perl", "-e", script, file]))")
  case "gives-a-second-report":
    try refuseWhereSIGINTIsNotTaken()
    giveASecondReport()
    // the shell sends it by itself, and starts no other process for that
    let program = try Running(
      ["sh", "-c", "kill -INT $PPID; exec sleep 300"], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    let pid = program.pid
    defer {
      let sender = senderOfTheSignal.load(ordering: .sequentiallyConsistent)
      let ended = programThatEnded.load(ordering: .sequentiallyConsistent)
      print("the sender is the program: \(sender == pid)")
      print("the one that ended is the program: \(ended == pid)")
    }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "before-a-wait":
    let program = try Running(
      ["sh", "-c", trapping, "sh", file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    try raiseSIGINT()
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "before-a-wait-with-no-bound":
    let program = try Running(
      ["sh", "-c", trapping, "sh", file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    try raiseSIGINT()
    _ = try program.waitWithNoBound()
  case "before-a-wait-for-one-that-ignores-the-signal":
    let signal = try signalOfTheThirdWord()
    let program = try Running(
      ["sh", "-c", ignoringTheSignalAndCleaningUpAtSIGTERM, "sh", file, signal.name],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    raise(signal.number)
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "before-a-wait-for-one-that-writes-its-signals":
    let signal = try signalOfTheThirdWord()
    let program = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: .seconds(1))
    try untilReady()
    raise(signal.number)
    // a second one sent while the first still waits would be taken as one with it, where both are the same
    try untilItsFileHoldsText()
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "before-a-wait-as-the-terminal-is-closed":
    let first = try signalOfTheThirdWord()
    try refuseWhereIsNotTaken(SIGHUP, named: "SIGHUP")
    let program = try Running(
      ["sh", "-c", cleaningUpOnceAFileIsThere, "sh", file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    raise(first.number)
    raise(SIGHUP)
    try letItEnd()
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "ignored", "ignored-in-a-wait-of-no-time":
    let program = try Running(
      ["sh", "-c", #"trap '' INT TERM; : > "$1.ready"; sleep 300"#, "sh", file],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .seconds(1))
    try untilReady()
    try raiseSIGINT()
    if place == "ignored" {
      _ = try program.wait(stoppingAfter: programTimeBound)
    } else {
      _ = try program.wait(upTo: .zero)
    }
  case "group":
    try refuseWhereSIGINTIsNotTaken()
    // a process it leaves behind writes half a second after it
    let late = """
      sh -c ': > "$1.ready"
        i=0; while kill -0 "$2" 2>/dev/null; do [ $i -lt 6000 ] || exit 5; sleep 0.05; i=$((i + 1)); done
        sleep 0.5; echo late > "$1"' sh "$1" $$ &
      i=0; while [ ! -e "$1.ready" ]; do [ $i -lt 6000 ] || exit 5; sleep 0.05; i=$((i + 1)); done
      kill -INT $PPID
      wait
      """
    _ = try Running(
      ["sh", "-c", late, "sh", file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes
    ).wait(stoppingAfter: programTimeBound)
  case "other-group":
    try refuseWhereSIGINTIsNotTaken()
    // the program ignores the signal, so it still runs as the wait looks at what it started
    let script = """
      trap '' INT
      perl -e 'setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]);
        exec("sleep", "300")' "$1" &
      i=0; while [ ! -e "$1" ]; do [ $i -lt 6000 ] || exit 5; sleep 0.05; i=$((i + 1)); done
      kill -INT $PPID
      wait
      """
    _ = try Running(
      ["sh", "-c", script, "sh", file], output: .file("/dev/null"), errors: .file("/dev/null"),
      endingWithin: .seconds(1)
    ).wait(stoppingAfter: programTimeBound)
  case "other-group-of-one-that-ends-at-once":
    let script = """
      perl -e 'setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]);
        exec("sleep", "300")' "$1" &
      i=0; while [ ! -e "$1" ]; do [ $i -lt 6000 ] || exit 5; sleep 0.05; i=$((i + 1)); done
      : > "$1.ready"
      wait
      """
    let program = try Running(
      ["sh", "-c", script, "sh", file], output: .file("/dev/null"), errors: .file("/dev/null"),
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    let pid = id_t(program.pid)
    try raiseSIGINT()
    // the wait begins once the program has ended, which is not waited for yet
    var end = unsafe siginfo_t()
    guard unsafe waitid(P_PID, pid, &end, WEXITED | WNOWAIT) == 0 else {
      throw Refused("cannot wait for \(pid): \(errno)")
    }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "starts-in-the-ended-of-its-report", "starts-in-the-ended-of-its-report-as-cleanup":
    let program = try Running(
      ["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try raiseSIGINT()
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "waited-for-elsewhere", "waited-for-elsewhere-and-ended-after-what-it-started",
    "waited-for-elsewhere-and-killed-first":
    let program = try Running(["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess)
    let pid = program.pid
    try raiseSIGINT()
    // as a process that waits for every child of its own does
    guard waitpid(pid, nil, 0) == pid else {
      throw Refused("cannot wait for \(pid): \(errno)")
    }
    switch place {
    case "waited-for-elsewhere": _ = try program.wait(stoppingAfter: programTimeBound)
    case "waited-for-elsewhere-and-killed-first":
      print("its number is \(pid)")
      _ = try program.killThenEndWhatItStarted()
    default: _ = try program.endWhatItStartedThenItself()
    }
  case "a-signal-comes-after-one-was-waited-for-elsewhere",
    "two-signals-come-after-one-was-waited-for-elsewhere":
    // what it started stays in its group, whose number is the program's still, and writes each signal
    let program = try Running(
      ["sh", "-c", #"perl -e "$1" "$2" & echo $! > "$2.pid""#, "sh", writingItsSignals, file],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .zero)
    try untilReady()
    guard waitpid(program.pid, nil, 0) == program.pid else {
      throw Refused("cannot wait for \(program.pid): \(errno)")
    }
    print("its number is \(program.pid)")
    try raiseSIGINT()
    if place.hasPrefix("two") { raise(SIGINT) }
    func sayWhetherItIsSentNothingMore(_ error: any Error) {
      print(
        "it is sent nothing any more: \((error as? Refused)?.mayStillRun?.isEndTakenElsewhere == true)"
      )
    }
    do { _ = try program.howItEnded() } catch {
      sayWhetherItIsSentNothingMore(error)
      print("asked how it ended: \(error)")
    }
    do { _ = try program.wait(stoppingAfter: programTimeBound) } catch {
      sayWhetherItIsSentNothingMore(error)
      throw error
    }
  case "a-second-signal-comes-as-what-one-left-is-ended":
    // the program ends at the signal, and what it started takes that and goes on
    let program = try Running(
      ["perl", "-e", startingOneInItsGroup, writingItsSignals, file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    let pid = program.pid
    try untilReady()
    Thread {
      // it is waited for by the library alone, once the wait below ends it
      while kill(pid, 0) == 0 || errno != ESRCH { usleep(1_000) }
      do { try untilItsFileHoldsText() } catch { print("what it left was sent nothing: \(error)") }
      raise(SIGINT)
    }.start()
    try raiseSIGINT()
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "a-signal-comes-as-what-a-killed-one-left-is-ended":
    // what it started is asked by nobody else before its time to end is over
    let program = try Running(
      ["perl", "-e", startingOneInItsGroup, writingItsSignals, file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    let pid = program.pid
    try untilReady()
    Thread {
      // it is waited for by the library alone, as the call below ends it
      while kill(pid, 0) == 0 || errno != ESRCH { usleep(1_000) }
      raise(SIGINT)
      do {
        try untilItsFileHoldsText()
        raise(SIGINT)
      } catch {
        print("what it left was sent nothing: \(error)")
        exit(1)
      }
    }.start()
    _ = try program.killThenEndWhatItStarted()
  case "runs-one-that-writes-its-signals":
    // for the place below, whose program handles signals as this library does
    _ = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes
    ).wait(stoppingAfter: programTimeBound)
  case "ends-one-after-what-it-started-as-a-signal-comes":
    try refuseWhereSIGINTIsNotTaken()
    let program = try Running(
      [CommandLine.arguments[0], "runs-one-that-writes-its-signals", file],
      output: .file("/dev/null"), errors: .file("/dev/null"),
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    // on this thread, and until the program has asked the one it started
    func signalComes() {
      raise(SIGINT)
      do { try untilItsFileHoldsText() } catch { print("it was sent nothing: \(error)") }
      Thread {
        // for one that the library sends it too: a machine that is held for so long just there hides that fault, and fails
        // nothing with the library right
        sleep(1)
        do { try letItEnd() } catch { print("it is not let end: \(error)") }
      }.start()
    }
    switch words.dropFirst(2).first ?? "" {
    case "before-the-first-look":
      signalComes()
      _ = try program.endWhatItStartedThenItself()
    case "in-the-first-look":
      _ = try program.endWhatItStartedThenItself { _ in
        if interruptingSignal == nil { signalComes() }
        return true
      }
    case let other:
      throw Refused(
        "the third word of \(place) is \(other): give before-the-first-look or in-the-first-look")
    }
  case "no-file-left-to-open":
    let program = try Running(["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess)
    try withNoFileLeftToOpen { try raiseSIGINT() }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "killed-first-after-a-signal-with-no-file-left-to-open":
    let program = try Running(["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess)
    try withNoFileLeftToOpen { try raiseSIGINT() }
    try holdUntilItHasEnded(program.pid)
    say(try program.killThenEndWhatItStarted())
  case "refused-after-a-signal-with-still-no-file-left-to-open":
    let call = words.dropFirst(2).first ?? ""
    let program = try Running(
      ["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes,
      atASignal: call == "wait-for-one-of-the-cleanup" ? .runsAsCleanup : .endsAsWork)
    print("its number is \(program.pid)")
    let letFilesBeOpened = leaveNoFileToOpen()
    // the cleanup's program opens files again
    defer { letFilesBeOpened() }
    try raiseSIGINT()
    switch call {
    case "killThenEndWhatItStarted":
      try holdUntilItHasEnded(program.pid)
      say(try program.killThenEndWhatItStarted())
    case "processes": print("it runs as \(try program.processes())")
    case "wait-for-one-of-the-cleanup":
      say(try program.wait(stoppingAfter: .seconds(1)))
    case let other:
      throw Refused(
        "the third word of \(place) is \(other): give killThenEndWhatItStarted, processes or wait-for-one-of-the-cleanup"
      )
    }
  case "let-go-after-the-signal":
    let program = try Running(
      ["sh", "-c", cleaningUp, "sh", file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    try raiseSIGINT()
    try refuseIfInterrupted()
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "asked-to-end-before-the-signal", "asked-to-end-after-the-signal":
    var program = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: .seconds(1))
    try untilReady()
    if place == "asked-to-end-before-the-signal" { program.askToEnd() } else { try raiseSIGINT() }
    // two signals that wait at once are taken in the order of their numbers, not in that they were sent in
    try untilItsFileHoldsText()
    if place == "asked-to-end-before-the-signal" { try raiseSIGINT() } else { program.askToEnd() }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "asked-how-it-ended-after-the-signal":
    let program = try Running(
      ["sh", "-c", #"trap '' INT TERM; : > "$1.ready"; sleep 300"#, "sh", file],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .seconds(1))
    try untilReady()
    try raiseSIGINT()
    do {
      print("asked how it ended: \(String(describing: try program.howItEnded()))")
    } catch {
      print("asked how it ended: \(error)")
    }
    let pid = program.pid
    print("it runs after that: \(try isRunning(pid))")
    _ = consume program
    // one that never ends has the test stop this place
    while try isRunning(pid) { usleep(10_000) }
    print("the program has ended")
  case "asked-how-it-ended-as-the-signal-comes":
    let program = try Running(["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess)
    try interruptOnAThreadOfItsOwn()
    while interruptingSignal == nil { usleep(1_000) }
    do {
      print("it gave \(String(describing: try program.howItEnded()))")
    } catch {
      // at once, as letting go of the program would hold for the signal too
      write("it threw\n")
      throw error
    }
  case "ended-after-what-it-started-during-another-start":
    let program = try Running(
      ["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .seconds(1))
    let pid = program.pid
    let (otherEnded, programEnded) = try holdAnotherStartUntilTheProgramHasEnded()
    Thread {
      // it returns once the program has ended, also where the library has waited for that one by then, and leaves it
      var end = unsafe siginfo_t()
      _ = unsafe waitid(P_PID, id_t(pid), &end, WEXITED | WNOWAIT)
      programEnded.signal()
    }.start()
    _ = try program.endWhatItStartedThenItself()
    otherEnded.wait()
  case "asked-to-end-during-another-start":
    var program = try Running(["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess)
    let (otherEnded, programEnded) = try holdAnotherStartUntilTheProgramHasEnded()
    program.askToEnd()
    while try program.howItEnded() == nil { usleep(10_000) }
    programEnded.signal()
    otherEnded.wait()
    print("the program ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case "let-go-during-another-start":
    let program = try Running(["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess)
    let (otherEnded, programEnded) = try holdAnotherStartUntilTheProgramHasEnded()
    _ = consume program
    programEnded.signal()
    otherEnded.wait()
  case "asked-how-one-that-had-ended-did-after-the-signal":
    let program = try Running(["true"], output: .ofThisProcess, errors: .ofThisProcess)
    while try program.howItEnded() == nil { usleep(10_000) }
    try raiseSIGINT()
    _ = try program.howItEnded()
  case "asked-how-the-cleanups-program-ended":
    try handleSignals()
    raise(SIGTERM)
    let program = try Running(
      [
        "sh", "-c",
        #"i=0; while [ ! -e "$1" ]; do [ $i -lt 6000 ] || exit 5; sleep 0.05; i=$((i + 1)); done; exit 4"#,
        "sh", file,
      ],
      output: .ofThisProcess, errors: .ofThisProcess, atASignal: .runsAsCleanup)
    print("as it runs: \(String(describing: try program.howItEnded()))")
    try Data().write(to: URL(fileURLWithPath: file))
    while true {
      if let end = try program.howItEnded() {
        print("the cleanup's program ended with \(end)")
        break
      }
      usleep(10_000)
    }
  case "let-go-in-the-cleanup":
    try handleSignals()
    try raiseSIGINT()
    let program = try Running(
      ["sh", "-c", cleaningUp, "sh", file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
    try untilReady()
    _ = consume program
  case "as-one-let-go-of-ends":
    try refuseWhereSIGINTIsNotTaken()
    let program = try Running(
      ["sh", "-c", cleaningUp, "sh", file, "asks"], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    _ = consume program
    try refuseIfInterrupted()
  case "as-one-past-its-time-ends":
    try refuseWhereSIGINTIsNotTaken()
    let program = try Running(
      ["sh", "-c", cleaningUp, "sh", file, "asks"], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    _ = try program.end()
  case "as-one-ends-after-what-it-started":
    try refuseWhereSIGINTIsNotTaken()
    let program = try Running(
      ["sh", "-c", cleaningUp, "sh", file, "asks"], output: .ofThisProcess, errors: .ofThisProcess,
      // it is asked only once these are over, so more would make the test as much longer. It has as many then to send the
      // signal: a machine that is held for so long just there has it killed first, and fails the test with the library right
      endingWithin: .seconds(1))
    try untilReady()
    _ = try program.endWhatItStartedThenItself()
  case "during-a-start":
    let (input, output) = try signalDuringTheStartOfAProgramOfTheseFiles()
    try sayWhatEndedThenWait(
      for: Running(["sleep", "300"], input: input, output: .file(output), errors: .ofThisProcess))
  case "during-a-start-of-the-cleanup":
    let (input, output) = try signalDuringTheStartOfAProgramOfTheseFiles()
    let program = try Running(
      ["perl", "-e", writingItsSignals, file], input: input, output: .file(output),
      errors: .ofThisProcess, atASignal: .runsAsCleanup)
    // what the start sends is sent by now
    try letItEnd()
    try sayWhatEndedThenWait(for: program)
  case "running-refused-after-a-signal":
    try handleSignals()
    raise(SIGTERM)
    _ = try Running(writing, output: .ofThisProcess, errors: .ofThisProcess).wait(
      stoppingAfter: programTimeBound)
  case "run-refused-after-a-signal":
    try handleSignals()
    raise(SIGTERM)
    try run(writing, output: .ofThisProcess, errors: .ofThisProcess)
  case "attempt-refused-after-a-signal":
    try handleSignals()
    raise(SIGTERM)
    _ = try attempt(writing)
  case "answer-refused-after-a-signal":
    try handleSignals()
    raise(SIGTERM)
    _ = try answer(writing)
  case "running-in-the-cleanup":
    try handleSignals()
    raise(SIGTERM)
    _ = try Running(
      writing, output: .ofThisProcess, errors: .ofThisProcess, atASignal: .runsAsCleanup
    ).wait(stoppingAfter: programTimeBound)
  case "run-in-the-cleanup":
    try handleSignals()
    raise(SIGTERM)
    try run(
      writing, output: .ofThisProcess, errors: .ofThisProcess,
      stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
  case "attempt-in-the-cleanup":
    try handleSignals()
    raise(SIGTERM)
    _ = try attempt(writing, stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
  case "answer-in-the-cleanup":
    try handleSignals()
    raise(SIGTERM)
    _ = try answer(writing, stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
  case "many-words-refused-after-a-signal":
    try handleSignals()
    raise(SIGTERM)
    try run(["echo"] + (1...13).map(String.init), output: .ofThisProcess, errors: .ofThisProcess)
  case "readmes-cleanup":
    try doThenRemove(file) {
      try run(["mkdir", file], output: .ofThisProcess, errors: .ofThisProcess)
      raise(SIGTERM)
      try run(["touch", "\(file)/written"], output: .ofThisProcess, errors: .ofThisProcess)
    }
  case "no-such-program-after-a-signal":
    try handleSignals()
    raise(SIGTERM)
    _ = try Running(["no-such-program"], output: .ofThisProcess, errors: .ofThisProcess).wait(
      stoppingAfter: programTimeBound)
  case "refused-as-the-signal-comes":
    try handleSignals()
    try interruptOnAThreadOfItsOwn()
    while interruptingSignal == nil { usleep(1_000) }
    _ = try Running(writing, output: .ofThisProcess, errors: .ofThisProcess).wait(
      stoppingAfter: programTimeBound)
  case "refused-as-the-signal-comes-with-no-file-left-to-open":
    try asASignalComesWithNoFileLeftToOpen {
      _ = try Running(writing, output: .ofThisProcess, errors: .ofThisProcess).wait(
        stoppingAfter: programTimeBound)
    }
  case "asks-as-the-signal-comes-with-no-file-left-to-open":
    try asASignalComesWithNoFileLeftToOpen { try refuseIfInterrupted() }
  case "ends-as-the-signal-comes":
    let program = try Running(["true"], output: .ofThisProcess, errors: .ofThisProcess)
    // so that its end is its own, and not the signal's
    while try program.howItEnded() == nil { usleep(10_000) }
    try interruptOnAThreadOfItsOwn()
    while interruptingSignal == nil { usleep(1_000) }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "cleanup-as-the-signal-comes":
    try handleSignals()
    let handlerReturned = DispatchSemaphore(value: 0)
    try interruptOnAThreadOfItsOwn(then: { handlerReturned.signal() })
    while interruptingSignal == nil { usleep(1_000) }
    let program = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      atASignal: .runsAsCleanup)
    handlerReturned.wait()
    try letItEnd()
    print("the cleanup's program ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case "one-of-each-kind-runs-as-the-signal-comes":
    let signal = try signalOfTheThirdWord()
    let ofTheCleanup = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      atASignal: .runsAsCleanup)
    let ofTheWork = try Running(
      ["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    raise(signal.number)
    do {
      print("the work's program ended with \(try ofTheWork.wait(stoppingAfter: programTimeBound))")
    } catch {
      print("the work's wait threw: \(error)")
    }
    switch try fourthWord() {
    case "wait": try letItEnd()
    case "howItEnded":
      print("as it runs: \(String(describing: try ofTheCleanup.howItEnded()))")
      try letItEnd()
      while try ofTheCleanup.howItEnded() == nil { usleep(10_000) }
      print("once it has ended: \(String(describing: try ofTheCleanup.howItEnded()))")
    case let other:
      throw Refused("the fourth word of \(place) is \(other): give wait or howItEnded")
    }
    print(
      "the cleanup's program ended with \(try ofTheCleanup.wait(stoppingAfter: boundOfAWaitBesideALook))"
    )
    try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
  case "ends-the-cleanups-program-that-ran-as-the-signal-came":
    let signal = try signalOfTheThirdWord()
    let call = try fourthWord()
    var program = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
    try untilReady()
    if call == "askToEnd-before-the-signal" {
      program.askToEnd()
      // two signals that wait at once are taken in the order of their numbers, not in that they were sent in
      try untilItsFileHoldsText()
    }
    raise(signal.number)
    letItEndOnceItsFileHoldsText()
    switch call {
    case "let-go": _ = consume program
    case "killThenEndWhatItStarted": _ = try program.killThenEndWhatItStarted()
    case "askToEnd":
      program.askToEnd()
      print(
        "the cleanup's program ended with \(try program.wait(stoppingAfter: boundOfAWaitBesideALook))"
      )
    case "askToEnd-before-the-signal":
      print(
        "the cleanup's program ended with \(try program.wait(stoppingAfter: boundOfAWaitBesideALook))"
      )
    case "end":
      print("the cleanup's program ended with \(try program.end())")
    case let other:
      throw Refused(
        "the fourth word of \(place) is \(other): give let-go, killThenEndWhatItStarted, askToEnd, askToEnd-before-the-signal or "
          + "end"
      )
    }
  case "ends-the-cleanups-program-after-what-it-started":
    try refuseWhereSIGINTIsNotTaken()
    let program = try Running(
      ["perl", "-e", startingAnotherGroup, writingItsSignals, file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
    try untilReady()
    try raiseSIGINT()
    letItEndOnceItsFileHoldsText()
    _ = try program.endWhatItStartedThenItself()
    let sent = try? String(contentsOfFile: "\(file).itself", encoding: .utf8)
    print("the program itself was sent: \(sent ?? "nothing")")
  case "the-cleanups-program-ends-by-itself-and-leaves-another-group":
    try refuseWhereSIGINTIsNotTaken()
    let script = """
      perl -e 'setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]);
        exec("sleep", "300")' "$1" &
      i=0; while [ ! -e "$1.may-end" ] && [ $i -lt 6000 ]; do sleep 0.05; i=$((i + 1)); done
      """
    let program = try Running(
      ["sh", "-c", script, "sh", file], output: .file("/dev/null"), errors: .file("/dev/null"),
      endingWithin: .seconds(1), atASignal: .runsAsCleanup)
    try untilItsFileHoldsText()
    try raiseSIGINT()
    try letItEnd()
    while try program.howItEnded() == nil { usleep(10_000) }
    _ = consume program
  case "the-works-program-runs-where-one-of-the-cleanups-did":
    try refuseWhereSIGINTIsNotTaken()
    // no other program runs, so the next one is held in the place that this one is given up from
    try run(
      ["true"], output: .ofThisProcess, errors: .ofThisProcess,
      stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
    let program = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: .seconds(1))
    try untilReady()
    try raiseSIGINT()
    // by the handler, as nothing has let go of it yet
    try untilItsFileHoldsText()
    _ = try program.wait(stoppingAfter: programTimeBound)
  case "twice-as-the-cleanups-program-runs":
    let first = try signalOfTheThirdWord()
    let second = try signalNamed(by: words.dropFirst(3).first, "fourth")
    // it ignores both, so that only what kills it ends it before its 300 seconds, which are longer than the test waits
    let program = try Running(
      ["sh", "-c", #"trap '' INT TERM; echo $$ > "$1"; exec sleep 300"#, "sh", file],
      output: .ofThisProcess, errors: .ofThisProcess, atASignal: .runsAsCleanup)
    try untilItsFileHoldsText()
    // the first is handled as this returns
    raise(first.number)
    raise(second.number)
    print("the cleanup's program ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case "cleanup-leaves-a-program":
    try handleSignals()
    raise(SIGTERM)
    let end = try Running(
      ["sh", "-c", #"sleep 300 & echo $! > "$1""#, "sh", file], output: .file("/dev/null"),
      errors: .file("/dev/null"), atASignal: .runsAsCleanup
    ).wait(stoppingAfter: programTimeBound)
    print("the cleanup's program ended with \(end)")
  case "twice":
    let first = try signalOfTheThirdWord()
    let second = try signalNamed(by: words.dropFirst(3).first, "fourth")
    // it sends the second once it is asked to end for the first: two that wait at once are taken in the order of their
    // numbers, or as one. It goes on after that until it is killed, or for 300 seconds, which is longer than the test
    // waits for this process: one that ended as this process is gone would pass for one that was killed. In perl, as a
    // shell writes a line of its own where a program it waits for, as a sleep, ends by the signal to their group
    let script = #"""
      my ($file, $first, $second, $parent) = @ARGV;
      my $end = time + 300;
      # where this process was killed alone perl has another parent, the system's first process, which is not to be sent any
      sub signal_parent { kill($_[0], $parent) if getppid() == $parent }
      $SIG{INT} = $SIG{TERM} = sub { signal_parent($second) };
      open(F, ">$file"); print F $$; close F;
      signal_parent($first);
      select(undef, undef, undef, 0.05) while time < $end;
      """#
    _ = try Running(
      ["perl", "-e", script, file, first.name, second.name, "\(getpid())"],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes
    ).wait(stoppingAfter: programTimeBound)
  case "between-programs":
    try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
    raise(SIGTERM)
    try refuseIfInterrupted()
  case "reader-gone":
    // where it is ignored nothing is raised, and the place would end as it does where the library is right
    try refuseWhereIsNotTaken(SIGPIPE, named: "SIGPIPE")
    // no program has been started, which would do it
    try handleSignals()
    raise(SIGTERM)
    // each line written after the reader is gone raises one
    raise(SIGPIPE)
    try refuseIfInterrupted()
  case "reader-gone-in-the-cleanup":
    // as in reader-gone
    try refuseWhereIsNotTaken(SIGPIPE, named: "SIGPIPE")
    try handleSignals()
    raise(SIGTERM)
    let program = try Running(
      runningUntilItIsLetEnd, output: .ofThisProcess, errors: .ofThisProcess,
      atASignal: .runsAsCleanup)
    raise(SIGPIPE)
    try letItEnd()
    print("the cleanup's program ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case "reader-gone-where-its-signal-was-ignored-before-handleSignals",
    "reader-gone-where-its-signal-was-ignored-before-the-first-start",
    "reader-gone-where-its-signal-was-ignored-after-the-first-start":
    // it would be left ignored whatever the library does with one this process ignores itself
    try refuseWhereIsNotTaken(SIGPIPE, named: "SIGPIPE")
    if place.hasSuffix("after-the-first-start") {
      try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
    }
    _ = signal(SIGPIPE, SIG_IGN)
    if place.hasSuffix("handleSignals") { try handleSignals() }
    let program = try Running(
      runningUntilItIsLetEnd, output: .ofThisProcess, errors: .ofThisProcess)
    raise(SIGPIPE)
    try letItEnd()
    let end = try program.wait(stoppingAfter: programTimeBound)
    print("the program ended with \(end), interrupted \(interruptingSignal != nil)")
  case "raises-a-signal-it-ignored-itself":
    guard let number = Int32(file) else {
      throw Refused("the word after \(place) is \(file): give a signal's number, as 15")
    }
    try refuseWhereIsNotTaken(number, named: "signal \(number)")
    _ = signal(number, SIG_IGN)
    let program = try Running(["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess)
    raise(number)
    _ = try program.wait(stoppingAfter: .seconds(5))
  case "ignored-from-the-start":
    // this process began with the signal of the third word ignored: the program sends it to this process, then to itself,
    // and says so after
    let signal = words.dropFirst(2).first ?? ""
    try run(
      ["sh", "-c", #"kill -$2 $PPID; kill -$2 $$; echo survived > "$1""#, "sh", file, signal],
      output: .ofThisProcess, errors: .ofThisProcess)
  case "started-with-SIGCHLD-ignored":
    guard signalWasIgnoredWhenTheProcessBegan(SIGCHLD) == 1 else {
      throw Refused("SIGCHLD was not ignored as this process began: look at what started it")
    }
    print("its program ended with \(try attempt(["sh", "-c", "exit 3"]).end)")
  case "ignored-by-itself":
    // one ignored as this process began is ignored in the program too, which would go on
    if file == "PIPE" { try refuseWhereIsNotTaken(SIGPIPE, named: "SIGPIPE") }
    // before the first start, which leaves SIGPIPE ignored in this process then
    _ = signal(file == "PIPE" ? SIGPIPE : SIGUSR1, SIG_IGN)
    let (end, _) = try attemptInOneLog(["sh", "-c", #"kill -$1 $$; echo survived"#, "sh", file])
    print("the program ended with \(end)")
  case "another-thread-holds-a-stream":
    guard let opened = unsafe fopen("/dev/null", "r") else {
      throw Refused("cannot open /dev/null: \(errno)")
    }
    nonisolated(unsafe) let stream: UnsafeMutablePointer<FILE> = unsafe opened
    let lockTaken = DispatchSemaphore(value: 0)
    let programEnded = DispatchSemaphore(value: 0)
    // as a thread that sits in a read of the stream holds its lock
    Thread {
      unsafe flockfile(stream)
      lockTaken.signal()
      programEnded.wait()
      unsafe funlockfile(stream)
    }.start()
    lockTaken.wait()
    // let go of before this process ends, which may flush every stream
    defer { programEnded.signal() }
    try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
  case "its-errors-are-buffered":
    // looked up by name: __stderrp on macOS, stderr on Linux
    let library = unsafe dlopen(nil, RTLD_NOW)
    guard let variable = unsafe dlsym(library, "__stderrp") ?? dlsym(library, "stderr") else {
      throw Refused("the C library names no stream of the errors")
    }
    let errors = unsafe variable.load(as: UnsafeMutablePointer<FILE>.self)
    // standard errors have no buffer by default, so there would be nothing for the start to flush
    guard unsafe setvbuf(errors, nil, _IOFBF, 4096) == 0 else {
      throw Refused("cannot give the stream of the errors a buffer")
    }
    unsafe fputs("this process's error\n", errors)
    try run(
      ["sh", "-c", "echo the program\\'s error >&2"], output: .ofThisProcess, errors: .ofThisProcess
    )
  case "writes-into-the-outputs-of-this-process":
    try run(writingToBothOutputs, output: .ofThisProcess, errors: .ofThisProcess)
  case "writes-into-files-and-ends-with-another-status-than-0":
    try run(
      writingToBothOutputs + ["3"], output: .file("\(file).output"), errors: .file("\(file).errors")
    )
  case "names-files-in-its-own-folder-for-a-program-in-another":
    try FileManager.default.createDirectory(
      atPath: "another", withIntermediateDirectories: false)
    let program = try Running(
      ["sh", "-c", "cat; echo error >&2; echo own > own"], in: "another", input: "input",
      output: .file("output"), errors: .file("errors"))
    print("the program ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case "starts-one-in-the-folder-it-runs-in-by-its-path":
    try run(
      ["true"], in: FileManager.default.currentDirectoryPath, output: .ofThisProcess,
      errors: .ofThisProcess)
  case "says-its-peak-of-memory":
    try sayThePeakOfMemory()
  case "answers-with-a-letter-of-many-marks":
    let marks = 4_000_000
    let itsWords = [
      "perl", "-e", #"print STDERR "a", "\xcc\x81\xcc\x96" x $ARGV[0]; exit 3"#, "\(marks / 2)",
    ]
    // by its bytes, as this process is not to take that long either
    let letter = ("a" + String(repeating: "\u{301}\u{316}", count: marks / 2)).utf8
    let errors = try attempt(itsWords).errors
    print(
      "the letter and its \(marks) marks are in the errors: \(errors.utf8.elementsEqual(letter))")
    do {
      let printed = try answer(itsWords)
      print("nothing was refused, and it printed \(printed.utf8.count) bytes")
    } catch {
      let lines = "\(error)".utf8.split(separator: UInt8(ascii: "\n"))
      let areThere = lines.count == 3 && lines[1].elementsEqual(letter.suffix(16_384))
      print("its last marks are in the refusal: \(areThere)")
    }
  case "reads-a-path-of-a-letter-of-many-marks":
    let marks = 4_000_000
    let letter = "a" + String(repeating: "\u{301}\u{316}", count: marks / 2)
    do {
      _ = try Running(["true"], input: letter, output: .ofThisProcess, errors: .ofThisProcess)
      print("nothing was refused")
    } catch {
      let start = "cannot start true or open \(letter): File name too long: "
      print(
        "the path and its \(marks) marks are in the refusal: \("\(error)".utf8.starts(with: start.utf8))"
      )
    }
  case "starts-env-with-its-own-variables":
    // the system's C library may have added others to them
    func shown(_ environment: ProgramEnvironment) throws -> String {
      try answer(["/usr/bin/env"], environment: environment).split(separator: "\n")
        .filter { $0.hasPrefix("=") || $0.hasPrefix("A=") }.sorted().joined(separator: " ")
    }
    print("with its own: \(try shown(.ofThisProcess()))")
    print("with A over them: \(try shown(.ofThisProcess(adding: ["A": "1"])))")
    print("with those alone: \(try shown(.only(ProcessInfo.processInfo.environment)))")
  case "starts-env-with-its-own-variables-after-a-change":
    let environment: ProgramEnvironment
    switch ProcessInfo.processInfo.environment["CHANGE"] ?? "" {
    case "none": environment = .ofThisProcess()
    case "adds-TWICE": environment = .ofThisProcess(adding: ["TWICE": "given"])
    case "leaves-TWICE-out": environment = .ofThisProcess(leavingOut: ["TWICE"])
    // the beginning of a name alone
    case "leaves-LATIN-out": environment = .ofThisProcess(leavingOut: ["LATIN"])
    case let other: throw Refused("the variable CHANGE is \(other): name a case of this switch")
    }
    try run(
      ["/usr/bin/env"], environment: environment, output: .ofThisProcess, errors: .ofThisProcess)
  case "changes-a-variable-named-by-one-letter":
    func shown(_ environment: ProgramEnvironment) throws -> String {
      try answer(["/usr/bin/env"], environment: environment).split(separator: "\n")
        .filter { $0.utf8.starts(with: "\u{e9}=".utf8) || $0.utf8.starts(with: "e\u{301}=".utf8) }
        .joined(separator: " ")
    }
    print("added: \(try shown(.ofThisProcess(adding: ["e\u{301}": "given"])))")
    print("left out by the other: \(try shown(.ofThisProcess(leavingOut: ["e\u{301}"])))")
    print("left out: \(try shown(.ofThisProcess(leavingOut: ["\u{e9}"])))")
  case "names-a-path-that-is-read-in-the-folder-it-runs-in": try nameAPathReadInThisFolder()
  case "ends-one-after-a-child-that-it-does-not-wait-for":
    let startingOneAndNotWaitingForIt = #"""
      defined(my $child = fork) or exit 5;
      if (!$child) { setpgrp(0, 0); open(F, ">$ARGV[0].ready"); close F; exec("sleep", "300") or exit 5 }
      my $end = time + 300;
      until (-e "$ARGV[0].may-end") { exit 5 if time > $end; select(undef, undef, undef, 0.05) }
      """#
    let program = try Running(
      ["perl", "-e", startingOneAndNotWaitingForIt, file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    try untilReady()
    var looks = 0
    _ = try program.endWhatItStartedThenItself { _ in
      looks += 1
      // the child was asked to end after the first look, and is the program's still
      if looks == 2 {
        do { try letItEnd() } catch { print("the program is not let end: \(error)") }
      }
      return true
    }
  case "starts-a-script-of-no-interpreter-whose-first-pipe-has-no-other-end-left":
    try writeScriptOfNoInterpreter()
    let (first, second) = try pipesOfAStart()
    let isTheInput = words.dropFirst(2).first == "input"
    Thread {
      // opened once the start has it open, which goes on to the second then
      if isTheInput {
        var writer: Int32 = -1
        while writer == -1 {
          writer = unsafe open(first, O_WRONLY | O_NONBLOCK)
          usleep(1_000)
        }
        close(writer)
      } else {
        close(unsafe open(first, O_RDONLY))
      }
      _ = unsafe open(second, O_RDONLY)
    }.start()
    if isTheInput {
      _ = try Running([file], input: first, output: .file(second), errors: .ofThisProcess)
    } else {
      _ = try Running([file], output: .file(first), errors: .file(second))
    }
  case "says-who-locks":
    for name in ["input", "output", "errors"].map({ "\(file).\($0)" }) {
      let descriptor = unsafe open(name, O_RDWR)
      var lock = flock()
      lock.l_type = Int16(F_WRLCK)
      guard descriptor != -1, unsafe fcntl(descriptor, F_GETLK, &lock) == 0 else {
        throw Refused(unsafe "cannot ask who locks \(name): \(String(cString: strerror(errno)))")
      }
      print(
        "\(name) is \(lock.l_type == Int16(F_UNLCK) ? "not locked" : "locked by \(lock.l_pid)")")
    }
  case "cannot-read-back-what-its-program-printed":
    try readBackByADescriptorThatIsNotOpenForThat()
  #if os(Linux)
    case "gives-a-text-that-is-made-shorter-as-it-is-read":
      try giveATextThatIsMadeShorterAsItIsRead()
  #endif
  case "gives-what-one-printed-past-its-bound-that-has-ended":
    try sayWhatIsGivenOfOnePastItsBoundThatHasEnded()
  case "prints-with-few-files-left-to-open":
    guard let left = Int(try fourthWord()) else { throw Refused("the fourth word is no number") }
    try withNoFileLeftToOpen(but: left) {
      try sayWhatTheCallOfTheThirdWordGives(of: [
        "sh", "-c", #"touch "$1"; echo printed"#, "sh", file,
      ])
    }
  case "prints-after-a-signal-with-no-file-left-to-open":
    // no start has taken the signals before this
    try handleSignals()
    try raiseSIGINT()
    try withNoFileLeftToOpen { try sayWhatTheCallOfTheThirdWordGives(of: ["echo", "printed"]) }
  #if os(Linux)
    case "waited-for-elsewhere-as-it-is-killed-first":
      let program = try Running(["true"], output: .ofThisProcess, errors: .ofThisProcess)
      print("its number is \(program.pid)")
      let handlerReturned = DispatchSemaphore(value: 0)
      try interruptOnAThreadOfItsOwn(then: { handlerReturned.signal() })
      // the call may go on before the handler has written all that it says
      defer { handlerReturned.wait() }
      while interruptingSignal == nil { usleep(1_000) }
      isMainThreadAtItsCall.store(true, ordering: .sequentiallyConsistent)
      _ = try program.killThenEndWhatItStarted()
    case "ends-one-of-which-a-process-cannot-be-ended": try endOneOfWhichAProcessCannotBeEnded()
    case "asks-one-with-no-file-left-to-open-and-ends-it-once-there-is":
      var program = try Running(
        ["sh", "-c", #"trap : TERM; : > "$1.ready"; "# + runningFor300Seconds, "sh", file],
        output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .milliseconds(200))
      try untilReady()
      print("its number is \(program.pid)")
      let letFilesBeOpened = leaveNoFileToOpen()
      program.askToEnd()
      letFilesBeOpened()
      // a second is asked nothing, and does not take away what the first left unknown
      program.askToEnd()
      say(try program.end())
    case "asks-one-again-once-files-can-be-opened":
      let child =
        #"setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]); "#
        + #"exec("sleep", "300")"#
      var program = try Running(
        [
          "sh", "-c",
          #"trap : TERM; perl -e "$1" "$2" & while [ ! -e "$2.may-end" ]; do sleep 0.05; done; exit 4"#,
          "sh",
          child, file,
        ], output: .ofThisProcess, errors: .ofThisProcess)
      try untilItsFileHoldsText()
      withNoFileLeftToOpen { program.askToEnd() }
      program.askToEnd()
      try Data().write(to: URL(fileURLWithPath: "\(file).may-end"))
      try holdUntilItHasEnded(program.pid)
      say(try program.end())
    case "holds-back-the-end-of-the-program-of-another-place":
      try holdBackTheEndOfTheProgramOfAnotherPlace()
    case "goes-on-past-a-killed-program-that-is-not-over": try goOnPastAKilledProgramThatIsNotOver()
    case "starts-one-as-another-thread-takes-the-last-files":
      // given up for the one that lets the start go on, as that opens the output
      let spare = unsafe open("/dev/null", O_RDONLY)
      try startOneOfTheseWords(["true"]) { output in
        let letFilesBeOpened = leaveNoFileToOpen()
        close(spare)
        guard unsafe open(output, O_RDONLY) == spare else {
          letFilesBeOpened()
          throw Refused("the output is not opened as \(spare)")
        }
        return letFilesBeOpened
      }
    case "starts-one-whose-score-cannot-be-written-back":
      let isRefused = words.dropFirst(2).first == "is-refused"
      if isRefused { try writeScriptOfNoInterpreter() }
      try startOneOfTheseWords(isRefused ? [file] : ["sleep", "300"]) { output in
        try haveTheScoreNotWrittenBack()
        _ = unsafe open(output, O_RDONLY)
        return {}
      }
    case "starts-one-whose-errors-go-to-the-output-as-that-of-this-process-is-closed":
      let isGivenAFile = words.count > 1
      if isGivenAFile { try writeScriptOfNoInterpreter() }
      let own = dup(1)
      close(1)
      defer {
        dup2(own, 1)
        close(own)
      }
      try run(
        [isGivenAFile ? file : "true"],
        output: isGivenAFile ? .file("\(file).output") : .ofThisProcess,
        errors: .file("/dev/stdout"))
    case "ends-one-after-what-it-started-with-no-file-left-to-open":
      let program = try startOneThatStartsAnotherGroup()
      switch words.dropFirst(2).first ?? "" {
      case "from-the-first-look": break
      case "after-a-signal": try raiseSIGINT()
      case let other:
        throw Refused(
          "the third word of \(place) is \(other): give from-the-first-look or after-a-signal")
      }
      let letFilesBeOpened = leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      say(try program.endWhatItStartedThenItself())
    case "ends-one-with-no-file-left-to-open":
      let sleeping = ["sleep", "300"]
      let nowhere = OutputDestination.file("/dev/null")
      do {
        switch words.dropFirst(2).first ?? "" {
        case "killThenEndWhatItStarted":
          let program = try startOneThatStartsAnotherGroup()
          let letFilesBeOpened = leaveNoFileToOpen()
          defer { letFilesBeOpened() }
          say(try program.killThenEndWhatItStarted())
        case "wait":
          let program = try startOneThatStartsAnotherGroup()
          let letFilesBeOpened = leaveNoFileToOpen()
          defer { letFilesBeOpened() }
          say(try program.wait(stoppingAfter: .seconds(1)))
        case "run":
          try withNoFileLeftToOpen {
            try run(sleeping, output: nowhere, errors: nowhere, stoppingAfter: .seconds(1))
          }
        // each opens the files that it reads before the start, and none is left behind those
        case "attempt":
          try withNoFileLeftToOpen(but: 2) {
            say(try attempt(sleeping, stoppingAfter: .seconds(1)).end)
          }
        case "attemptInOneLog":
          try withNoFileLeftToOpen(but: 1) {
            say(try attemptInOneLog(sleeping, stoppingAfter: .seconds(1)).end)
          }
        case "answer":
          try withNoFileLeftToOpen(but: 2) {
            print("it gave \(try answer(sleeping, stoppingAfter: .seconds(1)))")
          }
        case let other:
          throw Refused(
            "the third word of \(place) is \(other): give killThenEndWhatItStarted, wait, run, attempt, attemptInOneLog or answer"
          )
        }
      } catch let refused as Refused {
        sayTheEnd(of: refused)
        throw refused
      }
    case "attempts-two-at-once-with-few-files-left-to-open":
      let script =
        #"touch "$1.$2"; i=0; while [ ! -e "$1.may-end" ]; do [ $i -lt 6000 ] || exit 5; sleep 0.05; i=$((i + 1)); done; "#
        + #"echo "$2""#
      let haveEnded = DispatchSemaphore(value: 0)
      // two for each, and one that a start opens by itself and closes, one start at a time
      let letFilesBeOpened = leaveNoFileToOpen(but: 5)
      for name in ["one", "two"] {
        Thread {
          do {
            print("\(name) printed \(try attempt(["sh", "-c", script, "sh", file, name]).output)")
          } catch {
            print("\(name) was refused: \(error)")
          }
          haveEnded.signal()
        }.start()
      }
      do {
        defer { letFilesBeOpened() }
        for name in ["one", "two"] {
          let begun = "\(file).\(name)"
          try waitForTheFile(begun) { FileManager.default.fileExists(atPath: begun) }
        }
      }
      try letItEnd()
      for _ in 1...2 { haveEnded.wait() }
    case "ends-one-that-had-ended-with-no-file-left-to-open":
      let how = words.dropFirst(3).first
      let couldBeLookedAt = how == "once-it-was-asked-with-files-left-to-open-then"
      let hadBeenAsked = how == "once-it-was-asked" || couldBeLookedAt
      var program = try Running(
        hadBeenAsked ? ["sleep", "300"] : ["true"], output: .ofThisProcess, errors: .ofThisProcess)
      if couldBeLookedAt { program.askToEnd() }
      if !hadBeenAsked || couldBeLookedAt { try holdUntilItHasEnded(program.pid) }
      let letFilesBeOpened = leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      if hadBeenAsked, !couldBeLookedAt {
        program.askToEnd()
        try holdUntilItHasEnded(program.pid)
      }
      if how == "by-itself-and-was-asked-then" { program.askToEnd() }
      do {
        switch words.dropFirst(2).first ?? "" {
        case "end": say(try program.end())
        case "endWhatItStartedThenItself": say(try program.endWhatItStartedThenItself())
        case "killThenEndWhatItStarted": say(try program.killThenEndWhatItStarted())
        case let other:
          throw Refused(
            "the third word of \(place) is \(other): give end, endWhatItStartedThenItself or killThenEndWhatItStarted"
          )
        }
      } catch let refused as Refused {
        sayTheEnd(of: refused)
        throw refused
      }
    case "no-file-left-to-open-after-the-signal":
      let program = try Running(
        ["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess,
        endingWithin: timeThatOnlyAFaultTakes)
      try raiseSIGINT()
      let letFilesBeOpened = leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      _ = try program.wait(stoppingAfter: programTimeBound)
    case "ends-one-where-proc-holds-no-process":
      let program = try Running(["sleep", "300"], output: .ofThisProcess, errors: .ofThisProcess)
      // its cleanup starts a program, which the empty folder does not hold
      let itsRoot = unsafe open("/", O_RDONLY | O_DIRECTORY)
      defer { if unsafe fchdir(itsRoot) != 0 || chroot(".") != 0 { print("still in \(file)") } }
      // by this process, which reads its words in /proc as it begins
      if file == "/dev/null" {
        try run(
          ["mount", "-t", "tmpfs", "none", "/proc"], output: .ofThisProcess, errors: .ofThisProcess)
      } else if unsafe chroot(file) != 0 {
        throw Refused(unsafe "chroot to \(file) failed: \(String(cString: strerror(errno)))")
      }
      print("its number is \(program.pid)")
      do {
        print("it runs as \(try program.processes())")
      } catch {
        print("asked what it runs as: \(error)")
      }
      say(try program.killThenEndWhatItStarted())
      // the empty folder holds no program to start
      if file == "/dev/null" {
        let (end, text) = try attemptInOneLog(
          ["sh", "-c", "echo printed; exec sleep 300"], stoppingAfter: .seconds(1))
        print("it printed \(text)")
        say(end)
      }
    case "asks-one-to-end-with-no-file-left-to-open":
      var program = try Running(
        ["sh", "-c", "sleep 300 & wait"], output: .ofThisProcess, errors: .ofThisProcess,
        endingWithin: timeThatOnlyAFaultTakes)
      // so that its number alone says that the processes could not be read
      try waitForTheFile("the table") { try program.processes().count == 2 }
      print("its number is \(program.pid)")
      let letFilesBeOpened = leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      do {
        print("it runs as \(try program.processes())")
      } catch {
        print("asked what it runs as: \(error)")
      }
      program.askToEnd()
      print("it ended with \(try program.wait(stoppingAfter: timeThatOnlyAFaultTakes))")
    case "ends-one-after-what-it-started-until-no-file-is-left-to-open":
      // the program ends by itself as the one it started has, after the first look, which leaves no file
      let program = try Running(
        [
          // it is there once what it started has a group of its own: one that has none yet is in no look, and runs on after this
          "sh", "-c",
          #"perl -e 'setpgrp(0, 0); open(F, ">$ARGV[0].ready"); close F; exec("sleep", "300")' "$1" & wait $!"#,
          "sh", file,
        ], output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
      try untilReady()
      try waitForTheFile("the table") { try program.processes().count == 2 }
      var letFilesBeOpened: (() -> Void)?
      defer { letFilesBeOpened?() }
      say(
        try program.endWhatItStartedThenItself { _ in
          if letFilesBeOpened == nil { letFilesBeOpened = leaveNoFileToOpen() }
          return true
        })
    case "lets-go-of-one-that-leaves-what-nobody-waits-for":
      try takeWhatLosesItsParentAsTheFirstProcessOfAContainerDoes()
      let child =
        (words.dropFirst(2).first ?? "")
        + #"; open(F, ">$ARGV[0].ready"); close F; exec("sleep", "300")"#
      let program = try Running(
        ["sh", "-c", #"perl -e "$1" "$2" & wait"#, "sh", child, file], output: .ofThisProcess,
        errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
      try untilReady()
      _ = consume program
    case "ends-one-that-left-an-ended-process-in-its-group":
      try takeWhatLosesItsParentAsTheFirstProcessOfAContainerDoes()
      let leaving =
        #"defined(my $child = fork) or exit 5; if ($child) { open(F, ">$ARGV[0]"); print F $child; close F } exit 0"#
      let program = try Running(
        ["perl", "-e", leaving, file], output: .ofThisProcess, errors: .ofThisProcess,
        endingWithin: .zero)
      try holdUntilItHasEnded(program.pid)
      guard let child = Int32(try String(contentsOfFile: file, encoding: .utf8)) else {
        throw Refused("\(file) holds no number of a process")
      }
      // a child of this process by now, which leaves it as it is
      try holdUntilItHasEnded(child)
      try raiseSIGINT()
      _ = try program.wait(stoppingAfter: programTimeBound)
    case "runs-on-as-its-main-thread-has-ended":
      _ = signal(SIGTERM, SIG_IGN)
      Thread {
        do {
          try waitForTheFile("/proc/self/stat") {
            (try? String(contentsOfFile: "/proc/self/stat", encoding: .utf8))?.contains(") Z ")
              == true
          }
          try Data("\(getpid())".utf8).write(to: URL(fileURLWithPath: file), options: .atomic)
          sleep(300)
        } catch {
          print("its main thread has not ended: \(error)")
        }
        exit(5)
      }.start()
      // not dispatchMain(), which on Linux keeps the main thread asleep
      pthread_exit(nil)
  #endif
  default: throw Refused("no such place: \(place)")
  }
  print("the work went on")
}

do {
  try work()
} catch {
  // each place of such a name does what it does with no file left to open
  if place.contains("left-to-open") { sayWhyTheProcessesWereNotRead(error) }
  print("refused: \(error)")
}
// the cleanup of every place, which most reach after a signal
try? run(
  ["echo", "cleaned up"], output: .ofThisProcess, errors: .ofThisProcess,
  stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
exit(interruptingSignal.map { 128 + $0 } ?? 0)
