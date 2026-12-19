import Foundation
import ProcessRunner

/// What a process that a signal ends does, by the first word: each starts a program, which the second word names a file
/// to write for, and cleans up after.
let words = CommandLine.arguments.dropFirst()
let place = words.first ?? ""
let file = words.dropFirst().first ?? "/dev/null"

/// By the system alone, as the report calls it in the signal handler.
private func write(_ text: StaticString) {
  #if canImport(Darwin)
    _ = unsafe Darwin.write(STDOUT_FILENO, text.utf8Start, text.utf8CodeUnitCount)
  #else
    _ = unsafe Glibc.write(STDOUT_FILENO, text.utf8Start, text.utf8CodeUnitCount)
  #endif
}

if place != "with-no-report" {
  unsafe setSignalReport(
    SignalReport(
      came: { _, isFirst, _ in write(isFirst ? "came first\n" : "came again\n") },
      passedOn: { _, isFirst in write(isFirst ? "passed on first\n" : "passed on again\n") },
      ended: { print("ended \($0.words), killed \($0.isKilled), still runs \($0.stillRuns)") }))
}

/// Its trap says that the signal reached it.
let trapping = """
  trap 'echo forwarded > "$1"; exit 1' INT
  : > "$1.ready"
  [ "$2" = asks ] && kill -INT $PPID
  i=0; while [ $i -lt 200 ]; do sleep 0.05; i=$((i + 1)); done
  """

func untilReady() {
  while !FileManager.default.fileExists(atPath: "\(file).ready") { usleep(10_000) }
}

func work() throws {
  switch place {
  case "in-a-wait", "with-no-report":
    try run(["sh", "-c", trapping, "sh", file, "asks"])
  case "before-a-wait":
    let program = try Running(["sh", "-c", trapping, "sh", file])
    untilReady()
    raise(SIGINT)
    _ = try program.wait()
  case "ignored":
    let program = try Running(
      ["sh", "-c", #"trap '' INT TERM; : > "$1.ready"; sleep 60"#, "sh", file], endingWithin: 1)
    untilReady()
    raise(SIGINT)
    _ = try program.wait()
  case "group":
    // a process it leaves behind writes half a second after it
    let late = """
      sh -c ': > "$1.ready"; while kill -0 "$2" 2>/dev/null; do sleep 0.05; done; sleep 0.5; echo late > "$1"' \
        sh "$1" $$ &
      while [ ! -e "$1.ready" ]; do sleep 0.01; done
      kill -INT $PPID
      wait
      """
    try run(["sh", "-c", late, "sh", file])
  case "twice":
    let script = """
      trap '' INT
      echo $$ > "$1"
      kill -INT $PPID
      sleep 0.3
      kill -INT $PPID
      sleep 60
      """
    try run(["sh", "-c", script, "sh", file])
  case "between-programs":
    try run(["true"])
    raise(SIGTERM)
    try refuseIfInterrupted()
  case "reader-gone":
    // no program has been started, which would do it
    handleSignals()
    raise(SIGTERM)
    // each line written after the reader is gone raises one
    raise(SIGPIPE)
    try refuseIfInterrupted()
  default: throw Refused("no such place: \(place)")
  }
  print("the work went on")
}

do {
  try work()
} catch {
  print("refused: \(error)")
}
// one begun after the signal is let run to its end
try? run(["echo", "cleaned up"])
exit(interruptingSignal.map { 128 + $0 } ?? 0)
