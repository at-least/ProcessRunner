import Foundation
import ProcessRunner

/// Seconds that no run with the library right uses up, on a machine that is held for a minute too. A test gives them to a
/// program that ends as soon as it is asked to (`endingWithin:`), so that it is not killed first; to a wait for a program
/// that ends by itself, and to each look below for what a program has done; and as the most that may pass where the library
/// is to end a program at once. It has to stay below the 300 seconds that the program of such a test runs for (`sleep 300`,
/// `runningFor300Seconds`), so that one which a fault left alone is not taken for one that was ended.
let secondsThatOnlyAFaultTakes = 120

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
  let state = try attempt(["ps", "-o", "stat=", "-p", "\(pid)"]).text
  return !state.isEmpty && (!state.hasPrefix("Z") || state.contains("l"))
}

/// Holds until a program of the test's has written it. One that has not within `secondsThatOnlyAFaultTakes` fails the test,
/// and is let go of as the test ends by that.
func waitForFile(_ path: String) throws {
  let limit = ContinuousClock.now + .seconds(secondsThatOnlyAFaultTakes)
  while !FileManager.default.fileExists(atPath: path) {
    if ContinuousClock.now > limit {
      throw Refused(
        "\(path) is not there after \(secondsThatOnlyAFaultTakes) seconds: look at the program that is to write it"
      )
    }
    usleep(10_000)
  }
}

/// Its end once it has one, or nil where it still runs after `secondsThatOnlyAFaultTakes`.
func endOnceThere(of program: borrowing Running) throws -> End? {
  let limit = ContinuousClock.now + .seconds(secondsThatOnlyAFaultTakes)
  while true {
    // before the time is looked at, so that one that ended while this process was held is not missed
    if let end = try program.howItEnded() { return end }
    if ContinuousClock.now > limit { return nil }
    usleep(10_000)
  }
}

/// Whether a process that is no program of this one's ends within `secondsThatOnlyAFaultTakes`: a busy machine may take a
/// while to end what was killed.
func hasEndedOnceThere(_ pid: pid_t) throws -> Bool {
  let limit = ContinuousClock.now + .seconds(secondsThatOnlyAFaultTakes)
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

/// As a refusal says it to who gave the bound.
let stoppedAfter1Second =
  "its stop past its bound of 1 s, with its group: end what it waited for (a test that hangs, a lock another process "
  + "holds), or give it longer (stoppingAfter:)"

/// As a refusal gives a path in a command, also where the folder of the temporary files has a space in its name.
func quoted(_ path: String) -> String {
  let isPlain = path.allSatisfy {
    $0.isASCII && ($0.isLetter || $0.isNumber || "/._-+:,@%=".contains($0))
  }
  return isPlain ? path : "'\(path.replacing("'", with: #"'\''"#))'"
}
