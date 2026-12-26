import Foundation
import ProcessRunner
import SharedByTheTests
import SignalsAtTheStart
import Synchronization

/// Package.swift says why it is a process of its own. Its output and its errors are files, as each test starts it, so a
/// program that a place leaves running holds no pipe of `swift test` open.
let place: Place
do {
  place = try Place(words: Array(CommandLine.arguments.dropFirst()))
} catch {
  print("refused: \(error)")
  exit(2)
}

/// The looks of 10 milliseconds each that `timeThatOnlyAFaultTakes` has. Made here, as the handler looks too.
let looksThatOnlyAFaultTakes = Int(timeThatOnlyAFaultTakes / .milliseconds(10))

/// By the system alone, as the report calls it in the signal handler.
private func write(_ text: StaticString) {
  #if canImport(Darwin)
    _ = unsafe Darwin.write(STDOUT_FILENO, text.utf8Start, text.utf8CodeUnitCount)
  #else
    _ = unsafe Glibc.write(STDOUT_FILENO, text.utf8Start, text.utf8CodeUnitCount)
  #endif
}

/// Whether the handler takes its time, for the main thread to go on while the programs are not asked to end yet.
let isHandledSlowly =
  switch place {
  case .endsAsTheSignalComes, .refusedAsTheSignalComes,
    .refusedAsTheSignalComesWithNoFileLeftToOpen,
    .asksAsTheSignalComesWithNoFileLeftToOpen, .askedHowItEndedAsTheSignalComes,
    .aSignalComesAsTheOtherGroupOfOneThatIsEndedEnds:
    true
  default: false
  }

/// For the handler, which says of a signal that came that the place does not name it: one that the program sends is raised by nothing
/// here. Made here, as the handler may not allocate, nor make a static value of another module.
let missesASignalItNeeds = Place.missesASignalItNeeds
/// Each of `signalsItNeeds` as the bit of its number, made here for the same.
let signalsItNeedsAsBits = place.signalsItNeeds.reduce(Int32(0)) { $0 | (1 << $1.number) }

/// In the signal handler, by the system alone, by each report that a place gives. Of the one place that gives none,
/// `withNoReport`, nothing says it.
func sayWhereThePlaceMisses(_ signal: Int32) {
  if signalsItNeedsAsBits & (1 << signal) == 0 { write(missesASignalItNeeds) }
}

/// In milliseconds since `beginningOfThisProcess`, rounded down, so that no time after it is taken for shorter than it was. By the clock
/// that the library counts a program's time to end by. Both are made here, as the handler may not allocate.
let timeOfTheFirstSignal = Atomic<Int64>(-1)
let beginningOfThisProcess = ContinuousClock.now

/// In whole milliseconds, in the signal handler too.
func timeSinceTheBeginning() -> Int64 {
  let (seconds, attoseconds) = (ContinuousClock.now - beginningOfThisProcess).components
  return seconds * 1_000 + attoseconds / 1_000_000_000_000_000
}

/// How long the call that met the signal took from then on.
func sayTheTimeSinceTheSignal() {
  let came = timeOfTheFirstSignal.load(ordering: .sequentiallyConsistent)
  if came == -1 { return }
  print("the call was over \(timeSinceTheBeginning() - came) ms after the signal came")
}

/// Whether the handler of the first signal raises another, so that this comes before the library has any time for the program run
/// out. Made here, as the handler may not allocate.
let isASecondRaisedInTheHandler =
  if case .twiceAsATextIsPrinted = place { true } else { false }

/// Set in the handler of a second signal that ends this process, before that kills the programs.
let hasASecondSignalCome = Atomic<Bool>(false)

/// For the main thread, once its call is over that waits for what such a signal kills, where that is raised on another thread. The
/// handler kills first and has the signal end this process after that, so the call may be over between the two, and this process would
/// clean up and end with a status of its own. Where no second signal has come it returns at once, and the test tells by the end.
func holdUntilASecondSignalThatHasComeEndsThisProcess() {
  if !hasASecondSignalCome.load(ordering: .sequentiallyConsistent) { return }
  for _ in 0..<looksThatOnlyAFaultTakes { usleep(10_000) }
  print("the second signal has not ended this process")
}

/// Whether the handler says that `came` is over.
let isItsEndToldInTheHandler =
  switch place {
  case .askedHowItEndedAsTheSignalComes, .aSignalComesAsTheOtherGroupOfOneThatIsEndedEnds: true
  default: false
  }

/// The file that `came` makes as it begins, for a program that is to end while it runs. Made here, as the handler may not allocate.
nonisolated(unsafe) let pathOfCame: UnsafeMutablePointer<CChar>? =
  switch place {
  case .aSignalComesAsTheOtherGroupOfOneThatIsEndedEnds(let file),
    .aSignalComesAsOneThatStartedAGroupIsEnded(let file):
    unsafe strdup("\(file).came")
  default: nil
  }

/// The file that `came` holds for, so that the handler goes on to ask the programs to end only once it is there: the one that the
/// program of the place writes once it takes its signals, or the one that a group writes as it is sent one. Made here, as the handler
/// may not allocate.
nonisolated(unsafe) let pathThatCameHoldsFor: UnsafeMutablePointer<CChar>? =
  switch place {
  case .cleanupAsTheSignalComes(let file): unsafe strdup("\(file).ready")
  case .aSignalComesAsOneThatStartedAGroupIsEnded(let file): unsafe strdup(file)
  default: nil
  }

/// In the signal handler, by the system alone: for `timeThatOnlyAFaultTakes` at the most.
func holdUntilThereIs(_ path: UnsafeMutablePointer<CChar>) {
  for _ in 0..<looksThatOnlyAFaultTakes {
    if unsafe access(path, F_OK) == 0 { return }
    usleep(10_000)
  }
  write("the file that came holds for was not there as the handler had to go on\n")
}

#if os(Linux)
  /// Whether the handler, on another thread, takes the end of the place's program as the main thread holds for it.
  let isTheEndTakenInTheHandler =
    if case .waitedForElsewhereAsItIsKilledFirst = place { true } else { false }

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

let isReportGiven = if case .withNoReport = place { false } else { true }
if isReportGiven {
  unsafe setSignalReport(
    SignalReport(
      came: { signal, isFirst, _ in
        if isFirst {
          timeOfTheFirstSignal.store(timeSinceTheBeginning(), ordering: .sequentiallyConsistent)
        }
        if !isFirst { hasASecondSignalCome.store(true, ordering: .sequentiallyConsistent) }
        write(isFirst ? "came first\n" : "came again\n")
        sayWhereThePlaceMisses(signal)
        if let path = unsafe pathOfCame { close(unsafe open(path, O_WRONLY | O_CREAT, 0o600)) }
        if isHandledSlowly { usleep(500_000) }
        if let path = unsafe pathThatCameHoldsFor { unsafe holdUntilThereIs(path) }
        #if os(Linux)
          if isTheEndTakenInTheHandler { takeTheEndOnceTheMainThreadHolds() }
        #endif
        if isItsEndToldInTheHandler { write("came is over\n") }
      },
      programsSignaled: { _, isFirst in
        write(isFirst ? "programs signaled first\n" : "programs signaled again\n")
        // it waits until this handler returns, and comes before the thread goes on
        if isFirst, isASecondRaisedInTheHandler { raise(SIGINT) }
      },
      ended: {
        // at once, as what is printed is held until the next start: the handler writes at once too
        if unsafe pathOfCame != nil { write("ended is called\n") }
        let (end, mayStillRun) = (
          $0.end.map { "\($0)" } ?? "an end not known", $0.mayStillRun.map { "\($0)" } ?? "nothing"
        )
        print("ended \($0.words) with \(end), killed \($0.isKilled), may still run: \(mayStillRun)")
        switch place {
        case .ignored, .ignoredInAWaitOfNoTime: print("its time to end was \($0.timeToEnd)")
        default: break
        }
        startInTheEndedOfTheReport()
      }))
}

/// What the report of `givesASecondReport` was told: which signal came, by its first two functions, who sent it, and which program
/// ended for it.
let signalThatCame = Atomic<Int32>(0)
let signalOfTheProgramsSignaled = Atomic<Int32>(0)
let senderOfTheSignal = Atomic<Int32>(0)
let programThatEnded = Atomic<Int32>(0)

func giveASecondReport() {
  unsafe setSignalReport(
    SignalReport(
      came: { signal, _, info in
        signalThatCame.store(signal, ordering: .sequentiallyConsistent)
        #if canImport(Darwin)
          let sender = unsafe info?.pointee.si_pid
        #else
          let sender = unsafe info?.pointee._sifields._kill.si_pid
        #endif
        senderOfTheSignal.store(sender ?? -1, ordering: .sequentiallyConsistent)
        write("came to the second\n")
        sayWhereThePlaceMisses(signal)
      },
      programsSignaled: { signal, _ in
        signalOfTheProgramsSignaled.store(signal, ordering: .sequentiallyConsistent)
        write("programs signaled to the second\n")
      },
      ended: {
        programThatEnded.store($0.pid, ordering: .sequentiallyConsistent)
        print("ended to the second")
      }))
}

/// Its trap says that the signal reached it.
let trapping = """
  trap 'echo forwarded > "$1"; exit 1' INT
  : > "$1.ready"
  [ "$2" = asks ] && kill -INT $PPID
  \(runningInAShell)
  """

/// Takes a signal as a program that uses this library does: it cleans up at the first and ends at once at a second.
let cleaningUp = """
  trap 'trap - INT TERM; [ "$2" = asks ] && kill -INT $PPID; sleep 0.3; echo cleaned > "$1"; exit 0' INT TERM
  : > "$1.ready"
  \(runningInAShell)
  """

/// Ignores the signal of its second word, as one started by nohup does a SIGHUP and one that reads the error of its
/// writes a SIGPIPE, and cleans up at SIGTERM.
let ignoringTheSignalAndCleaningUpAtSIGTERM = """
  trap '' "$2"
  trap 'echo cleaned > "$1"; exit 0' TERM
  : > "$1.ready"
  \(runningInAShell)
  """

/// Cleans up at a signal, and is done with that only once it finds the file that says so.
let cleaningUpOnceAFileIsThere = """
  trap '\(holdingInAShell(untilThereIs: #""$1.may-end""#))
    echo cleaned > "$1"; exit 0' INT TERM
  : > "$1.ready"
  \(runningInAShell)
  """

/// Writes each signal it is sent and goes on, so that a second one is seen, and so that a file never made says that none
/// was sent. It ends with 4 once it finds the file that `letItEnd` makes, and with 5 after `secondsThatAProgramRuns` without it, so that
/// one left running ends. In perl, as a shell that waits for a program takes a SIGINT by how that one ended.
let writingItsSignals = #"""
  for my $name ("INT", "TERM", "HUP", "PIPE") {
    $SIG{$name} = sub { open(F, ">>$ARGV[0]"); print F "$name\n"; close F };
  }
  my $end = time + \#(secondsThatAProgramRuns);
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

/// Runs the program of its first word, in perl, on the file of its second, in a group of its own, and ends at any signal, at a SIGTERM
/// too where it began with that ignored.
let startingAnotherGroupAndEndingAtASignal = #"""
  my ($program, $file) = @ARGV;
  # before the fork, as the group may say that it is ready before this one goes on, and a SIGTERM that is ignored then is lost. The
  # group sets what it does at each signal itself
  $SIG{TERM} = "DEFAULT";
  defined(my $child = fork) or exit 5;
  if ($child == 0) { setpgrp(0, 0); exec("perl", "-e", $program, $file) or exit 5 }
  sleep \#(secondsThatAProgramRuns);
  """#

/// Runs the program of its first word, in perl, on the file of its second, in a group of its own. At a SIGTERM it makes `<file>.asked`,
/// and ends once it finds the file that `came` makes, or with 5 after `secondsThatAProgramRuns`.
let startingAnotherGroupAndEndingAsCameRuns = #"""
  my ($program, $file) = @ARGV;
  my $end = time + \#(secondsThatAProgramRuns);
  # before the fork, as the group may say that it is ready before this one goes on
  $SIG{TERM} = sub {
    open(F, ">$file.asked"); close F;
    until (-e "$file.came") { exit 5 if time > $end; select(undef, undef, undef, 0.01) }
    exit 0;
  };
  defined(my $child = fork) or exit 5;
  if ($child == 0) { setpgrp(0, 0); exec("perl", "-e", $program, $file) or exit 5 }
  while (time <= $end) { select(undef, undef, undef, 0.05) }
  exit 5;
  """#

/// Writes that it was asked by SIGTERM, and ends once it finds the file that `came` makes, or with 5 after `secondsThatAProgramRuns`.
let endingAsCameRuns = #"""
  my $end = time + \#(secondsThatAProgramRuns);
  $SIG{TERM} = sub {
    open(F, ">$ARGV[0]"); print F "TERM\n"; close F;
    until (-e "$ARGV[0].came") { exit 5 if time > $end; select(undef, undef, undef, 0.01) }
    exit 0;
  };
  open(F, ">$ARGV[0].ready"); close F;
  while (time <= $end) { select(undef, undef, undef, 0.05) }
  exit 5;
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
  sleep \#(secondsThatAProgramRuns);
  """#

/// Starts one in its group and one in a group of its own, which write their numbers beside the file of the first word, and run on. The
/// second word is a `CallWhoseProgramsEndIsTaken`, by which each does what `waitedForElsewhereOnceTheCallHasSentASignal` says.
let leavingOneInItsGroupAndOneInAnother = #"""
  my ($file, $call) = @ARGV;
  my $end = time + \#(secondsThatAProgramRuns);
  sub made { open(F, ">$_[0].part"); print F $$; close F; rename("$_[0].part", $_[0]) }
  sub runs { while (time <= $end) { select(undef, undef, undef, 0.05) } exit 5 }
  # before either says that it is there
  $SIG{TERM} = sub { kill("INT", getppid()); exit 0 } if $call eq "waitAsASignalComes";
  $SIG{INT} = "IGNORE";
  defined(my $inItsGroup = fork) or exit 5;
  if (!$inItsGroup) { $SIG{TERM} = "IGNORE"; made("$file.in-its-group"); runs() }
  defined(my $inAnother = fork) or exit 5;
  if (!$inAnother) {
    setpgrp(0, 0);
    $SIG{TERM} = $call eq "endWhatItStartedThenItself" ? sub { made("$file.asked") } : "DEFAULT";
    made("$file.in-another");
    runs();
  }
  while (time <= $end) {
    exit 0 if -e "$file.asked";
    select(undef, undef, undef, 0.01);
  }
  exit 5;
  """#

/// From now until what this gives is called, the system takes the end of each child by itself as that ends, and this process has none to
/// wait for: so no look of the library's finds a child that has ended and is not waited for, on Linux as on macOS. That is as where a
/// wait of this process's own took the end before the look.
func haveTheSystemTakeTheEndOfEachChild() -> () -> Void {
  signal(SIGCHLD, SIG_IGN)
  return { signal(SIGCHLD, SIG_DFL) }
}

func waitedForElsewhereOnceTheCallHasSentASignal(
  _ call: CallWhoseProgramsEndIsTaken, beside file: String
) throws {
  // a time that no call is to wait out: each throws as soon as the end is taken
  let program = try Running(
    ["perl", "-e", leavingOneInItsGroupAndOneInAnother, file, call.rawValue],
    output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
  try untilItHoldsText("\(file).in-its-group")
  try untilItHoldsText("\(file).in-another")
  print("its number is \(program.pid)")
  if call == .killThenEndWhatItStartedAfterASignal { raiseSignal(.int) }
  // after the start, which is refused where this process ignores SIGCHLD
  let leaveThemToTheLibrary = haveTheSystemTakeTheEndOfEachChild()
  // the cleanup starts a program
  defer { leaveThemToTheLibrary() }
  do {
    switch call {
    case .end: say(try program.end())
    case .waitPastItsBound, .waitAsASignalComes:
      say(try program.wait(stoppingAfter: .milliseconds(1)))
    case .killThenEndWhatItStarted, .killThenEndWhatItStartedAfterASignal:
      say(try program.killThenEndWhatItStarted())
    case .endWhatItStartedThenItself: say(try program.endWhatItStartedThenItself())
    case .letGo: _ = consume program
    }
  } catch let refused as Refused {
    sayTheEnd(of: refused)
    print("it is sent nothing any more: \(refused.mayStillRun?.isEndTakenElsewhere == true)")
    throw refused
  }
}

/// The program has no time to end, and says by a file that it ignores what asks it to: so its SIGKILL is what ends it, and the system takes
/// its end only after that was sent.
func waitedForElsewhereOnceItIsKilledForItsTime(_ file: String, isAfterASignal: Bool) throws {
  let program = try Running(
    ["sh", "-c", #"trap "" TERM INT; : > "$1.ready"; shift; exec "$@""#, "sh", file] + sleeping,
    output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .zero)
  try untilReady(beside: file)
  print("its number is \(program.pid)")
  if isAfterASignal { raiseSignal(.int) }
  // after the start, and given back before the cleanup, as in `waitedForElsewhereOnceTheCallHasSentASignal`
  let leaveThemToTheLibrary = haveTheSystemTakeTheEndOfEachChild()
  defer { leaveThemToTheLibrary() }
  say(try program.end())
}

/// Lets a program that writes its signals end once it has written what it was sent, so that nothing hangs on how long that
/// takes.
func letItEndOnceItHoldsText(_ file: String) {
  Thread {
    do {
      try untilItHoldsText(file)
      try letItEnd(beside: file)
    } catch {
      print("it was sent nothing: \(error)")
      // so that the place ends by itself, with this printed, before the test stops it
      do { try letItEnd(beside: file) } catch { print("it is not let end: \(error)") }
    }
  }.start()
}

func letItEnd(beside file: String) throws {
  try Data().write(to: URL(fileURLWithPath: "\(file).may-end"))
}

/// It ends with 0 once it finds the file that `letItEnd` makes, so a signal raised before that comes while it runs, and with
/// 5 after `secondsThatAProgramRuns` without it, so that one left running ends.
func runningUntilItIsLetEnd(beside file: String) -> [String] {
  ["sh", "-c", holdingInAShell(untilThereIs: #""$1.may-end""#), "sh", file]
}

/// Its file is there once it ran.
func writing(to file: String) -> [String] { ["sh", "-c", #"echo ran > "$1""#, "sh", file] }

/// For the two places that start a program there: on the thread of the wait that ended the first.
func startInTheEndedOfTheReport() {
  do {
    switch place {
    case .startsInTheEndedOfItsReport(let file):
      try run(writing(to: file), output: .ofThisProcess, errors: .ofThisProcess)
    case .startsInTheEndedOfItsReportAsCleanup(let file):
      try run(
        writing(to: file), output: .ofThisProcess, errors: .ofThisProcess,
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

/// Holds until `isSo` gives true, for what is waited for that is not a file's being there (`waitForFile`): `what` says it, for
/// the refusal after `timeThatOnlyAFaultTakes`.
func holdUntilSo(_ what: String, _ isSo: () throws -> Bool) throws {
  try waitUntil(isSo) {
    "after \(timeThatOnlyAFaultTakes) it is still not so that \(what): look at the program of \(place)"
  }
}

func untilReady(beside file: String) throws { try waitForFile("\(file).ready") }

/// The file is there before what is written into it is.
func untilItHoldsText(_ file: String) throws {
  try holdUntilSo("\(file) holds text") {
    (try? String(contentsOfFile: file, encoding: .utf8))?.isEmpty == false
  }
}

/// Asked once, for every place, before it starts anything: where a signal that it needs is not taken, the place would wait for it, as
/// `.group` until the test stops it, or end with nothing said of a signal that never came. One that is ignored would be left so
/// whatever the library does, too, and is ignored in each program.
func refuseWhereASignalThatThePlaceNeedsIsNotTaken() throws {
  for signal in place.signalsItNeeds where signalWasIgnoredWhenTheProcessBegan(signal.number) != 0 {
    throw Refused(
      "SIG\(signal.rawValue) was ignored as this process began, so the library does not take it. nohup leaves SIGHUP (\(SIGHUP)) so, "
        + "and a shell without job control SIGINT (\(SIGINT)) for what it starts by &: start the tests in the foreground, and "
        + "not by nohup. systemd leaves SIGPIPE (\(SIGPIPE)) so for a service: write IgnoreSIGPIPE=no in its unit. "
        + "Otherwise what started this process ignored it: look there."
    )
  }
}

/// On the thread that calls it, which goes on once the signal is handled. Every signal that a place raises is raised by this, which
/// ends the process at one that the place does not say it needs: nothing else would tell that `signalsItNeeds` lacks it. But for the
/// second of `isASecondRaisedInTheHandler`, which the signal handler raises by the system alone: this reads the place and may make a text,
/// which allocates. The report says of that one where it is missing.
func raiseSignal(_ signal: SignalToEnd) {
  guard place.signalsItNeeds.contains(signal) else {
    fatalError(
      "\(place) raises SIG\(signal.rawValue): add it to that place in Place.signalsItNeeds")
  }
  raise(signal.number)
}

/// Raises the signal once `isTime` says so, on a thread of its own, which alone takes it: the main thread, that starts
/// and waits for the program, goes on while it is handled.
func interruptOnAThreadOfItsOwn(
  by signal: SignalToEnd = .int,
  when isTime: @escaping @Sendable () -> Bool = { true },
  then after: @escaping @Sendable () -> Void = {}
) {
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
    raiseSignal(signal)
    after()
  }.start()
}

func pipesOfAStart(beside file: String) throws -> (input: String, output: String) {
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

/// Opens the pipe to write once something has it open to read, which the start of a program that is to read it does. False,
/// with nothing opened, once `isRefused`: that start was refused, and no reader comes.
func openOnceItIsRead(_ input: String, unless isRefused: borrowing Atomic<Bool>) -> Bool {
  while unsafe open(input, O_WRONLY | O_NONBLOCK) == -1 {
    if isRefused.load(ordering: .sequentiallyConsistent) { return false }
    usleep(1_000)
  }
  return true
}

/// Begins the start of another program on a thread of its own, and returns once that is under way. It goes on as
/// `letAStartGoOn` says, once `programEnded` is signalled. `otherEnded` is once the other program has ended.
func holdAnotherStartUntilTheProgramHasEnded(beside file: String) throws -> (
  otherEnded: DispatchSemaphore, programEnded: DispatchSemaphore
) {
  let (input, output) = try pipesOfAStart(beside: file)
  let otherEnded = DispatchSemaphore(value: 0)
  let isRefused = Atomic<Bool>(false)
  Thread {
    do {
      _ = try Running(["true"], input: input, output: .file(output), errors: .ofThisProcess).wait(
        stoppingAfter: programTimeBound)
    } catch {
      print("the other start: \(error)")
      isRefused.store(true, ordering: .sequentiallyConsistent)
    }
    otherEnded.signal()
  }.start()
  guard openOnceItIsRead(input, unless: isRefused) else {
    throw Refused("the other start was refused before it opened its input")
  }
  let programEnded = DispatchSemaphore(value: 0)
  letAStartGoOn(ofTheOutput: output, once: programEnded) { isInTime in
    print(isInTime ? "it ended during the other start" : "the other start had to end first")
  }
  return (otherEnded, programEnded)
}

/// The files of a program whose start a signal comes during: the system opens a program's files as it starts it, and a
/// pipe with a name once its other end is opened too, so the start is under way once the input opens, and until the
/// output is.
func signalDuringTheStartOfAProgramOfFiles(beside file: String, by signal: SignalToEnd) throws -> (
  input: String, output: String
) {
  let (input, output) = try pipesOfAStart(beside: file)
  try handleSignals()
  let isHandled = DispatchSemaphore(value: 0)
  interruptOnAThreadOfItsOwn(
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
  // it is read and left, so that the library's wait takes the child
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

/// None but `left`, for a call that opens files of its own before its program is started. Gives what lets files be opened again,
/// or ends this process with what the system says where that cannot be done.
func leaveNoFileToOpen(but left: Int = 0) throws -> () -> Void {
  // the numbers a start names, its three files and the first it closes: under a limit below them it is refused as it is
  // prepared, before it looks for a signal, so they are allowed and each is taken
  let putBack = try LimitOfThisProcess.ofOpenFiles.lower(to: 4 + left)
  var taken: [Int32] = []
  while case let descriptor = unsafe open("/dev/null", O_RDONLY), descriptor != -1 {
    taken.append(descriptor)
  }
  for _ in 0..<left { if let descriptor = taken.popLast() { close(descriptor) } }
  return { [taken] in
    for descriptor in taken { close(descriptor) }
    // in a defer, where nothing can be thrown
    do { try putBack() } catch {
      print("\(error)")
      exit(1)
    }
  }
}

func withNoFileLeftToOpen(but left: Int = 0, _ work: () throws -> Void) throws {
  let letFilesBeOpened = try leaveNoFileToOpen(but: left)
  // the cleanup's program opens files again
  defer { letFilesBeOpened() }
  try work()
}

/// Of this process, as the call gives or refuses what its program printed: as many MiB to its output and to its errors, in
/// lines of `byte` and by turns, before it ends with the status.
func sayThePeakOfMemory(
  of call: CallThatGivesText, mebibytesOfOutput: Int, mebibytesOfErrors: Int, status: Int,
  byte: UInt8
) throws {
  let itsWords = [
    "perl", "-e",
    #"$_ = (chr($ARGV[3]) x 1023 . "\n") x 1024; "#
      + #"for my $i (1 .. $ARGV[0] + $ARGV[1]) { print if $i <= $ARGV[0]; print STDERR if $i <= $ARGV[1] } exit $ARGV[2]"#,
    "\(mebibytesOfOutput)", "\(mebibytesOfErrors)", "\(status)", "\(byte)",
  ]
  do {
    print("it gave \(try call.countsOfBytes(of: itsWords)) bytes")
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

/// By the call, of a program that prints to its errors, or into the one log of both, and ends with the status. Once the program
/// has printed, the descriptor that the library has of the file that it `printsInto` is one that may not be read.
func readBackByADescriptorThatIsNotOpenForThat(
  _ file: String, by call: CallThatGivesText, endingWith status: Int,
  writingThePathOfItsFolder: String, printsInto: FileOfAText, descriptor: DescriptorThatIsNotRead,
  removesItsFolder: Bool
) throws {
  let itsWords = [
    "sh", "-c",
    #"perl -e "$3" "$1.folder" || exit 6; "#
      + #"echo printed >&2; : > "$1.ready"; \#(holdingInAShell(untilThereIs: #""$1.may-end""#)); "#
      + (removesItsFolder ? #"rm -r "$(cat "$1.folder")" || exit 7; "# : "") + #"exit "$2""#,
    "sh", file, "\(status)", writingThePathOfItsFolder,
  ]
  print("its words are \(Running.firstWords(of: itsWords))")
  Thread {
    do {
      try untilReady(beside: file)
      let folder = try String(contentsOfFile: "\(file).folder", encoding: .utf8)
      let itsDescriptor = try descriptorOfThisProcess(of: "\(folder)/\(printsInto)")
      // by its new name, so that no file is opened by the number that is free from then on
      try Data().write(to: URL(fileURLWithPath: "\(file).lets-it-end"))
      switch descriptor {
      case .closed: close(itsDescriptor)
      case .forWriting:
        let another = unsafe open("\(folder)/\(printsInto)", O_WRONLY)
        dup2(another, itsDescriptor)
        close(another)
      }
      unsafe rename("\(file).lets-it-end", "\(file).may-end")
    } catch { print("the descriptor is read: \(error)") }
  }.start()
  try sayWhat(call, givesOf: itsWords)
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

func sayWhat(
  _ call: CallThatGivesText, givesOf itsWords: [String], outputUpTo bytes: Int = programOutputBound
) throws {
  try sayingTheValuesOfItsRefusal {
    print("it gave \(try call.texts(of: itsWords, outputUpTo: bytes))")
  }
}

/// Before the test program says its words. The end is said also where there is none, each other value where it is there.
func sayingTheValuesOfItsRefusal(_ work: () throws -> Void) throws {
  do { try work() } catch let refused as Refused {
    print("the end of its refusal: \(refused.end.map { "\($0)" } ?? "none")")
    if let end = refused.endThatIsNotTheCause { print("the end that is not its cause: \(end)") }
    if let left = refused.folderOfWhatWasPrinted { print("the folder that it leaves: \(left)") }
    throw refused
  }
}

/// It has ended by itself, with the status, by the time that this process first looks at how much it has
/// printed, which is 3000 bytes of the 2000 that it may: it holds this process before it prints (SIGSTOP), and leaves a process
/// that lets it go on once the program has ended.
func sayWhat(_ call: CallThatGivesText, givesOfOnePastItsBoundThatHasEndedWith status: Int) throws {
  let script = #"""
    my ($own, $itself) = (getppid, $$);
    sub holds { for (1 .. 100 * \#(secondsThatAProgramRuns)) { return if `ps -o stat= -p $_[0]` =~ $_[1]; select undef, undef, undef, 0.01 } }
    unless (fork) { holds($itself, qr/Z/); kill CONT => $own; exit 0 }
    kill STOP => $own; holds($own, qr/T/);
    syswrite STDOUT, "x" x 3000;
    exit $ARGV[0];
    """#
  try sayWhat(call, givesOf: ["perl", "-e", script, "\(status)"], outputUpTo: 2000)
}

#if os(Linux)
  /// Its program prints 60 MiB and leaves a process, which makes the file shorter once the call has read some of it: it holds this
  /// process at short intervals (SIGSTOP), and reads in /proc how much that has read by then. It writes to the file
  /// whether it came to that before all was read.
  func giveATextThatIsMadeShorterAsItIsRead(by call: CallThatGivesText, writingTo file: String)
    throws
  {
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
    try sayingTheValuesOfItsRefusal {
      print("it gave \(try call.countsOfBytes(of: ["perl", "-e", script, file])) bytes")
    }
  }
#endif

/// The work begins while the programs are not asked to end yet, where the signal is handled slowly, and no file is left to
/// open until it is handled, however soon the work ends.
func asASignalComesWithNoFileLeftToOpen(_ work: () throws -> Void) throws {
  try handleSignals()
  try withNoFileLeftToOpen {
    let handlerReturned = DispatchSemaphore(value: 0)
    interruptOnAThreadOfItsOwn(then: { handlerReturned.signal() })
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
  /// disk that does not answer. By a thread of its own, as the system knows who traces by the thread. Gives what ends it, by
  /// SIGKILL where nothing has sent it one, and returns once it is over. Refuses where the process cannot be traced.
  func holdAtItsEnd(_ process: pid_t) throws -> () -> Void {
    let ptrace = try ofTheCLibrary("ptrace", as: Ptrace.self)
    // <linux/ptrace.h>, which Swift's Glibc leaves out
    let (seize, goOn, stopAtTheEnd) = (0x4206, 7, 0x40)
    let (isSeized, mayEnd, hasEnded) = (
      DispatchSemaphore(value: 0), DispatchSemaphore(value: 0), DispatchSemaphore(value: 0)
    )
    // 0 where it is traced, else why not
    let notSeized = Atomic<Int32>(0)
    Thread {
      if ptrace(seize, process, 0, stopAtTheEnd) != 0 {
        notSeized.store(errno, ordering: .sequentiallyConsistent)
        isSeized.signal()
        return
      }
      isSeized.signal()
      mayEnd.wait()
      // one that runs on, or is stopped by a signal that it was to be given, would be waited for as long as it runs
      kill(process, SIGKILL)
      // it stops at its end, if it has not by now, and is let go on from each stop. The low byte of the status is 0x7f then
      var status: Int32 = 0
      while unsafe waitpid(process, &status, 0) == process, status & 0xff == 0x7f {
        _ = ptrace(goOn, process, 0, 0)
      }
      hasEnded.signal()
    }.start()
    isSeized.wait()
    let why = notSeized.load(ordering: .sequentiallyConsistent)
    if why != 0 {
      throw Refused(
        "it cannot be traced: \(why): /proc/sys/kernel/yama/ptrace_scope has to be below 2")
    }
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
    func step(_ code: UInt64, value: UInt64, orSkip skipped: UInt64 = 0) -> UInt64 {
      code | skipped << 24 | value << 32
    }
    let steps = [
      step(load, value: 0), step(jumpWhereEqual, value: numberOfKill, orSkip: 3),
      step(load, value: 16),
      step(jumpWhereEqual, value: UInt64(UInt32(bitPattern: -group)), orSkip: 1),
      step(returned, value: 0x0005_0000 | UInt64(EPERM)), step(returned, value: 0x7fff_0000),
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

  func numberOfAProcess(in file: String) throws -> pid_t {
    try untilItHoldsText(file)
    guard let process = pid_t(try String(contentsOfFile: file, encoding: .utf8)) else {
      throw Refused("\(file) holds no number of a process")
    }
    return process
  }

  func endOneWhoseLaterProcessCannotBeEnded(_ file: String) throws {
    let startingAnotherOnceToldTo = #"""
      my $end = time + \#(secondsThatAProgramRuns);
      sub made { open(F, ">$_[0].part"); print F $$; close F; rename("$_[0].part", $_[0]) }
      setpgrp(0, 0);
      made($ARGV[0]);
      until (-e "$ARGV[0].looked-at") { exit 5 if time > $end; select(undef, undef, undef, 0.01) }
      defined(my $child = fork) or exit 5;
      made("$ARGV[0].later") if !$child;
      sleep \#(secondsThatAProgramRuns);
      """#
    let program = try Running(
      ["sh", "-c", #"perl -e "$1" "$2"; exit 4"#, "sh", startingAnotherOnceToldTo, file],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .zero)
    let leader = try numberOfAProcess(in: file)
    var letTheOtherEnd: (() -> Void)?
    defer { letTheOtherEnd?() }
    do {
      // called after the look, which holds the leader alone, and before the group is asked to end
      let end = try program.endWhatItStartedThenItself { process in
        guard process == leader, letTheOtherEnd == nil else { return true }
        do {
          try Data().write(to: URL(fileURLWithPath: "\(file).looked-at"))
          letTheOtherEnd = try holdAtItsEnd(try numberOfAProcess(in: "\(file).later"))
        } catch { print("the later process is not held at its end: \(error)") }
        return true
      }
      print("it ended with \(end)")
    } catch let refused as Refused {
      sayTheGroups(of: refused.mayStillRun)
      sayTheEnd(of: refused)
      throw refused
    }
  }

  /// One process of the program cannot be ended, in the program's own group or in another, or one in each.
  func endOneOfWhichAProcessCannotBeEnded(
    _ which: ProcessThatCannotBeEnded, writingItsNumberTo file: String, in secondsToEnd: Int
  ) throws {
    let isInAnotherGroup =
      which == .anotherGroup || which == .anotherGroupOfAnotherUser || which == .oneOfEachGroup
    let writingItsNumber =
      #"open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]); exec("sleep", "\#(secondsThatAProgramRuns)")"#
    let endingByItself: String? =
      switch which {
      case .ofOneThatHadEnded: "exit 4"
      case .ofOneThatASIGKILLHadEnded: "kill -KILL $$"
      case .ownGroup, .anotherGroup, .anotherGroupOfAnotherUser, .oneOfEachGroup, .afterASignal: nil
      }
    let itsEnd =
      endingByItself.map { #"\#(holdingInAShell(untilThereIs: #""$2""#)); \#($0)"# } ?? "wait"
    let child = (isInAnotherGroup ? "setpgrp(0, 0); " : "") + writingItsNumber
    let another = "\(file).own-group"
    let startingAnother =
      which == .oneOfEachGroup ? #"perl -e "$3" "$4" & "# : ""
    let program = try Running(
      [
        "sh", "-c", #"perl -e "$1" "$2" & "# + startingAnother + itsEnd, "sh", child, file,
        writingItsNumber, another,
      ], output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .seconds(secondsToEnd))
    let process = try numberOfAProcess(in: file)
    print("the program is \(program.pid) and the process \(process)")
    var letItEnd: () -> Void = { kill(process, SIGKILL) }
    if which == .anotherGroupOfAnotherUser {
      try refuseThisThreadEachSignal(toTheGroup: process)
    } else {
      letItEnd = try holdAtItsEnd(process)
    }
    defer { letItEnd() }
    let letTheOtherEnd =
      which == .oneOfEachGroup ? try holdAtItsEnd(try numberOfAProcess(in: another)) : nil
    defer { letTheOtherEnd?() }
    if which == .afterASignal { raiseSignal(.int) }
    if endingByItself != nil { try holdUntilItHasEnded(program.pid) }
    let most = try Running.mostTimeToEnd(endingWithin: .seconds(secondsToEnd))
    let began = ContinuousClock.now
    func sayWhetherItWasGivenItsTimes() {
      let taken = ContinuousClock.now - began
      if which == .oneOfEachGroup {
        print("it was given the most time that an end takes: \(taken >= most)")
      } else {
        let isGiven = taken >= .seconds(secondsToEnd) + .seconds(10)
        print("it was given its time to end and 10 seconds to be over: \(isGiven)")
      }
    }
    do {
      let end =
        endingByItself != nil
        ? try program.end() : try program.wait(stoppingAfter: .milliseconds(100))
      sayWhetherItWasGivenItsTimes()
      if case .stoppedByThisProcess(let stop) = end { sayTheGroups(of: stop.mayStillRun) }
      print("it ended with \(end)")
    } catch let refused as Refused {
      sayWhetherItWasGivenItsTimes()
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
  func holdBackTheEndOfTheProgramOfAnotherPlace(endedBy call: EndOfOneHeldBack, beside file: String)
    throws
  {
    let ptrace = try ofTheCLibrary("ptrace", as: Ptrace.self)
    let other = try Running(
      [CommandLine.arguments[0]]
        + (try Place.goesOnPastAKilledProgramThatIsNotOver(file: file, call: call).words),
      output: .ofThisProcess, errors: .ofThisProcess)
    try untilItHoldsText(file)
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
    try letItEnd(beside: file)
    try waitForFile("\(file).let-go")
    guard waitpid(program, nil, 0) == program else {
      throw Refused("cannot wait for the program that is traced: \(errno)")
    }
    try Data().write(to: URL(fileURLWithPath: "\(file).is-over"))
    print("the other place ended with \(try other.wait(stoppingAfter: timeThatOnlyAFaultTakes))")
  }

  let scoreOfThisProcess = URL(fileURLWithPath: "/proc/self/oom_score_adj")

  /// Starts a program with this process's score at `score`, and has `meanwhile` done on another thread once the start has raised it
  /// and has opened the program's input. The start goes on once that thread opens the output, whose path it is given. What
  /// `meanwhile` gives is done once the start is over. The score as it is then is printed, and of a start that is refused
  /// whether its program is no child of this process any more.
  func startOneOfTheseWords(
    _ itsWords: [String],
    withAScoreOf score: Int = 500, isToEndItself: Bool = false,
    beside file: String, endingWithin grace: Duration = timeThatOnlyAFaultTakes,
    and meanwhile: @escaping @Sendable (_ output: String) throws -> () -> Void
  ) throws {
    try Data("\(score)".utf8).write(to: scoreOfThisProcess)
    let (input, output) = try pipesOfAStart(beside: file)
    let (isOver, isDone) = (DispatchSemaphore(value: 0), DispatchSemaphore(value: 0))
    let isRefused = Atomic<Bool>(false)
    Thread {
      // of a start that is refused before this, the catch below says why
      guard openOnceItIsRead(input, unless: isRefused) else {
        isDone.signal()
        return
      }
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
      do {
        let score = try String(contentsOf: scoreOfThisProcess, encoding: .utf8)
        print("the score is \(score.split(separator: "\n").joined())")
      } catch { print("the score is not read: \(error)") }
    }
    do {
      defer { isOver.signal() }
      let program = try Running(
        itsWords, input: input, output: .file(output), errors: .ofThisProcess, endingWithin: grace)
      // one that a fault leaves running is stopped at once
      print(
        "the program ended with \(isToEndItself ? try program.wait(stoppingAfter: timeThatOnlyAFaultTakes) : try program.end())"
      )
    } catch {
      isRefused.store(true, ordering: .sequentiallyConsistent)
      print("no child is left: \(waitpid(-1, nil, WNOHANG) == -1 && errno == ECHILD)")
      print("its number is \(getpid())")
      if let refused = error as? Refused {
        sayTheEnd(of: refused)
        print("its end is taken elsewhere: \(refused.mayStillRun?.isEndTakenElsewhere == true)")
        sayWhetherItsProgramRan(refused)
      }
      throw error
    }
  }

  /// By the value alone, of the refusal and of it with other words.
  func sayWhetherItsProgramRan(_ refused: Refused) {
    let reworded = refused.replacingDescription(with: "other words")
    print(
      "its program ran: \(refused.isOfAStartWhoseProgramRan), and with other words: \(reworded.isOfAStartWhoseProgramRan)"
    )
  }

  /// Has `attempt` start the script, in perl, with the file as its first word. The start holds until something opens the program's input,
  /// which another thread does once the start has raised the score and is kept from writing it back; the start goes on from the write
  /// only once the program has ended by itself, and is refused then.
  func attemptOneWhoseScoreCannotBeWrittenBack(beside file: String, script: String) throws {
    _ = signal(SIGPIPE, SIG_IGN)
    // it was itself started with the score that a start raises
    try Data("500".utf8).write(to: scoreOfThisProcess)
    let input = try pipesOfAStart(beside: file).input
    let isDone = DispatchSemaphore(value: 0)
    let isRefused = Atomic<Bool>(false)
    Thread {
      do {
        try holdUntilSo("a start has raised the score, or is refused") {
          try isRefused.load(ordering: .sequentiallyConsistent)
            || String(contentsOf: scoreOfThisProcess, encoding: .utf8) == "900\n"
        }
        // of a start that was refused with no score raised, what called it says why
        if isRefused.load(ordering: .sequentiallyConsistent) {
          isDone.signal()
          return
        }
        let closeTheReader = try haveTheScoreWaitToBeWrittenBack()
        defer { closeTheReader() }
        // the start has the program open it, before or after this
        if openOnceItIsRead(input, unless: isRefused) {
          // the one child of this process, which is left to be waited for
          var end = unsafe siginfo_t()
          let status = unsafe waitid(P_ALL, 0, &end, WEXITED | WNOWAIT)
          if status != 0 { print("the program was not waited for: \(errno)") }
        }
      } catch {
        print("meanwhile: \(error)")
        _ = openOnceItIsRead(input, unless: isRefused)
      }
      isDone.signal()
    }.start()
    defer { isDone.wait() }
    do { print("it gave \(try attempt(["perl", "-e", script, file], input: input))") } catch {
      isRefused.store(true, ordering: .sequentiallyConsistent)
      if let refused = error as? Refused {
        sayTheEnd(of: refused)
        sayWhetherItsProgramRan(refused)
        print("a folder is left: \(refused.folderOfWhatWasPrinted != nil)")
      }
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

  /// That descriptor is one of a pipe that is full from then on: what is written by it waits until what this gives
  /// is called, which closes the reader, and is refused then. SIGPIPE is to be ignored.
  func haveTheScoreWaitToBeWrittenBack() throws -> () -> Void {
    guard let descriptor = try descriptorOfTheScore() else {
      throw Refused("the start holds no descriptor of the score")
    }
    var ends: [Int32] = [0, 0]
    guard unsafe pipe(&ends) == 0 else { throw Refused("no pipe can be made: \(errno)") }
    let (reader, writer) = (ends[0], ends[1])
    _ = fcntl(writer, F_SETFL, O_NONBLOCK)
    let filling = [UInt8](repeating: 0, count: 4096)
    while unsafe write(writer, filling, filling.count) > 0 {}
    while unsafe write(writer, filling, 1) > 0 {}
    _ = fcntl(writer, F_SETFL, 0)
    dup2(writer, descriptor)
    close(writer)
    return { close(reader) }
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

  func goOnPastAKilledProgramThatIsNotOver(endedBy call: EndOfOneHeldBack, beside file: String)
    throws
  {
    let program = try Running(
      sleeping, output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .zero)
    let pid = program.pid
    try Data("\(pid)".utf8).write(to: URL(fileURLWithPath: file), options: .atomic)
    try waitForFile("\(file).may-end")
    let began = ContinuousClock.now
    switch call {
    case .letGo: _ = consume program
    case .endWithNoFileLeftToOpen:
      let letFilesBeOpened = try leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      print("the program \(pid) ended with \(try program.end())")
    case .waitAfterASignal:
      raiseSignal(.int)
      do {
        print("it ended with \(try program.wait(stoppingAfter: timeThatOnlyAFaultTakes))")
      } catch { print("the program \(pid) is refused: \(error)") }
    }
    print("it was given 10 seconds to be over: \(ContinuousClock.now - began >= .seconds(10))")
    try Data().write(to: URL(fileURLWithPath: "\(file).let-go"))
    // nothing of the library is called from here on
    try waitForFile("\(file).is-over")
    try holdUntilSo("no process has the number \(pid)") {
      kill(pid, 0) == -1 && errno == ESRCH
    }
    print("it was waited for with no further call")
  }
#endif

/// Written by a program, as this process would hold it open for writing otherwise.
func writeScriptOfNoInterpreter(to file: String) throws {
  try run(
    ["sh", "-c", #"echo '#!/no-such-folder-of-the-tests/sh' > "$1"; chmod +x "$1""#, "sh", file],
    output: .ofThisProcess, errors: .ofThisProcess)
}

#if os(Linux)
  /// It writes its own number and that of the one it starts, which leads a group of its own, to the file. Its words are
  /// said as a refusal says them.
  func startOneThatStartsAnotherGroup(writingTo file: String) throws -> Running {
    let child =
      #"setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F getppid(), " $$"; close F; "#
      + #"rename("$ARGV[0].part", $ARGV[0]); exec("sleep", "\#(secondsThatAProgramRuns)")"#
    let words = ["sh", "-c", #"perl -e "$1" "$2" & wait"#, "sh", child, file]
    let program = try Running(
      words, output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilItHoldsText(file)
    print("its words are \(Running.firstWords(of: words))")
    return program
  }
#endif

/// As the refusal gives it by its value, in quotes, and as the end does.
func sayWhyTheProcessesWereNotRead(_ error: any Error) {
  let refused = error as? Refused
  sayWhyTheProcessesWereNotRead(refused?.mayStillRun)
  if let notKnown = refused?.whyItsProcessesCannotBeNamed {
    print("why its processes cannot be named: \"\(notKnown.why)\"")
  }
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

func nameAPathReadInThisFolder(of use: PathReadInItsFolder) throws {
  let nowhere = OutputDestination.file("/dev/null")
  let ending = ["sh", "-c", "exit 0"]
  switch use {
  case .program: try run(["./tool"], output: nowhere, errors: nowhere)
  case .programOfBin: try run(["bin/sh", "-c", "exit 0"], output: nowhere, errors: nowhere)
  case .programOfAPATHThatHoldsNone:
    try run(ending, environment: .only(["PATH": "bin"]), output: nowhere, errors: nowhere)
  case .emptyPATH:
    try run(ending, environment: .only(["PATH": ""]), output: nowhere, errors: nowhere)
  case .programOnPath:
    print("it is \(try programOnPath("sh", environment: .only(["PATH": "bin"])))")
  // the system's own "true" prints nothing
  case .programOfThePATH:
    let itsPath = ProgramEnvironment.only(["PATH": "folder:/usr/bin:/bin"])
    print("it says \(try answer(["true"], environment: itsPath))")
  case .programOfAnEmptyEntry:
    let itsPath = ProgramEnvironment.only(["PATH": ":/usr/bin:/bin"])
    print("it says \(try answer(["true"], environment: itsPath))")
    print("and in folder \(try answer(["true"], in: "folder", environment: itsPath))")
  case .programOnPathThatIsThere:
    for path in ["folder:/usr/bin:/bin", ":/usr/bin:/bin"] {
      print("it is \(try programOnPath("true", environment: .only(["PATH": path])))")
    }
    print("it is \(try programOnPath("folder/true"))")
  case .programThatIsALink: print("it says \(try answer(["./link"]))")
  case .emptyInput:
    _ = try Running(ending, input: "", output: nowhere, errors: nowhere)
  case .input:
    let program = try Running(ending, input: "input", output: nowhere, errors: nowhere)
    print("it ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case .output: try run(ending, output: .file("output"), errors: nowhere)
  case .inputByALinkThatEndsInASlash:
    try run(ending, input: "ending-in-a-slash", output: nowhere, errors: nowhere)
  case .outputByALinkThatEndsInDots:
    try run(ending, output: .file("ending-in-dots"), errors: nowhere)
  case .outputByALinkToNothing: try run(ending, output: .file("dangling"), errors: nowhere)
  case .outputThatIsAFolder: try run(ending, output: .file("folder"), errors: nowhere)
  case .outputInAClosedFolder: try run(ending, output: .file("closed/output"), errors: nowhere)
  case .closedFolder: try run(ending, in: "closed", output: nowhere, errors: nowhere)
  case .closedFolderNamedAsAnOption:
    try run(ending, in: "-closed", output: nowhere, errors: nowhere)
  case .folder: try run(ending, in: "folder", output: nowhere, errors: nowhere)
  case .folderInAClosedFolder:
    try run(ending, in: "closed/folder", output: nowhere, errors: nowhere)
  case .programOfNoInterpreter: try run(["./of-none"], output: nowhere, errors: nowhere)
  case .programThatIsATextInAFolder:
    try run(["./text"], in: "folder", output: nowhere, errors: nowhere)
  case .inItsOwnPath:
    try run(
      ["true"], in: FileManager.default.currentDirectoryPath, output: nowhere, errors: nowhere)
  case .noProgramInAFolder:
    try run(["./none"], in: "folder", output: nowhere, errors: nowhere)
  case .programInAFolder: try run(["./tool"], in: "folder", output: nowhere, errors: nowhere)
  case .errorsOfARefusedEnd:
    // a shell there may say that it cannot find where it is
    try run(["false"], output: nowhere, errors: .file("errors"))
  case .programWithNoRightToRun: try startOnceItsRefusalIsMended("./text", by: "./text")
  case .programWithNoRightToRunInAFolderNamedAsAnOption:
    // an interpreter takes a path that begins so for its options
    try startOnceItsRefusalIsMended("-folder/text", by: "./-folder/text")
  #if os(Linux)
    case .temporaryFolder:
      unsafe setenv("TMPDIR", "temporary", 1)
      for call in CallThatGivesText.allCases {
        print("\(call) gives \(try call.texts(of: ["cat", "text"], in: "folder")[0].prefix(4))")
      }
      print("it holds \(try FileManager.default.contentsOfDirectory(atPath: "temporary"))")
    case .temporaryFolderOfOneThatIsLeft:
      unsafe setenv("TMPDIR", "temporary", 1)
      // a folder that may not be read cannot be removed with what it holds
      let script =
        "for made in temporary/*; do mkdir $made/in && : > $made/in/file && chmod 0 $made/in; done"
      do { _ = try attempt(["sh", "-c", script]) } catch let refused as Refused {
        guard let left = refused.folderOfWhatWasPrinted else { throw refused }
        print("it is there: \(FileManager.default.fileExists(atPath: left))")
        print(refused.description.replacing(script, with: "SCRIPT").replacing(left, with: "LEFT"))
        print("LEFT is below: \(left.hasPrefix("temporary/process-runner-"))")
        _ = try answer(["sh", "-c", "chmod -R u+rwx \(left) && rm -rf \(left)"])
      }
      print("it holds \(try FileManager.default.contentsOfDirectory(atPath: "temporary"))")
  #endif
  case .programInAClosedFolder:
    let command = try commandOfTheRefusal(
      of: ["./closed/tool"], matching: #/\((ls -ld .+?) shows /#)
    print("\(command) shows \(try answer(["sh", "-c", command]).prefix(10))")
  }
}

/// Of a program that this process may not run, by the command that the refusal gives. It is started by `path` then, which names the same file.
func startOnceItsRefusalIsMended(_ program: String, by path: String) throws {
  let command = try commandOfTheRefusal(of: [program], matching: #/: (chmod .+?), run as /#)
  // a shell there may say that it cannot find where it is, and give the right all the same: where it fails, its errors are thrown
  _ = try answer(["sh", "-c", command])
  print("once that was run it says \(try answer([path]))")
}

/// Prints the refusal of a start of those words, and gives the command in it, to be run in the folder of this process, as that says.
func commandOfTheRefusal(of words: [String], matching command: Regex<(Substring, Substring)>) throws
  -> String
{
  let nowhere = OutputDestination.file("/dev/null")
  do { try run(words, output: nowhere, errors: nowhere) } catch {
    print("refused: \(error)")
    if let found = "\(error)".firstMatch(of: command) { return String(found.output.1) }
  }
  throw Refused("no command was given for \(words)")
}

func work() throws {
  switch place {
  case .inAWait(let file), .withNoReport(let file):
    _ = try Running(
      ["sh", "-c", trapping, "sh", file, "asks"], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes
    ).wait(stoppingAfter: programTimeBound)
  case .inTheWaitOfRun:
    defer { sayTheTimeSinceTheSignal() }
    try run(sendingSIGINTToItsParent, output: .ofThisProcess, errors: .ofThisProcess)
  case .attemptsOneThatSendsTheSignal(let file, let script):
    defer { sayTheTimeSinceTheSignal() }
    try sayingTheValuesOfItsRefusal {
      print("it gave \(try attempt(["perl", "-e", script, file]))")
    }
  case .looksForAProgramAndWaitsWithNoBoundAfterTheSignal:
    let program = try Running(
      ["sh", "-c", "exit 4"], output: .ofThisProcess, errors: .ofThisProcess,
      atASignal: .runsAsCleanup)
    raiseSignal(.int)
    print("it is \(try programOnPath("sh", environment: .only(["PATH": "/bin"])))")
    say(try program.waitWithNoBound())
  case .givesASecondReport(let signal):
    giveASecondReport()
    // the shell sends it by itself, and starts no other process for that
    let program = try Running(
      ["sh", "-c", "kill -\(signal.rawValue) $PPID; exec sleep \(secondsThatAProgramRuns)"],
      output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    let pid = program.pid
    defer {
      let (came, signaled) = (
        signalThatCame.load(ordering: .sequentiallyConsistent),
        signalOfTheProgramsSignaled.load(ordering: .sequentiallyConsistent)
      )
      print("it was told signal \(came) as that came, and \(signaled) once the programs were asked")
      let sender = senderOfTheSignal.load(ordering: .sequentiallyConsistent)
      let ended = programThatEnded.load(ordering: .sequentiallyConsistent)
      print("the sender is the program: \(sender == pid)")
      print("the one that ended is the program: \(ended == pid)")
    }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .beforeAWait(let file):
    let program = try Running(
      ["sh", "-c", trapping, "sh", file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    raiseSignal(.int)
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .beforeAWaitWithNoBound(let file):
    let program = try Running(
      ["sh", "-c", trapping, "sh", file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    raiseSignal(.int)
    _ = try program.waitWithNoBound()
  case .beforeAWaitForOneThatIgnoresTheSignal(let file, let signal):
    let program = try Running(
      ["sh", "-c", ignoringTheSignalAndCleaningUpAtSIGTERM, "sh", file, signal.rawValue],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    raiseSignal(signal)
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .beforeAWaitForOneThatWritesItsSignals(let file, let signal):
    let program = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: .seconds(1))
    try untilReady(beside: file)
    raiseSignal(signal)
    // a second one sent while the first still waits would be taken as one with it, where both are the same
    try untilItHoldsText(file)
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .beforeAWaitAsTheTerminalIsClosed(let file, let first):
    let program = try Running(
      ["sh", "-c", cleaningUpOnceAFileIsThere, "sh", file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    raiseSignal(first)
    raiseSignal(.hup)
    try letItEnd(beside: file)
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .ignored(let file), .ignoredInAWaitOfNoTime(let file):
    let program = try Running(
      [
        "sh", "-c", #"trap '' INT TERM; : > "$1.ready"; sleep \#(secondsThatAProgramRuns)"#, "sh",
        file,
      ],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .seconds(1))
    try untilReady(beside: file)
    raiseSignal(.int)
    if case .ignored = place {
      _ = try program.wait(stoppingAfter: programTimeBound)
    } else {
      _ = try program.wait(upTo: .zero)
    }
  case .group(let file):
    // a process it leaves behind writes half a second after it
    let late = """
      sh -c ': > "$1.ready"
        \(holdingInAShell(while: #"kill -0 "$2" 2>/dev/null"#))
        sleep 0.5; echo late > "$1"' sh "$1" $$ &
      \(holdingInAShell(untilThereIs: #""$1.ready""#))
      kill -INT $PPID
      wait
      """
    _ = try Running(
      ["sh", "-c", late, "sh", file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes
    ).wait(stoppingAfter: programTimeBound)
  case .otherGroup(let file):
    // the program ignores the signal, so it still runs as the wait looks at what it started
    let script = """
      trap '' INT
      perl -e 'setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]);
        exec("sleep", "\(secondsThatAProgramRuns)")' "$1" &
      \(holdingInAShell(untilThereIs: #""$1""#))
      kill -INT $PPID
      wait
      """
    _ = try Running(
      ["sh", "-c", script, "sh", file], output: .file("/dev/null"), errors: .file("/dev/null"),
      endingWithin: .seconds(1)
    ).wait(stoppingAfter: programTimeBound)
  case .otherGroupOfOneThatEndsAtOnce(let file):
    let script = """
      perl -e 'setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]);
        exec("sleep", "\(secondsThatAProgramRuns)")' "$1" &
      \(holdingInAShell(untilThereIs: #""$1""#))
      : > "$1.ready"
      wait
      """
    let program = try Running(
      ["sh", "-c", script, "sh", file], output: .file("/dev/null"), errors: .file("/dev/null"),
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    let pid = id_t(program.pid)
    raiseSignal(.int)
    // the wait begins once the program has ended, which is not waited for yet
    var end = unsafe siginfo_t()
    guard unsafe waitid(P_PID, pid, &end, WEXITED | WNOWAIT) == 0 else {
      throw Refused("cannot wait for \(pid): \(errno)")
    }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .otherGroupThatWritesItsSignals(let file, let signal, let isOfTheCleanup, let call):
    var program = try Running(
      ["perl", "-e", startingAnotherGroupAndEndingAtASignal, writingItsSignals, file],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes,
      atASignal: isOfTheCleanup ? .runsAsCleanup : .endsAsWork)
    try untilReady(beside: file)
    letItEndOnceItHoldsText(file)
    if call == .askToEndBeforeTheSignal { program.askToEnd() }
    if let signal { raiseSignal(signal) }
    switch call {
    case .end, .askToEndBeforeTheSignal: say(try program.end())
    case .endWhatItStartedThenItself: say(try program.endWhatItStartedThenItself())
    case .killThenEndWhatItStarted: say(try program.killThenEndWhatItStarted())
    }
  case .startsInTheEndedOfItsReport, .startsInTheEndedOfItsReportAsCleanup:
    let program = try Running(
      sleeping, output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    raiseSignal(.int)
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .waitedForElsewhere, .waitedForElsewhereAndEndedAfterWhatItStarted,
    .waitedForElsewhereAndKilledFirst:
    let program = try Running(sleeping, output: .ofThisProcess, errors: .ofThisProcess)
    let pid = program.pid
    raiseSignal(.int)
    // as a process that waits for every child of its own does
    guard waitpid(pid, nil, 0) == pid else {
      throw Refused("cannot wait for \(pid): \(errno)")
    }
    switch place {
    case .waitedForElsewhere: _ = try program.wait(stoppingAfter: programTimeBound)
    case .waitedForElsewhereAndKilledFirst:
      print("its number is \(pid)")
      _ = try program.killThenEndWhatItStarted()
    default: _ = try program.endWhatItStartedThenItself()
    }
  case .waitedForElsewhereOnceTheCallHasSentASignal(let file, let call):
    try waitedForElsewhereOnceTheCallHasSentASignal(call, beside: file)
  case .waitedForElsewhereOnceItIsKilledForItsTime(let file, let isAfterASignal):
    try waitedForElsewhereOnceItIsKilledForItsTime(file, isAfterASignal: isAfterASignal)
  case .aSignalComesAfterOneWasWaitedForElsewhere(let file),
    .twoSignalsComeAfterOneWasWaitedForElsewhere(let file):
    // what it started stays in its group, whose number is the program's still, and writes each signal
    let program = try Running(
      ["sh", "-c", #"perl -e "$1" "$2" & echo $! > "$2.pid""#, "sh", writingItsSignals, file],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .zero)
    try untilReady(beside: file)
    guard waitpid(program.pid, nil, 0) == program.pid else {
      throw Refused("cannot wait for \(program.pid): \(errno)")
    }
    print("its number is \(program.pid)")
    raiseSignal(.int)
    if case .twoSignalsComeAfterOneWasWaitedForElsewhere = place { raiseSignal(.int) }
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
  case .aSecondSignalComesAsWhatOneLeftIsEnded(let file):
    // the program ends at the signal, and what it started takes that and goes on
    let program = try Running(
      ["perl", "-e", startingOneInItsGroup, writingItsSignals, file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    let pid = program.pid
    try untilReady(beside: file)
    Thread {
      // it is waited for by the library alone, once the wait below ends it
      while kill(pid, 0) == 0 || errno != ESRCH { usleep(1_000) }
      do { try untilItHoldsText(file) } catch { print("what it left was sent nothing: \(error)") }
      raiseSignal(.int)
    }.start()
    raiseSignal(.int)
    // it throws for the first
    defer { holdUntilASecondSignalThatHasComeEndsThisProcess() }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .aSignalComesAsWhatAKilledOneLeftIsEnded(let file):
    // what it started is asked by nobody else before its time to end is over
    let program = try Running(
      ["perl", "-e", startingOneInItsGroup, writingItsSignals, file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    let pid = program.pid
    try untilReady(beside: file)
    Thread {
      // it is waited for by the library alone, as the call below ends it
      while kill(pid, 0) == 0 || errno != ESRCH { usleep(1_000) }
      raiseSignal(.int)
      do {
        try untilItHoldsText(file)
        raiseSignal(.int)
      } catch {
        print("what it left was sent nothing: \(error)")
        exit(1)
      }
    }.start()
    defer { holdUntilASecondSignalThatHasComeEndsThisProcess() }
    _ = try program.killThenEndWhatItStarted()
  case .aSignalComesAsTheOtherGroupOfOneThatIsEndedEnds(let file):
    let program = try Running(
      ["perl", "-e", startingAnotherGroupAndEndingAtASignal, endingAsCameRuns, file],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    Thread {
      do { try untilItHoldsText(file) } catch {
        print("the other group was asked nothing: \(error)")
      }
      raiseSignal(.int)
    }.start()
    _ = try program.end()
  case .aSignalComesAsOneThatStartedAGroupIsEnded(let file):
    interruptOnAThreadOfItsOwn(
      by: .hup, when: { FileManager.default.fileExists(atPath: "\(file).asked") })
    let program = try Running(
      ["perl", "-e", startingAnotherGroupAndEndingAsCameRuns, writingItsSignals, file],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    letItEndOnceItHoldsText(file)
    _ = try program.end()
  case .runsOneThatWritesItsSignals(let file):
    // for `endsOneAfterWhatItStartedAsASignalComes`, whose program handles signals as this library does
    _ = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes
    ).wait(stoppingAfter: programTimeBound)
  case .endsOneAfterWhatItStartedAsASignalComes(let file, let when):
    let program = try Running(
      [CommandLine.arguments[0]] + (try Place.runsOneThatWritesItsSignals(file: file).words),
      output: .file("/dev/null"), errors: .file("/dev/null"),
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    // on this thread, and until the program has asked the one it started
    func signalComes() {
      raiseSignal(.int)
      do { try untilItHoldsText(file) } catch { print("it was sent nothing: \(error)") }
      Thread {
        // for one that the library sends it too: a machine that is held for so long just there hides that fault, and fails
        // nothing with the library right
        sleep(1)
        do { try letItEnd(beside: file) } catch { print("it is not let end: \(error)") }
      }.start()
    }
    switch when {
    case .beforeTheFirstLook:
      signalComes()
      _ = try program.endWhatItStartedThenItself()
    case .inTheFirstLook:
      _ = try program.endWhatItStartedThenItself { _ in
        if interruptingSignal == nil { signalComes() }
        return true
      }
    }
  case .noFileLeftToOpen:
    let program = try Running(
      sleeping, output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try withNoFileLeftToOpen { raiseSignal(.int) }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .killedFirstAfterASignalWithNoFileLeftToOpen:
    let program = try Running(sleeping, output: .ofThisProcess, errors: .ofThisProcess)
    try withNoFileLeftToOpen { raiseSignal(.int) }
    try holdUntilItHasEnded(program.pid)
    say(try program.killThenEndWhatItStarted())
  case .refusedAfterASignalWithStillNoFileLeftToOpen(let call):
    let program = try Running(
      sleeping, output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes,
      atASignal: call == .waitForOneOfTheCleanup ? .runsAsCleanup : .endsAsWork)
    print("its number is \(program.pid)")
    let letFilesBeOpened = try leaveNoFileToOpen()
    // the cleanup's program opens files again
    defer { letFilesBeOpened() }
    raiseSignal(.int)
    switch call {
    case .killThenEndWhatItStarted:
      try holdUntilItHasEnded(program.pid)
      say(try program.killThenEndWhatItStarted())
    case .processes: print("it runs as \(try program.processes())")
    case .waitForOneOfTheCleanup:
      say(try program.wait(stoppingAfter: .seconds(1)))
    }
  case .letGoAfterTheSignal(let file):
    let program = try Running(
      ["sh", "-c", cleaningUp, "sh", file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    raiseSignal(.int)
    try refuseIfInterrupted()
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .askedToEndBeforeTheSignal(let file), .askedToEndAfterTheSignal(let file):
    var program = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: .seconds(1))
    try untilReady(beside: file)
    let isAskedFirst = if case .askedToEndBeforeTheSignal = place { true } else { false }
    if isAskedFirst { program.askToEnd() } else { raiseSignal(.int) }
    // two signals that wait at once are taken in the order of their numbers, not in that they were sent in
    try untilItHoldsText(file)
    if isAskedFirst { raiseSignal(.int) } else { program.askToEnd() }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .askedHowItEndedAfterTheSignal(let file):
    let program = try Running(
      [
        "sh", "-c", #"trap '' INT TERM; : > "$1.ready"; sleep \#(secondsThatAProgramRuns)"#, "sh",
        file,
      ],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .seconds(1))
    try untilReady(beside: file)
    raiseSignal(.int)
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
  case .askedHowItEndedAsTheSignalComes:
    let program = try Running(sleeping, output: .ofThisProcess, errors: .ofThisProcess)
    interruptOnAThreadOfItsOwn()
    while interruptingSignal == nil { usleep(1_000) }
    do {
      print("it gave \(String(describing: try program.howItEnded()))")
    } catch {
      // at once, as letting go of the program would hold for the signal too
      write("it threw\n")
      throw error
    }
  case .endedAfterWhatItStartedDuringAnotherStart(let file):
    let program = try Running(
      sleeping, output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .seconds(1))
    let pid = program.pid
    let (otherEnded, programEnded) = try holdAnotherStartUntilTheProgramHasEnded(beside: file)
    Thread {
      // it returns once the program has ended, also where the library has waited for that one by then, and leaves it
      var end = unsafe siginfo_t()
      _ = unsafe waitid(P_PID, id_t(pid), &end, WEXITED | WNOWAIT)
      programEnded.signal()
    }.start()
    _ = try program.endWhatItStartedThenItself()
    otherEnded.wait()
  case .askedToEndDuringAnotherStart(let file):
    var program = try Running(sleeping, output: .ofThisProcess, errors: .ofThisProcess)
    let (otherEnded, programEnded) = try holdAnotherStartUntilTheProgramHasEnded(beside: file)
    program.askToEnd()
    while try program.howItEnded() == nil { usleep(10_000) }
    programEnded.signal()
    otherEnded.wait()
    print("the program ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case .letGoDuringAnotherStart(let file):
    let program = try Running(sleeping, output: .ofThisProcess, errors: .ofThisProcess)
    let (otherEnded, programEnded) = try holdAnotherStartUntilTheProgramHasEnded(beside: file)
    _ = consume program
    programEnded.signal()
    otherEnded.wait()
  case .askedHowOneThatHadEndedDidAfterTheSignal:
    let program = try Running(["true"], output: .ofThisProcess, errors: .ofThisProcess)
    while try program.howItEnded() == nil { usleep(10_000) }
    raiseSignal(.int)
    _ = try program.howItEnded()
  case .askedHowTheCleanupsProgramEnded(let file):
    try handleSignals()
    raiseSignal(.term)
    let program = try Running(
      [
        "sh", "-c",
        #"\#(holdingInAShell(untilThereIs: #""$1""#)); exit 4"#,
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
  case .letGoInTheCleanup(let file):
    try handleSignals()
    raiseSignal(.int)
    let program = try Running(
      ["sh", "-c", cleaningUp, "sh", file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
    try untilReady(beside: file)
    _ = consume program
  case .asOneLetGoOfEnds(let file):
    let program = try Running(
      ["sh", "-c", cleaningUp, "sh", file, "asks"], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    _ = consume program
    try refuseIfInterrupted()
  case .asOnePastItsTimeEnds(let file):
    let program = try Running(
      ["sh", "-c", cleaningUp, "sh", file, "asks"], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    _ = try program.end()
  case .asOneEndsAfterWhatItStarted(let file):
    // what it started sends the signal as it is asked to end, and only then ends, and the program ends by itself once that has: so
    // the signal comes before the library can find either ended
    let sendingTheSignalAsItIsAsked = #"""
      $SIG{TERM} = sub { kill(INT => \#(getpid())); exit 0 };
      open(F, ">$ARGV[0].ready"); close F;
      sleep 1 for 1..\#(secondsThatAProgramRuns);
      """#
    let program = try Running(
      ["perl", "-e", startingAnotherGroup, sendingTheSignalAsItIsAsked, file],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    _ = try program.endWhatItStartedThenItself()
  case .asOneIsAskedAfterWhatItStarted(let file, let secondsToEnd):
    let program = try Running(
      ["sh", "-c", cleaningUp, "sh", file, "asks"], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: .seconds(secondsToEnd))
    try untilReady(beside: file)
    // one that is killed may have sent no signal, and the end says that it was
    print("it ended with \(try program.endWhatItStartedThenItself())")
  case .duringAStart(let file, let signal):
    let (input, output) = try signalDuringTheStartOfAProgramOfFiles(beside: file, by: signal)
    try sayWhatEndedThenWait(
      for: Running(sleeping, input: input, output: .file(output), errors: .ofThisProcess))
  case .duringAStartOfTheCleanup(let file, let signal):
    let (input, output) = try signalDuringTheStartOfAProgramOfFiles(beside: file, by: signal)
    let program = try Running(
      ["perl", "-e", writingItsSignals, file], input: input, output: .file(output),
      errors: .ofThisProcess, atASignal: .runsAsCleanup)
    // what the start sends is sent by now
    try letItEnd(beside: file)
    try sayWhatEndedThenWait(for: program)
  case .runningRefusedAfterASignal(let file):
    try handleSignals()
    raiseSignal(.term)
    _ = try Running(writing(to: file), output: .ofThisProcess, errors: .ofThisProcess).wait(
      stoppingAfter: programTimeBound)
  case .runRefusedAfterASignal(let file):
    try handleSignals()
    raiseSignal(.term)
    try run(writing(to: file), output: .ofThisProcess, errors: .ofThisProcess)
  case .attemptRefusedAfterASignal(let file):
    try handleSignals()
    raiseSignal(.term)
    _ = try attempt(writing(to: file))
  case .answerRefusedAfterASignal(let file):
    try handleSignals()
    raiseSignal(.term)
    _ = try answer(writing(to: file))
  case .runningInTheCleanup(let file):
    try handleSignals()
    raiseSignal(.term)
    _ = try Running(
      writing(to: file), output: .ofThisProcess, errors: .ofThisProcess, atASignal: .runsAsCleanup
    ).wait(stoppingAfter: programTimeBound)
  case .runInTheCleanup(let file):
    try handleSignals()
    raiseSignal(.term)
    try run(
      writing(to: file), output: .ofThisProcess, errors: .ofThisProcess,
      stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
  case .attemptInTheCleanup(let file):
    try handleSignals()
    raiseSignal(.term)
    _ = try attempt(
      writing(to: file), stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
  case .attemptInBytesInTheCleanup(let file):
    try handleSignals()
    raiseSignal(.term)
    _ = try attemptInBytes(
      writing(to: file), stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
  case .attemptInOneLogInTheCleanup(let file):
    try handleSignals()
    raiseSignal(.term)
    _ = try attemptInOneLog(
      writing(to: file), stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
  case .answerInTheCleanup(let file):
    try handleSignals()
    raiseSignal(.term)
    _ = try answer(
      writing(to: file), stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
  case .manyWordsRefusedAfterASignal:
    try handleSignals()
    raiseSignal(.term)
    try run(["echo"] + (1...13).map(String.init), output: .ofThisProcess, errors: .ofThisProcess)
  case .readmesCleanup(let folder):
    try doThenRemove(folder) {
      try run(["mkdir", folder], output: .ofThisProcess, errors: .ofThisProcess)
      raiseSignal(.term)
      try run(["touch", "\(folder)/written"], output: .ofThisProcess, errors: .ofThisProcess)
    }
  case .noSuchProgramAfterASignal:
    try handleSignals()
    raiseSignal(.term)
    _ = try Running(["no-such-program"], output: .ofThisProcess, errors: .ofThisProcess).wait(
      stoppingAfter: programTimeBound)
  case .refusedAsTheSignalComes(let file):
    try handleSignals()
    interruptOnAThreadOfItsOwn()
    while interruptingSignal == nil { usleep(1_000) }
    _ = try Running(writing(to: file), output: .ofThisProcess, errors: .ofThisProcess).wait(
      stoppingAfter: programTimeBound)
  case .refusedAsTheSignalComesWithNoFileLeftToOpen(let file):
    try asASignalComesWithNoFileLeftToOpen {
      _ = try Running(writing(to: file), output: .ofThisProcess, errors: .ofThisProcess).wait(
        stoppingAfter: programTimeBound)
    }
  case .asksAsTheSignalComesWithNoFileLeftToOpen:
    try asASignalComesWithNoFileLeftToOpen { try refuseIfInterrupted() }
  case .endsAsTheSignalComes:
    let program = try Running(["true"], output: .ofThisProcess, errors: .ofThisProcess)
    // so that its end is its own, and not the signal's
    while try program.howItEnded() == nil { usleep(10_000) }
    interruptOnAThreadOfItsOwn()
    while interruptingSignal == nil { usleep(1_000) }
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .cleanupAsTheSignalComes(let file):
    try handleSignals()
    let handlerReturned = DispatchSemaphore(value: 0)
    interruptOnAThreadOfItsOwn(then: { handlerReturned.signal() })
    while interruptingSignal == nil { usleep(1_000) }
    let program = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      atASignal: .runsAsCleanup)
    handlerReturned.wait()
    try letItEnd(beside: file)
    print("the cleanup's program ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case .oneOfEachKindRunsAsTheSignalComes(let file, let signal, let look):
    let ofTheCleanup = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      atASignal: .runsAsCleanup)
    let ofTheWork = try Running(
      sleeping, output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    raiseSignal(signal)
    do {
      print("the work's program ended with \(try ofTheWork.wait(stoppingAfter: programTimeBound))")
    } catch {
      print("the work's wait threw: \(error)")
    }
    switch look {
    case .wait: try letItEnd(beside: file)
    case .howItEnded:
      print("as it runs: \(String(describing: try ofTheCleanup.howItEnded()))")
      try letItEnd(beside: file)
      while try ofTheCleanup.howItEnded() == nil { usleep(10_000) }
      print("once it has ended: \(String(describing: try ofTheCleanup.howItEnded()))")
    }
    print(
      "the cleanup's program ended with \(try ofTheCleanup.wait(stoppingAfter: boundOfAWaitBesideALook))"
    )
    try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
  case .endsTheCleanupsProgramThatRanAsTheSignalCame(let file, let signal, let call):
    var program = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
    try untilReady(beside: file)
    if call == .askToEndBeforeTheSignal {
      program.askToEnd()
      // two signals that wait at once are taken in the order of their numbers, not in that they were sent in
      try untilItHoldsText(file)
    }
    raiseSignal(signal)
    letItEndOnceItHoldsText(file)
    switch call {
    case .letGo: _ = consume program
    case .killThenEndWhatItStarted: _ = try program.killThenEndWhatItStarted()
    case .askToEnd:
      program.askToEnd()
      print(
        "the cleanup's program ended with \(try program.wait(stoppingAfter: boundOfAWaitBesideALook))"
      )
    case .askToEndBeforeTheSignal:
      print(
        "the cleanup's program ended with \(try program.wait(stoppingAfter: boundOfAWaitBesideALook))"
      )
    case .end:
      print("the cleanup's program ended with \(try program.end())")
    }
  case .endsTheCleanupsProgramAfterWhatItStarted(let file):
    let program = try Running(
      ["perl", "-e", startingAnotherGroup, writingItsSignals, file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
    try untilReady(beside: file)
    raiseSignal(.int)
    letItEndOnceItHoldsText(file)
    _ = try program.endWhatItStartedThenItself()
    let itself = "\(file).itself"
    // no file is made where no signal reached it
    let sent =
      FileManager.default.fileExists(atPath: itself)
      ? try String(contentsOfFile: itself, encoding: .utf8) : "nothing"
    print("the program itself was sent: \(sent)")
  case .theCleanupsProgramEndsByItselfAndLeavesAnotherGroup(let file):
    let script = """
      perl -e 'setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]);
        exec("sleep", "\(secondsThatAProgramRuns)")' "$1" &
      \(holdingInAShell(untilThereIs: #""$1.may-end""#))
      """
    let program = try Running(
      ["sh", "-c", script, "sh", file], output: .file("/dev/null"), errors: .file("/dev/null"),
      endingWithin: .seconds(1), atASignal: .runsAsCleanup)
    try untilItHoldsText(file)
    raiseSignal(.int)
    try letItEnd(beside: file)
    while try program.howItEnded() == nil { usleep(10_000) }
    _ = consume program
  case .theWorksProgramRunsWhereOneOfTheCleanupsDid(let file):
    // no other program runs, so the next one is held in the slot that this one leaves
    try run(
      ["true"], output: .ofThisProcess, errors: .ofThisProcess,
      stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
    let program = try Running(
      ["perl", "-e", writingItsSignals, file], output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: .seconds(1))
    try untilReady(beside: file)
    raiseSignal(.int)
    // by the handler, as nothing has let go of it yet
    try untilItHoldsText(file)
    _ = try program.wait(stoppingAfter: programTimeBound)
  case .twiceAsTheCleanupsProgramRuns(let file, let first, let second):
    // it ignores both, so that only what kills it ends it before its `secondsThatAProgramRuns`, which are more than the test waits
    let program = try Running(
      [
        "sh", "-c", #"trap '' INT TERM; echo $$ > "$1"; exec sleep \#(secondsThatAProgramRuns)"#,
        "sh", file,
      ],
      output: .ofThisProcess, errors: .ofThisProcess, atASignal: .runsAsCleanup)
    try untilItHoldsText(file)
    // the first is handled as this returns
    raiseSignal(first)
    raiseSignal(second)
    print("the cleanup's program ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case .cleanupLeavesAProgram(let file):
    try handleSignals()
    raiseSignal(.term)
    let end = try Running(
      ["sh", "-c", #"sleep \#(secondsThatAProgramRuns) & echo $! > "$1""#, "sh", file],
      output: .file("/dev/null"),
      errors: .file("/dev/null"), atASignal: .runsAsCleanup
    ).wait(stoppingAfter: programTimeBound)
    print("the cleanup's program ended with \(end)")
  case .twice(let file, let first, let second):
    // it sends the second once it is asked to end for the first: two that wait at once are taken in the order of their
    // numbers, or as one. It goes on after that until it is killed, or for `secondsThatAProgramRuns`, which are more than the test
    // waits for this process: one that ended as this process is gone would pass for one that was killed. In perl, as a
    // shell writes a line of its own where a program it waits for, as a sleep, ends by the signal to their group
    let script = #"""
      my ($file, $first, $second, $parent) = @ARGV;
      my $end = time + \#(secondsThatAProgramRuns);
      # where this process was killed alone perl has another parent, the system's first process, which is not to be sent any
      sub signal_parent { kill($_[0], $parent) if getppid() == $parent }
      $SIG{INT} = $SIG{TERM} = sub { signal_parent($second) };
      open(F, ">$file"); print F $$; close F;
      signal_parent($first);
      select(undef, undef, undef, 0.05) while time < $end;
      """#
    _ = try Running(
      ["perl", "-e", script, file, first.rawValue, second.rawValue, "\(getpid())"],
      output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes
    ).wait(stoppingAfter: programTimeBound)
  case .twiceAsATextIsPrinted(let file, let call, let writingItsFolder):
    // it goes on at the first, whose handler raises the second
    let script =
      writingItsFolder + #"""
        my ($own, $end) = (getppid(), time + \#(secondsThatAProgramRuns));
        syswrite STDOUT, "printed\n";
        defined(my $child = fork) or die "$!";
        if (!$child) {
          setpgrp(0, 0);
          open(F, ">$ARGV[0].part") or die "$!"; print F $$; close F;
          rename("$ARGV[0].part", "$ARGV[0].pid") or die "$!";
          exec("sleep", "\#(secondsThatAProgramRuns)");
        }
        select(undef, undef, undef, 0.01) while time < $end && !-e "$ARGV[0].pid";
        $SIG{INT} = "IGNORE";
        kill(INT => $own) if getppid() == $own;
        select(undef, undef, undef, 0.05) while time < $end;
        """#
    print("it gave \(try call.texts(of: ["perl", "-e", script, file]))")
  case .betweenPrograms:
    try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
    raiseSignal(.term)
    try refuseIfInterrupted()
  case .readerGone:
    // no program has been started, which would do it
    try handleSignals()
    raiseSignal(.term)
    // each line written after the reader is gone raises one
    raiseSignal(.pipe)
    try refuseIfInterrupted()
  case .readerGoneInTheCleanup(let file):
    try handleSignals()
    raiseSignal(.term)
    let program = try Running(
      runningUntilItIsLetEnd(beside: file), output: .ofThisProcess, errors: .ofThisProcess,
      atASignal: .runsAsCleanup)
    raiseSignal(.pipe)
    try letItEnd(beside: file)
    print("the cleanup's program ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case .readerGoneWhereItsSignalWasIgnoredBeforeHandleSignals(let file),
    .readerGoneWhereItsSignalWasIgnoredBeforeTheFirstStart(let file),
    .readerGoneWhereItsSignalWasIgnoredAfterTheFirstStart(let file):
    if case .readerGoneWhereItsSignalWasIgnoredAfterTheFirstStart = place {
      try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
    }
    _ = signal(SIGPIPE, SIG_IGN)
    if case .readerGoneWhereItsSignalWasIgnoredBeforeHandleSignals = place { try handleSignals() }
    let program = try Running(
      runningUntilItIsLetEnd(beside: file), output: .ofThisProcess, errors: .ofThisProcess)
    raiseSignal(.pipe)
    try letItEnd(beside: file)
    let end = try program.wait(stoppingAfter: programTimeBound)
    print("the program ended with \(end), interrupted \(interruptingSignal != nil)")
  case .raisesASignalItIgnoredItself(let ignored):
    _ = signal(ignored.number, SIG_IGN)
    let program = try Running(
      sleeping, output: .ofThisProcess, errors: .ofThisProcess,
      endingWithin: timeThatOnlyAFaultTakes)
    raiseSignal(ignored)
    // where the signal is not taken nothing else ends the wait
    _ = try program.wait(stoppingAfter: .seconds(5))
  case .ignoredFromTheStart(let file, let signal):
    // the program sends it to this process, then to itself, and says so after
    try run(
      [
        "sh", "-c", #"kill -$2 $PPID; kill -$2 $$; echo survived > "$1""#, "sh", file,
        signal.rawValue,
      ],
      output: .ofThisProcess, errors: .ofThisProcess)
  case .startedWithSIGCHLDIgnored:
    guard signalWasIgnoredWhenTheProcessBegan(SIGCHLD) == 1 else {
      throw Refused("SIGCHLD was not ignored as this process began: look at what started it")
    }
    print("its program ended with \(try attempt(["sh", "-c", "exit 3"]).end)")
  case .ignoredByItself(let ignored):
    // before the first start, which leaves SIGPIPE ignored in this process then
    _ = signal(ignored == .pipe ? SIGPIPE : SIGUSR1, SIG_IGN)
    let (end, _) = try attemptInOneLog([
      "sh", "-c", #"kill -$1 $$; echo survived"#, "sh", ignored.rawValue,
    ])
    print("the program ended with \(end)")
  case .anotherThreadHoldsAStream:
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
  case .itsErrorsAreBuffered:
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
  case .writesIntoTheOutputsOfThisProcess:
    try run(writingToBothOutputs, output: .ofThisProcess, errors: .ofThisProcess)
  case .writesIntoDevNull:
    let devNull = OutputDestination.file("/dev/null")
    let destinations: [(output: OutputDestination, errors: OutputDestination)] = [
      (devNull, .ofThisProcess), (.ofThisProcess, devNull), (devNull, devNull),
    ]
    for (output, errors) in destinations {
      do { try run(["true"], output: output, errors: errors) } catch { print("refused: \(error)") }
    }
  case .writesIntoFilesAndEndsWithAnotherStatusThan0(let file):
    try run(
      writingToBothOutputs + ["3"], output: .file("\(file).output"), errors: .file("\(file).errors")
    )
  case .namesFilesInItsOwnFolderForAProgramInAnother:
    try FileManager.default.createDirectory(
      atPath: "another", withIntermediateDirectories: false)
    let program = try Running(
      ["sh", "-c", "cat; echo error >&2; echo own > own"], in: "another", input: "input",
      output: .file("output"), errors: .file("errors"))
    print("the program ended with \(try program.wait(stoppingAfter: programTimeBound))")
  case .startsOneInTheFolderItRunsInByItsPath:
    try run(
      ["true"], in: FileManager.default.currentDirectoryPath, output: .ofThisProcess,
      errors: .ofThisProcess)
  case .saysItsPeakOfMemory(
    let call, let mebibytesOfOutput, let mebibytesOfErrors, let status, let byte):
    try sayThePeakOfMemory(
      of: call, mebibytesOfOutput: mebibytesOfOutput, mebibytesOfErrors: mebibytesOfErrors,
      status: status, byte: byte)
  case .answersWithALetterOfManyMarks:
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
  case .readsAPathOfALetterOfManyMarks:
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
  case .startsEnvWithItsOwnVariables:
    // the system's C library may have added others to them
    func shown(_ environment: ProgramEnvironment) throws -> String {
      try answer(["/usr/bin/env"], environment: environment).split(separator: "\n")
        .filter { $0.hasPrefix("=") || $0.hasPrefix("A=") }.sorted().joined(separator: " ")
    }
    print("with its own: \(try shown(.ofThisProcess()))")
    print("with A over them: \(try shown(.ofThisProcess(adding: ["A": "1"])))")
    print("with those alone: \(try shown(.only(ProcessInfo.processInfo.environment)))")
  case .startsEnvWithItsOwnVariablesAfterAChange(let change):
    let environment: ProgramEnvironment
    switch change {
    case .none: environment = .ofThisProcess()
    case .addsTWICE: environment = .ofThisProcess(adding: ["TWICE": "given"])
    case .leavesTWICEOut: environment = .ofThisProcess(leavingOut: ["TWICE"])
    // the beginning of a name alone
    case .leavesLATINOut: environment = .ofThisProcess(leavingOut: ["LATIN"])
    case .leavesTheOneOfNoNameOut: environment = .ofThisProcess(leavingOut: [""])
    }
    try run(
      ["/usr/bin/env"], environment: environment, output: .ofThisProcess, errors: .ofThisProcess)
  case .changesAVariableNamedByOneLetter:
    func shown(_ environment: ProgramEnvironment) throws -> String {
      try answer(["/usr/bin/env"], environment: environment).split(separator: "\n")
        .filter { $0.utf8.starts(with: "\u{e9}=".utf8) || $0.utf8.starts(with: "e\u{301}=".utf8) }
        .joined(separator: " ")
    }
    print("added: \(try shown(.ofThisProcess(adding: ["e\u{301}": "given"])))")
    print("left out by the other: \(try shown(.ofThisProcess(leavingOut: ["e\u{301}"])))")
    print("left out: \(try shown(.ofThisProcess(leavingOut: ["\u{e9}"])))")
  case .namesAPathThatIsReadInTheFolderItRunsIn(let use): try nameAPathReadInThisFolder(of: use)
  case .endsOneAfterAChildThatItDoesNotWaitFor(let file):
    let startingOneAndNotWaitingForIt = #"""
      defined(my $child = fork) or exit 5;
      if (!$child) { setpgrp(0, 0); open(F, ">$ARGV[0].ready"); close F; exec("sleep", "\#(secondsThatAProgramRuns)") or exit 5 }
      my $end = time + \#(secondsThatAProgramRuns);
      until (-e "$ARGV[0].may-end") { exit 5 if time > $end; select(undef, undef, undef, 0.05) }
      """#
    let program = try Running(
      ["perl", "-e", startingOneAndNotWaitingForIt, file], output: .ofThisProcess,
      errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
    try untilReady(beside: file)
    var looks = 0
    _ = try program.endWhatItStartedThenItself { _ in
      looks += 1
      // the child was asked to end after the first look, and is the program's still
      if looks == 2 {
        do { try letItEnd(beside: file) } catch { print("the program is not let end: \(error)") }
      }
      return true
    }
  case .startsAScriptOfNoInterpreterWhoseFirstPipeHasNoOtherEndLeft(let file, let use):
    try writeScriptOfNoInterpreter(to: file)
    let (first, second) = try pipesOfAStart(beside: file)
    let isTheInput = use == .input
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
  case .saysWhoLocks(let file):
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
  case .cannotReadBackWhatItsProgramPrinted(
    let file, let call, let status, let script, let printsInto, let descriptor, let removesItsFolder
  ):
    try readBackByADescriptorThatIsNotOpenForThat(
      file, by: call, endingWith: status, writingThePathOfItsFolder: script, printsInto: printsInto,
      descriptor: descriptor, removesItsFolder: removesItsFolder)
  #if os(Linux)
    case .givesATextThatIsMadeShorterAsItIsRead(let file, let call):
      try giveATextThatIsMadeShorterAsItIsRead(by: call, writingTo: file)
  #endif
  case .givesWhatOnePrintedPastItsBoundThatHasEnded(let call, let status):
    try sayWhat(call, givesOfOnePastItsBoundThatHasEndedWith: status)
  case .printsWithFewFilesLeftToOpen(let file, let call, let left):
    try withNoFileLeftToOpen(but: left) {
      try sayWhat(
        call,
        givesOf: [
          "sh", "-c", #"touch "$1"; echo printed"#, "sh", file,
        ])
    }
  case .printsAfterASignalWithNoFileLeftToOpen(let call):
    // no start has taken the signals before this
    try handleSignals()
    raiseSignal(.int)
    try withNoFileLeftToOpen { try sayWhat(call, givesOf: ["echo", "printed"]) }
  #if os(Linux)
    case .printsAfterASignalWithNoTemporaryFolder(let call, let isOfTheCleanup):
      try handleSignals()
      raiseSignal(.term)
      // a folder below what is no folder
      unsafe setenv("TMPDIR", "/dev/null/none", 1)
      _ = try call.texts(of: ["true"], atASignal: isOfTheCleanup ? .runsAsCleanup : .endsAsWork)
    case .waitedForElsewhereAsItIsKilledFirst:
      let program = try Running(["true"], output: .ofThisProcess, errors: .ofThisProcess)
      print("its number is \(program.pid)")
      let handlerReturned = DispatchSemaphore(value: 0)
      interruptOnAThreadOfItsOwn(then: { handlerReturned.signal() })
      // the call may go on before the handler has written all that it says
      defer { handlerReturned.wait() }
      while interruptingSignal == nil { usleep(1_000) }
      isMainThreadAtItsCall.store(true, ordering: .sequentiallyConsistent)
      _ = try program.killThenEndWhatItStarted()
    case .endsOneOfWhichAProcessCannotBeEnded(let file, let which, let secondsToEnd):
      try endOneOfWhichAProcessCannotBeEnded(which, writingItsNumberTo: file, in: secondsToEnd)
    case .endsOneWhoseLaterProcessCannotBeEnded(let file):
      try endOneWhoseLaterProcessCannotBeEnded(file)
    case .asksOneWithNoFileLeftToOpenAndEndsItOnceThereIs(let file):
      var program = try Running(
        ["sh", "-c", #"trap : TERM; : > "$1.ready"; "# + runningInAShell, "sh", file],
        output: .ofThisProcess, errors: .ofThisProcess, endingWithin: .milliseconds(200))
      try untilReady(beside: file)
      print("its number is \(program.pid)")
      let letFilesBeOpened = try leaveNoFileToOpen()
      program.askToEnd()
      letFilesBeOpened()
      // a second is asked nothing, and does not take away what the first left unknown
      program.askToEnd()
      say(try program.end())
    case .asksAndEndsThoseWaitedForElsewhereWithNoFileLeftToOpen:
      func oneWaitedForElsewhere() throws -> Running {
        let program = try Running(["true"], output: .ofThisProcess, errors: .ofThisProcess)
        guard waitpid(program.pid, nil, 0) == program.pid else {
          throw Refused("cannot wait for \(program.pid): \(errno)")
        }
        return program
      }
      var asked = try oneWaitedForElsewhere()
      let ended = try oneWaitedForElsewhere()
      print("their numbers are \(asked.pid) and \(ended.pid)")
      try withNoFileLeftToOpen {
        asked.askToEnd()
        do {
          print("it ended with \(try asked.howItEnded().map { "\($0)" } ?? "nothing")")
        } catch { print("asked how it ended: \(error)") }
      }
      let letFilesBeOpened = try leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      say(try ended.end())
    case .asksOneAgainOnceFilesCanBeOpened(let file):
      let child =
        #"setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]); "#
        + #"exec("sleep", "\#(secondsThatAProgramRuns)")"#
      var program = try Running(
        [
          "sh", "-c",
          #"trap : TERM; perl -e "$1" "$2" & \#(holdingInAShell(untilThereIs: #""$2.may-end""#)); exit 4"#,
          "sh",
          child, file,
        ], output: .ofThisProcess, errors: .ofThisProcess)
      try untilItHoldsText(file)
      try withNoFileLeftToOpen { program.askToEnd() }
      program.askToEnd()
      try Data().write(to: URL(fileURLWithPath: "\(file).may-end"))
      try holdUntilItHasEnded(program.pid)
      say(try program.end())
    case .holdsBackTheEndOfTheProgramOfAnotherPlace(let file, let call):
      try holdBackTheEndOfTheProgramOfAnotherPlace(endedBy: call, beside: file)
    case .goesOnPastAKilledProgramThatIsNotOver(let file, let call):
      try goOnPastAKilledProgramThatIsNotOver(endedBy: call, beside: file)
    case .startsOneWithAScoreOfItsOwn(let file, let score, let cannotBeWritten):
      let ofBoth = "cat /proc/self/oom_score_adj >&2; sh -c 'cat /proc/self/oom_score_adj >&2'"
      try startOneOfTheseWords(
        ["sh", "-c", ofBoth], withAScoreOf: score, isToEndItself: true, beside: file
      ) { output in
        if cannotBeWritten { try haveTheScoreNotWrittenBack() }
        _ = unsafe open(output, O_RDONLY)
        return {}
      }
    case .startsOneAsAnotherThreadTakesTheLastFiles(let file):
      // closed for the one that lets the start go on, as that opens the output
      let spare = unsafe open("/dev/null", O_RDONLY)
      try startOneOfTheseWords(["true"], isToEndItself: true, beside: file) { output in
        let letFilesBeOpened = try leaveNoFileToOpen()
        close(spare)
        guard unsafe open(output, O_RDONLY) == spare else {
          letFilesBeOpened()
          throw Refused("the output is not opened as \(spare)")
        }
        return letFilesBeOpened
      }
    case .startsOneWhoseScoreCannotBeWrittenBack(let file, let program):
      let itsWords: [String]
      switch program {
      case .starts, .hasItsEndTaken: itsWords = sleeping
      case .ignoresSIGTERM:
        itsWords =
          ["sh", "-c", #"trap "" TERM; : > "$1"; shift; exec "$@""#, "sh", "\(file).ready"]
          + sleeping
        _ = signal(SIGPIPE, SIG_IGN)
      case .endsByItself:
        itsWords = ["true"]
        _ = signal(SIGPIPE, SIG_IGN)
      case .isRefused:
        itsWords = [file]
        try writeScriptOfNoInterpreter(to: file)
      }
      // one that ignores the SIGTERM is waited for no longer than it needs to be killed
      let grace: Duration = program == .ignoresSIGTERM ? .zero : timeThatOnlyAFaultTakes
      try startOneOfTheseWords(itsWords, beside: file, endingWithin: grace) { output in
        switch program {
        case .ignoresSIGTERM:
          let closeTheReader = try haveTheScoreWaitToBeWrittenBack()
          // the start goes on where the program does not come to it too, and is told of by what this throws
          defer { closeTheReader() }
          _ = unsafe open(output, O_RDONLY)
          try untilReady(beside: file)
        case .hasItsEndTaken:
          try haveTheScoreNotWrittenBack()
          // the program is made by now, as it has opened its input: a start is refused where this is so before
          _ = signal(SIGCHLD, SIG_IGN)
          _ = unsafe open(output, O_RDONLY)
          return { _ = signal(SIGCHLD, SIG_DFL) }
        case .endsByItself:
          let closeTheReader = try haveTheScoreWaitToBeWrittenBack()
          _ = unsafe open(output, O_RDONLY)
          // the one child of this process: the system has made it by the time that it opens its files. It is left to be waited for
          var end = unsafe siginfo_t()
          let status = unsafe waitid(P_ALL, 0, &end, WEXITED | WNOWAIT)
          if status != 0 { print("the program was not waited for: \(errno)") }
          closeTheReader()
        case .starts, .isRefused:
          try haveTheScoreNotWrittenBack()
          _ = unsafe open(output, O_RDONLY)
        }
        return {}
      }
    case .attemptsOneWhoseScoreCannotBeWrittenBack(let file, let script):
      try attemptOneWhoseScoreCannotBeWrittenBack(beside: file, script: script)
    case .startsOneWhoseErrorsGoToTheOutputAsThatOfThisProcessIsClosed(let file):
      if let file { try writeScriptOfNoInterpreter(to: file) }
      let own = dup(1)
      close(1)
      defer {
        dup2(own, 1)
        close(own)
      }
      try run(
        [file ?? "true"], output: file.map { .file("\($0).output") } ?? .ofThisProcess,
        errors: .file("/dev/stdout"))
    case .endsOneAfterWhatItStartedWithNoFileLeftToOpen(let file, let when):
      let program = try startOneThatStartsAnotherGroup(writingTo: file)
      switch when {
      case .fromTheFirstLook: break
      case .afterASignal: raiseSignal(.int)
      }
      let letFilesBeOpened = try leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      say(try program.endWhatItStartedThenItself())
    case .endsOneWithNoFileLeftToOpen(let file, let call):
      let nowhere = OutputDestination.file("/dev/null")
      do {
        switch call {
        case .killThenEndWhatItStarted:
          let program = try startOneThatStartsAnotherGroup(writingTo: file)
          let letFilesBeOpened = try leaveNoFileToOpen()
          defer { letFilesBeOpened() }
          say(try program.killThenEndWhatItStarted())
        case .wait:
          let program = try startOneThatStartsAnotherGroup(writingTo: file)
          let letFilesBeOpened = try leaveNoFileToOpen()
          defer { letFilesBeOpened() }
          say(try program.wait(stoppingAfter: .seconds(1)))
        case .run:
          try withNoFileLeftToOpen {
            try run(sleeping, output: nowhere, errors: nowhere, stoppingAfter: .seconds(1))
          }
        // each opens the files that it reads before the start, and none is left behind those
        case .attempt:
          try withNoFileLeftToOpen(but: 2) {
            say(try attempt(sleeping, stoppingAfter: .seconds(1)).end)
          }
        case .attemptInBytes:
          try withNoFileLeftToOpen(but: 2) {
            say(try attemptInBytes(sleeping, stoppingAfter: .seconds(1)).end)
          }
        case .attemptInOneLog:
          try withNoFileLeftToOpen(but: 1) {
            say(try attemptInOneLog(sleeping, stoppingAfter: .seconds(1)).end)
          }
        case .answer:
          try withNoFileLeftToOpen(but: 2) {
            print("it gave \(try answer(sleeping, stoppingAfter: .seconds(1)))")
          }
        }
      } catch let refused as Refused {
        sayTheEnd(of: refused)
        throw refused
      }
    case .attemptsTwoAtOnceWithFewFilesLeftToOpen(let file):
      let script =
        #"touch "$1.$2"; \#(holdingInAShell(untilThereIs: #""$1.may-end""#)); "#
        + #"echo "$2""#
      let haveEnded = DispatchSemaphore(value: 0)
      // two for each, and one that a start opens by itself and closes, one start at a time
      let letFilesBeOpened = try leaveNoFileToOpen(but: 5)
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
          try waitForFile(begun)
        }
      }
      try letItEnd(beside: file)
      for _ in 1...2 { haveEnded.wait() }
    case .endsOneThatHadEndedWithNoFileLeftToOpen(let call, let how):
      let couldBeLookedAt = how == .onceItWasAskedWithFilesLeftToOpenThen
      let hadBeenAsked = how == .onceItWasAsked || couldBeLookedAt
      var program = try Running(
        hadBeenAsked ? sleeping : ["true"], output: .ofThisProcess, errors: .ofThisProcess)
      if couldBeLookedAt { program.askToEnd() }
      if !hadBeenAsked || couldBeLookedAt { try holdUntilItHasEnded(program.pid) }
      let letFilesBeOpened = try leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      if hadBeenAsked, !couldBeLookedAt {
        program.askToEnd()
        try holdUntilItHasEnded(program.pid)
      }
      if how == .byItselfAndWasAskedThen { program.askToEnd() }
      do {
        switch call {
        case .end: say(try program.end())
        case .endWhatItStartedThenItself: say(try program.endWhatItStartedThenItself())
        case .killThenEndWhatItStarted: say(try program.killThenEndWhatItStarted())
        }
      } catch let refused as Refused {
        sayTheEnd(of: refused)
        throw refused
      }
    case .noFileLeftToOpenAfterTheSignal:
      let program = try Running(
        sleeping, output: .ofThisProcess, errors: .ofThisProcess,
        endingWithin: timeThatOnlyAFaultTakes)
      raiseSignal(.int)
      let letFilesBeOpened = try leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      _ = try program.wait(stoppingAfter: programTimeBound)
    case .endsOneWhereProcHoldsNoProcess(let newRoot):
      let program = try Running(sleeping, output: .ofThisProcess, errors: .ofThisProcess)
      // its cleanup starts a program, which the empty folder does not hold
      let itsRoot = unsafe open("/", O_RDONLY | O_DIRECTORY)
      defer {
        if unsafe fchdir(itsRoot) != 0 || chroot(".") != 0 { print("still in \(newRoot ?? "/")") }
      }
      // by this process, which reads its words in /proc as it begins
      if let newRoot {
        if unsafe chroot(newRoot) != 0 {
          throw Refused(unsafe "chroot to \(newRoot) failed: \(String(cString: strerror(errno)))")
        }
      } else {
        try run(
          ["mount", "-t", "tmpfs", "none", "/proc"], output: .ofThisProcess, errors: .ofThisProcess)
      }
      print("its number is \(program.pid)")
      do {
        print("it runs as \(try program.processes())")
      } catch {
        print("asked what it runs as: \(error)")
      }
      say(try program.killThenEndWhatItStarted())
      // the empty folder holds no program to start
      if newRoot == nil {
        let (end, text) = try attemptInOneLog(
          ["sh", "-c", "echo printed; exec sleep \(secondsThatAProgramRuns)"],
          stoppingAfter: .seconds(1))
        print("it printed \(text)")
        say(end)
      }
    case .looksAtTheProcessesBesideOneThatItMayNotRead:
      let opened = unsafe open("/proc/1/stat", O_RDONLY)
      let error = opened == -1 ? errno : 0
      print("the file of process 1 is refused with \(unsafe String(cString: strerror(error)))")
      let program = try Running(sleeping, output: .ofThisProcess, errors: .ofThisProcess)
      let isAlone = try program.processes() == [program.pid]
      print("the program is found, and it alone: \(isAlone)")
    case .asksOneToEndWithNoFileLeftToOpen:
      var program = try Running(
        ["sh", "-c", "sleep \(secondsThatAProgramRuns) & wait"], output: .ofThisProcess,
        errors: .ofThisProcess,
        endingWithin: timeThatOnlyAFaultTakes)
      // so that its number alone says that the processes could not be read
      try holdUntilSo("the table holds two processes of the program") {
        try program.processes().count == 2
      }
      print("its number is \(program.pid)")
      let letFilesBeOpened = try leaveNoFileToOpen()
      defer { letFilesBeOpened() }
      do {
        print("it runs as \(try program.processes())")
      } catch {
        print("asked what it runs as: \(error)")
      }
      program.askToEnd()
      print("it ended with \(try program.wait(stoppingAfter: timeThatOnlyAFaultTakes))")
    case .endsOneAfterWhatItStartedUntilNoFileIsLeftToOpen(let file):
      // the program ends by itself as the one it started has, after the first look, which leaves no file
      let program = try Running(
        [
          // it is there once what it started has a group of its own: one that has none yet is in no look, and runs on after this
          "sh", "-c",
          #"perl -e 'setpgrp(0, 0); open(F, ">$ARGV[0].ready"); close F; exec("sleep", "\#(secondsThatAProgramRuns)")' "$1" & wait $!"#,
          "sh", file,
        ], output: .ofThisProcess, errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
      try untilReady(beside: file)
      try holdUntilSo("the table holds two processes of the program") {
        try program.processes().count == 2
      }
      var letFilesBeOpened: (() -> Void)?
      defer { letFilesBeOpened?() }
      say(
        try program.endWhatItStartedThenItself { _ in
          do {
            if letFilesBeOpened == nil { letFilesBeOpened = try leaveNoFileToOpen() }
          } catch { print("files are left to open: \(error)") }
          return true
        })
    case .letsGoOfOneThatLeavesWhatNobodyWaitsFor(let file, let first):
      try takeWhatLosesItsParentAsTheFirstProcessOfAContainerDoes()
      let child =
        first
        + #"; open(F, ">$ARGV[0].ready"); close F; exec("sleep", "\#(secondsThatAProgramRuns)")"#
      let program = try Running(
        ["sh", "-c", #"perl -e "$1" "$2" & wait"#, "sh", child, file], output: .ofThisProcess,
        errors: .ofThisProcess, endingWithin: timeThatOnlyAFaultTakes)
      try untilReady(beside: file)
      _ = consume program
    case .endsOneThatLeftAnEndedProcessInItsGroup(let file):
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
      raiseSignal(.int)
      _ = try program.wait(stoppingAfter: programTimeBound)
    case .runsOnAsItsMainThreadHasEnded(let file):
      _ = signal(SIGTERM, SIG_IGN)
      Thread {
        do {
          try holdUntilSo("/proc/self/stat says that the main thread has ended") {
            try String(contentsOfFile: "/proc/self/stat", encoding: .utf8).contains(") Z ")
          }
          try Data("\(getpid())".utf8).write(to: URL(fileURLWithPath: file), options: .atomic)
          sleep(UInt32(secondsThatAProgramRuns))
        } catch {
          print("its main thread has not ended: \(error)")
        }
        exit(5)
      }.start()
      // not dispatchMain(), which on Linux keeps the main thread asleep
      pthread_exit(nil)
  #endif
  }
  print("the work went on")
}

/// Whether a refusal of the place is one to say of why the processes were not read, or that they were.
let isDoneWithNoFileLeftToOpen: Bool
switch place {
case .noFileLeftToOpen, .killedFirstAfterASignalWithNoFileLeftToOpen,
  .refusedAfterASignalWithStillNoFileLeftToOpen, .refusedAsTheSignalComesWithNoFileLeftToOpen,
  .asksAsTheSignalComesWithNoFileLeftToOpen, .printsAfterASignalWithNoFileLeftToOpen,
  .printsWithFewFilesLeftToOpen:
  isDoneWithNoFileLeftToOpen = true
#if os(Linux)
  case .noFileLeftToOpenAfterTheSignal, .endsOneWithNoFileLeftToOpen,
    .endsOneAfterWhatItStartedWithNoFileLeftToOpen,
    .endsOneAfterWhatItStartedUntilNoFileIsLeftToOpen,
    .endsOneThatHadEndedWithNoFileLeftToOpen, .asksOneToEndWithNoFileLeftToOpen,
    .asksOneWithNoFileLeftToOpenAndEndsItOnceThereIs, .attemptsTwoAtOnceWithFewFilesLeftToOpen:
    isDoneWithNoFileLeftToOpen = true
#endif
default: isDoneWithNoFileLeftToOpen = false
}

do {
  try refuseWhereASignalThatThePlaceNeedsIsNotTaken()
  try work()
} catch {
  if isDoneWithNoFileLeftToOpen { sayWhyTheProcessesWereNotRead(error) }
  print("refused: \(error)")
}
// the cleanup of every place, which most reach after a signal
do {
  try run(
    ["echo", "cleaned up"], output: .ofThisProcess, errors: .ofThisProcess,
    stoppingAfter: timeThatOnlyAFaultTakes, atASignal: .runsAsCleanup)
} catch { print("the cleanup is refused: \(error)") }
exit(interruptingSignal.map { 128 + $0 } ?? 0)
