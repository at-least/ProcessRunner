/// How much longer each time here is than the one before it, so that what is bound by the shorter one has ended, and said
/// so, before the longer one is over.
private let timeToSayWhatWasNotFound: Duration = .seconds(60)

/// Seconds that no run with the library right uses up, on a machine that is held for a minute too. A test gives them to a
/// program that ends as soon as it is asked to (`endingWithin:`), so that it is not killed first; to a wait for a program
/// that ends by itself, and to each look for what a program has done; and as the most that may pass where the library is to
/// end a program at once.
public let timeThatOnlyAFaultTakes: Duration = .seconds(120)

/// Of a place's wait for a program that ends once a file is there: the look that is made before that file is written says
/// first what it did not find.
public let boundOfAWaitBesideALook = timeThatOnlyAFaultTakes + timeToSayWhatWasNotFound

/// The time that a place of the test program has, but where its test gives it less (`textInOneLog`): a look or a wait
/// inside it that finds nothing says so before the place is stopped.
public let boundOfAPlace = boundOfAWaitBesideALook + timeToSayWhatWasNotFound

/// For how long a program runs that is to be ended, or to be found running: one that a fault leaves alone ends by itself
/// then, and no sooner than each look for its end, and the place that started it, are over. So it is taken neither for one
/// that was ended nor for one that ended as it was asked.
private let timeThatAProgramRuns = boundOfAPlace + timeToSayWhatWasNotFound

/// The same, for the text of a program: `sleep \(secondsThatAProgramRuns)` in a shell, `time + \(secondsThatAProgramRuns)`
/// in perl.
public let secondsThatAProgramRuns = Int(timeThatAProgramRuns / .seconds(1))

/// The words of a program that does nothing until it is ended, and ends by itself after `secondsThatAProgramRuns`.
public let sleeping = ["sleep", "\(secondsThatAProgramRuns)"]

/// For a shell: goes on once `condition`, a command, fails, and ends the shell with 5 where that is not so after
/// `secondsThatAProgramRuns`, so that one which a fault leaves alone ends by itself. In short turns, as a shell does what it
/// traps for a signal only between two programs.
public func holdingInAShell(while condition: String) -> String {
  let turn: Duration = .milliseconds(50)
  return "i=0; while \(condition); do [ $i -lt \(Int(timeThatAProgramRuns / turn)) ] || exit 5; "
    + "sleep \(turn / .seconds(1)); i=$((i + 1)); done"
}

/// For a shell, as `holdingInAShell(while:)`. `file` is a word of the shell's, as `"$1"`, with its quotes.
public func holdingInAShell(untilThereIs file: String) -> String {
  holdingInAShell(while: "[ ! -e \(file) ]")
}

/// For a shell: runs for `secondsThatAProgramRuns` and ends with 5, in short turns as `holdingInAShell(while:)`.
public let runningInAShell = holdingInAShell(while: "true")

/// Seconds that a program takes to end once it is asked to: one that ended at once would often be over before a library that gives it
/// no time had killed it, and nothing would tell of that fault.
public let secondsToEndOnceAsked = 0.5

/// The words of a program that sends the process that started it a SIGINT by itself, then runs as `runningInAShell`, and takes
/// `secondsToEndOnceAsked`.
public let sendingSIGINTToItsParent = [
  "sh", "-c",
  "trap 'trap \"\" INT TERM; sleep \(secondsToEndOnceAsked); exit 0' INT TERM; kill -INT $PPID; "
    + runningInAShell,
]
