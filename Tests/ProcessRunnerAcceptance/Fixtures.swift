import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

/// What a program of the tests' own (`besideTheTests`) printed. Each of them is run by this, whose test is not to read a text and
/// drop the end: an end that is not the wanted one fails the test at its line, with the whole text, and the test goes on to what it
/// has to remove. So of a text that is not what is wanted the end was the wanted one, where no such failure stands beside it.
///
/// Another bound is given by a test of a wait that the library is not to make: `timeThatOnlyAFaultTakes`, as many seconds as the
/// place gives its program to end in, so that a library which waits those out has the place stopped, and the test fails.
func textInOneLog(
  of words: [String], in folder: String? = nil, stoppingAfter bound: Duration = boundOfAPlace,
  endingWith wanted: End = .exited(0), sourceLocation: SourceLocation = #_sourceLocation
) throws -> String {
  let (end, text) = try attemptInOneLog(words, in: folder, stoppingAfter: bound)
  recordWhatIsWrong(with: end, of: words, text, wanted: wanted, at: sourceLocation)
  return text
}

private func recordWhatIsWrong(
  with end: End, of words: [String], _ text: String, wanted: End, at sourceLocation: SourceLocation
) {
  if end != wanted {
    Issue.record(
      "it ended with \(end), and is to end with \(wanted). It printed: \(text)",
      sourceLocation: sourceLocation)
  }
  // one that hangs is stopped by a SIGTERM of this process, which is none that the place needs
  if case .stoppedByThisProcess = end { return }
  // for each test of a place, as many look for some lines alone
  if text.contains("\(Place.missesASignalItNeeds)") {
    Issue.record(
      "\(words.last ?? ""): \(Place.missesASignalItNeeds)", sourceLocation: sourceLocation)
  }
}

/// What a place printed with the first time to end, which it is made with, that its program was not killed after. One that was
/// killed may have ended the place otherwise than `wanted`, so its end is not looked at.
func textWithTheFirstTimeToEnd(
  in place: (_ secondsToEnd: Int) -> Place, byWhichTheProgram hasCome: String,
  endingWith wanted: End, sourceLocation: SourceLocation = #_sourceLocation
) throws -> String {
  try withTheFirstBound(byWhichTheProgram: hasCome) { bound in
    let words = try testProgram(in: place(Int(bound / .seconds(1))))
    let (end, text) = try inFolder {
      try attemptInOneLog(words, in: $0, stoppingAfter: boundOfAPlace)
    }
    if text.contains(saidOfTheKill(of: "")) { return nil }
    recordWhatIsWrong(with: end, of: words, text, wanted: wanted, at: sourceLocation)
    return text
  }
}

/// Where a program writes whose words a test does not look at. One that a fault leaves running holds the files it was given
/// open: were they this process's own, `swift test`, which reads those by a pipe, would print nothing more until it ends.
let nowhere = OutputDestination.file("/dev/null")

/// The words of a program that runs until the file is there, then does what `ending` says. Without the file it ends with 5
/// after `secondsThatAProgramRuns`, so that one which a fault leaves alone ends by itself.
func runningUntilThere(_ file: String, then ending: String) -> [String] {
  [
    "sh", "-c",
    holdingInAShell(untilThereIs: #""$1""#) + "; " + ending, "sh", file,
  ]
}

/// For what throws in a test that runs in a process of its own (`processExitsWith:`): an error that such a test lets out ends that
/// process by a trap, and of the error nothing is said anywhere.
func sayingWhatIsThrown<Made>(
  sourceLocation: SourceLocation = #_sourceLocation, _ work: () throws -> Made
) throws -> Made {
  do { return try work() } catch {
    Issue.record(error, sourceLocation: sourceLocation)
    throw error
  }
}

/// The rights of files and folders hold for no root, as in a container.
let isNotRoot = geteuid() != 0

/// Written by a program, so that this process never holds the file open for writing: Linux would start it for nobody then.
func makeFileThatRuns(_ path: String, holding text: String) throws {
  try run(
    ["sh", "-c", #"printf '%s' "$2" > "$1"; chmod +x "$1""#, "sh", path, text], output: nowhere,
    errors: .ofThisProcess)
}

func inFolder<Made>(_ work: (String) throws -> Made) throws -> Made {
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: folder) }
  return try work(folder.path)
}

/// The process whose number a program wrote to a file.
func processNamed(in file: String) throws -> pid_t {
  let text = try String(contentsOfFile: file, encoding: .utf8)
  guard let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
    throw Refused("\(file) names no process: \(text)")
  }
  return pid
}

/// Holds until a program of the test's has written it. One that has not within `timeThatOnlyAFaultTakes` fails the test,
/// and is let go of as the test ends by that.
func waitForFile(_ path: String) throws {
  let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
  while !FileManager.default.fileExists(atPath: path) {
    if ContinuousClock.now > limit {
      throw Refused(
        "\(path) is not there after \(timeThatOnlyAFaultTakes): look at the program that is to write it"
      )
    }
    usleep(10_000)
  }
}

/// What `work` gives with the first bound by which its program had come to what the test looks at: it gives nil where the program
/// was stopped before that. The bound begins with the program's start, or is a time to end that something else of the test
/// uses up each time: so no wait can make the order of the two certain, nor can a bound that only a fault takes, and a machine that
/// is held needs a longer one. A test whose program does not come to it within the longest fails.
func withTheFirstBound<Made>(
  byWhichTheProgram hasCome: String, _ work: (Duration) throws -> Made?
) throws -> Made {
  let bounds = [1, 2, 4, 8, 16, 32, 64].map { Duration.seconds($0) }
  for bound in bounds {
    if let made = try work(bound) { return made }
  }
  throw Refused(
    "no program \(hasCome) before it was stopped, with a bound of \(bounds.map { "\($0)" }.joined(separator: ", ")): look at "
      + "what it does before that")
}

/// Its end once it has one, or nil where it still runs after `timeThatOnlyAFaultTakes`.
func endOnceThere(of program: borrowing Running) throws -> End? {
  let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
  while true {
    // before the time is looked at, so that one that ended while this process was held is not missed
    if let end = try program.howItEnded() { return end }
    if ContinuousClock.now > limit { return nil }
    usleep(10_000)
  }
}

/// Whether a process that is no program of this one's ends within `timeThatOnlyAFaultTakes`: a busy machine may take a
/// while to end what was killed.
func hasEndedOnceThere(_ pid: pid_t) throws -> Bool {
  let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
  while try isRunning(pid) {
    if ContinuousClock.now > limit { return false }
    usleep(10_000)
  }
  return true
}

/// Whether a process that is to be gone ends, as `hasEndedOnceThere` looks. It is killed only where it was seen to run at
/// the last look: the number of one that has ended may be another process's.
func hasEndedOrIsKilled(_ pid: pid_t) throws -> Bool {
  let hasEnded = try hasEndedOnceThere(pid)
  if !hasEnded { kill(pid, SIGKILL) }
  return hasEnded
}

/// Whether a process runs as this is called, by one look: for one that is to be left running, and by `!` for one that is to
/// be gone by now, where `hasEndedOrIsKilled` would give it time to end. It is killed where it runs, and only then, as
/// there. It is the last look at a process: after one that saw it gone the number may be another's.
func wasRunningAndIsKilled(_ pid: pid_t) throws -> Bool {
  let wasRunning = try isRunning(pid)
  if wasRunning { kill(pid, SIGKILL) }
  return wasRunning
}

/// The words that start the test program in that place.
func testProgram(in place: Place) throws -> [String] {
  [try besideTheTests("signalled-program")] + (try place.words)
}

func besideTheTests(_ program: String) throws -> String {
  var folder = Bundle(for: Marker.self).bundleURL
  while folder.path != "/" {
    let path = folder.appending(path: program).path
    if FileManager.default.isExecutableFile(atPath: path) { return path }
    folder.deleteLastPathComponent()
  }
  throw Refused("\(program) is in no folder that holds the tests: swift test builds it")
}

/// A class of this test image, by which Foundation finds its bundle.
private final class Marker {}

/// What a place of the test program with no file left to open says of its refusal before it, where the refusal gives by its
/// value why the system's processes could not be read, and where it gives none.
let causeGiven = "why the processes were not read: \"no file was left to open\""
let noCauseGiven = "why the processes were not read: nil"

let stopAfter1Second = End.stoppedByThisProcess(Stop(after: .seconds(1), isKilled: false))

let saidOfItsBound =
  ". End what it waited for (a test that hangs, a lock another process holds), or give stoppingAfter: a longer time"

let stoppedAfter1Second =
  "its stop past its bound of 1 s: \(isAskedAlone)" + saidOfItsBound

/// The bound that a program ran past, and nil for another end. For the calls that give a program 10 seconds to end: a machine
/// that is held for so long has it killed, with nothing wrong.
func boundThatStopped(_ end: End?) -> Duration? {
  if case .stoppedByThisProcess(let stop) = end { stop.after } else { nil }
}

/// The words of a program that one of those calls ended past a bound of 1 second, as where it was not killed: for a text of
/// another process, whose end is no value.
func asWhereItWasNotKilled(_ text: String) -> String {
  let past = "its stop past its bound of 1 s: "
  return text.replacing(past + isKilled, with: past + isAskedAlone)
}

let stoppedByItsCaller = "its stop by its caller: \(isAskedAlone)"

let isAskedAlone =
  "it was asked to end, and neither it nor its group was killed (what it had started in groups of its own may have been)"

let isKilled = saidOfTheKillWithTheAdvice(of: "it")

/// For whoever writes the program's start.
func saidOfTheKillWithTheAdvice(of program: String) -> String {
  saidOfTheKill(of: program)
    + ". What gives a program longer to clean up once it is asked to end is endingWithin: at its start by Running"
}

func saidOfTheKill(of program: String) -> String {
  "\(program), or a process of its group, was killed with its cleanup undone, so what that was to remove or to end may be left"
}

/// The text of a place that says how long after the signal its call was over, without that and without the kill of its program.
/// For the calls that give a program `Running.timeToEnd`: a machine that is held for so long has it killed, with nothing wrong, and
/// a kill any sooner fails the test.
func withoutTheKillOfOneThatHadItsTimeToEnd(
  _ text: String, of words: [String], sourceLocation: SourceLocation = #_sourceLocation
) throws -> String {
  let time = try #require(
    text.firstMatch(of: /the call was over ([0-9]+) ms after the signal came\n/), "\(text)",
    sourceLocation: sourceLocation)
  let kill = ". " + saidOfTheKill(of: Running.firstWords(of: words))
  if text.contains(kill) {
    let passed = Duration.milliseconds(try #require(Int(time.output.1)))
    try #require(passed >= Running.timeToEnd, "\(text)", sourceLocation: sourceLocation)
  }
  return text.replacing(time.output.0, with: "").replacing(kill, with: "")
}

/// What a refusal says last of a program that a SIGKILL ended which the call that throws did not send.
let saidOfASIGKILL: String = {
  let whoSentIt =
    ". This call did not send the SIGKILL that ended the program itself, and who did is not known here"
  #if os(Linux)
    return whoSentIt
      + ". Where memory runs out the kernel sends one, and to what this library starts before most others, where the system let it "
      + "raise their score for that: grep oom_kill /proc/vmstat shows how many processes the kernel has killed so since the system "
      + "started. 0 says that it was not the kernel for want of memory, and a number that grows as the program is run again and ends "
      + "so again that it most likely was. That number says nothing of a service that ends programs before memory runs out, as "
      + "systemd-oomd: journalctl -u systemd-oomd run as root shows what that one ended. dmesg run as root shows the kernel's log, "
      + "which names each process that the kernel killed for want of memory"
  #else
    return whoSentIt
      + ". ls -t ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports shows the reports that the system writes, the newest "
      + "of each folder first, and those of the second folder to root and to administrators alone: one named by the "
      + "program, within a second or two of its end, where the system ended it, as for a code signature that is broken; and, by Apple's documentation, one named JetsamEvent where memory ran out"
  #endif
}()

let limitOfOpenFiles =
  ". Close files that this process holds open, or raise its limit of open files (ulimit -n)"

/// As an end says it of the program of that number where no file was left to open, and as a refusal does, which gives what mends
/// that too where nothing asked this process to end.
func whatItStartedIsNotKnown(
  of pid: some StringProtocol, when: String = "", why: String = "no file was left to open"
) -> String {
  "What the program \(pid) had started may still run, which is not known, as the system's processes could not be read\(when) "
    + "(\(why)): look for it with ps -eo pid,ppid,pgid,args, by the pgid \(pid) where it stayed in the program's group and else by its "
    + "words, and end what you know to be the program's"
}

/// As a refusal gives a path in a command, also where the folder of the temporary files has a space in its name.
func quoted(_ path: String) -> String {
  let isPlain = path.allSatisfy {
    $0.isASCII && ($0.isLetter || $0.isNumber || "/._-+:,@%=".contains($0))
  }
  return isPlain
    ? path
    : "'\(path.unicodeScalars.split(separator: "'", omittingEmptySubsequences: false).map(String.init).joined(separator: #"'\''"#))'"
}
