import Foundation
import ProcessRunner

/// Seconds that no run with the library right uses up, on a machine that is held for a minute too. A test gives them to a
/// program that ends as soon as it is asked to (`endingWithin:`), so that it is not killed first; to a wait for a program
/// that ends by itself; and as the most that may pass where the library is to end a program at once. The program of such a
/// test runs for longer (`sleep 300`), so that one which a fault left alone is not taken for one that was ended.
let secondsThatOnlyAFaultTakes = 120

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

/// One killed and not yet waited for is a zombie: none that runs.
func isRunning(_ pid: pid_t) throws -> Bool {
  let state = try attempt(["ps", "-o", "stat=", "-p", "\(pid)"]).text
  return !state.isEmpty && !state.hasPrefix("Z")
}

/// Holds until a program of the test's has written it. One that has not within 60 seconds fails the test, and is let go
/// of as the test ends by that.
func waitForFile(_ path: String) throws {
  let limit = ContinuousClock.now + .seconds(60)
  while !FileManager.default.fileExists(atPath: path) {
    if ContinuousClock.now > limit {
      throw Refused(
        "\(path) is not there after 60 seconds: look at the program that is to write it")
    }
    usleep(10_000)
  }
}

/// Its end once it has one, or nil where it still runs after 60 seconds.
func endOnceThere(of program: borrowing Running) throws -> End? {
  let limit = ContinuousClock.now + .seconds(60)
  while true {
    // before the time is looked at, so that one that ended while this process was held is not missed
    if let end = try program.howItEnded() { return end }
    if ContinuousClock.now > limit { return nil }
    usleep(10_000)
  }
}

/// Whether a process that is no program of this one's ends within 60 seconds.
func hasEndedOnceThere(_ pid: pid_t) throws -> Bool {
  let limit = ContinuousClock.now + .seconds(60)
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

/// Whether a process that is to be left running does, which is killed then, and only then, as for `hasEndedOrIsKilled`.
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
