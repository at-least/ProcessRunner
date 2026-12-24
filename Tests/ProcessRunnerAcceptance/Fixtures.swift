import Foundation
import ProcessRunner
import Testing

/// Seconds that no run with the library right uses up, on a machine that is held for a minute too. A test gives them to a
/// program that ends as soon as it is asked to (`endingWithin:`), so that it is not killed first; to a wait for a program
/// that ends by itself, and to each look below for what a program has done; and as the most that may pass where the library
/// is to end a program at once. It has to stay below the 300 seconds that the program of such a test runs for (`sleep 300`,
/// `runningFor300Seconds`), so that one which a fault left alone is not taken for one that was ended.
let timeThatOnlyAFaultTakes: Duration = .seconds(120)

/// The seconds that a program of the tests' own has, but where its test gives it fewer (`textInOneLog`). More than `timeThatOnlyAFaultTakes`, which each look inside it has
/// (Tests/SignalledProgram/main.swift), so that a look which finds nothing says what it looked for before the program is stopped.
/// Fewer than the 300 seconds that the programs it starts run for, so that one which a fault leaves alone is not waited for until it
/// ends by itself.
let boundOfAPlace: Duration = timeThatOnlyAFaultTakes * 2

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
  if end != wanted {
    Issue.record(
      "it ended with \(end), and is to end with \(wanted). It printed: \(text)",
      sourceLocation: sourceLocation)
  }
  return text
}

/// Where a program writes whose words a test does not look at. One that a fault leaves running holds the files it was given
/// open: were they this process's own, `swift test`, which reads those by a pipe, would print nothing more until it ends.
let nowhere = OutputDestination.file("/dev/null")

/// For a shell, to run for some 300 seconds and end with 5, so that one which a fault leaves alone ends by itself. In short
/// turns, as a shell does what it traps for a signal only between two programs.
let runningFor300Seconds =
  "i=0; while [ $i -lt 6000 ]; do sleep 0.05; i=$((i + 1)); done; exit 5"

/// The words of a program that runs until the file is there, then does what `ending` says. Without the file it ends with 5
/// after some 300 seconds, so that one which a fault leaves alone ends by itself.
func runningUntilThere(_ file: String, then ending: String) -> [String] {
  [
    "sh", "-c",
    #"i=0; while [ ! -e "$1" ]; do [ $i -lt 6000 ] || exit 5; sleep 0.05; i=$((i + 1)); done; "#
      + ending, "sh", file,
  ]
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

/// One killed and not yet waited for is a zombie: none that runs. On Linux one whose main thread alone has ended is shown as
/// a zombie too, and with an l, as it has more threads: it runs.
func isRunning(_ pid: pid_t) throws -> Bool {
  let state = try attempt(["ps", "-o", "stat=", "-p", "\(pid)"]).output
  return !state.isEmpty && (!state.hasPrefix("Z") || state.contains("l"))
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
  ". End what it waited for (a test that hangs, a lock another process holds), or give it longer to run by stoppingAfter:"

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

let isKilled = saidOfTheKill(of: "it")

func saidOfTheKill(of program: String) -> String {
  "\(program), or a process of its group, was killed with its cleanup undone, so what that was to remove or to end may be left. "
    + "What gives a program longer to clean up once it is asked to end is endingWithin: at its start by Running"
}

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
