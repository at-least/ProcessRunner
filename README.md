# ProcessRunner

Starts a program from Swift and waits for it up to a bound, or with none where you ask for that. A program past its
bound is ended with everything it started; where a wait gives you its end, what it started runs on. For macOS 15 and
Linux, with no dependency.

```swift
import ProcessRunner

do {
  // ended past a minute, with every process it started
  let (end, output, errors) = try attempt(
    ["git", "status", "--short"], stoppingAfter: .seconds(60))
  print(end == .exited(0) ? output : "\(errors)\ngit ended with \(end)")

  // its output and its errors in the order they were written, to be shown and not to be read as data
  let (ofTheCheck, log) = try attemptInOneLog(["git", "fsck", "--no-dangling"])
  print("\(log)\ngit ended with \(ofTheCheck)")

  let version = try answer(["git", "--version"])
  print(version)
} catch {
  print("refused: \(error)")
}
```

Add it to `Package.swift`, with the newest of its [tags](https://github.com/at-least/process-runner/tags): the first line
to the package's dependencies, the second to those of each target that uses it.

```swift
.package(url: "https://github.com/at-least/process-runner.git", exact: "<version>")
.product(name: "ProcessRunner", package: "process-runner")
```

## What it is for

A tool or a test that runs other programs has to end them too. Foundation's `Process` ends the one program it started,
and leaves what that one started running: a test run past its time, a server a script put in the background, the process
`swift test` keeps its tests in. Here a program past its time, one that is let go of and, at a signal to your
process, one of the work's (see [Signals](#signals)) is ended with every process of its group and of the groups it
started: asked first, and killed 10 seconds later. `run`, `answer`, `attempt`, `attemptInOneLog` and each wait leave running
what the program started, a server that a script put in the background too, where they give its end. A program that has ended
and is let go of with no such wait takes with it what it left in its group. A program that cleans up when it is asked to end, as
one that deletes what it made, or ends what it started and waits for that, is killed in the midst of it where that takes longer:
give it its time at its start, by `Running`'s `endingWithin: .seconds(60)`.

- `run` runs a program to its end, and throws unless that is exit status 0. Its call says where the program writes: with
  `output: .ofThisProcess, errors: .ofThisProcess` the program itself writes into your process's own output and errors,
  and your process neither sees nor changes what it writes; `.file(path)` given for either sends that one into the file
  there, which is emptied first. Where the errors went to a file, what it throws for a program that ended by itself names
  that file.
- `answer` gives what a program printed to its output, and throws with its last errors unless it ends with exit
  status 0. What such a one wrote to its errors, as a warning, it leaves out: `attempt` gives that.
- `attempt` gives how a program ended, whatever the end, and what it printed to its output and to its errors, the two apart:
  for whoever reads the output, as a program that succeeds may write a warning to its errors.
- `attemptInOneLog` gives how it ended and both in one text, in the order they were written, for whoever shows that to a
  reader. No data is to be read from it, as nothing tells a warning in it from the output.
- These three give what a program printed as a text in your process's memory, so each bounds it: 64 MiB for the output and as
  many for the errors, `programOutputBound`, unless the call has another in `outputUpTo:`. A program that prints more is ended,
  and the call throws: a part is never given as the whole. An output that is no UTF-8 is refused too, but in a log, which
  shows U+FFFD in place of such bytes, as the errors of `attempt` do. A larger output, or one of other bytes, is one for `run`
  with `output: .file(path)` and `errors: .file(another)`: it throws unless the program ends with exit status 0, and leaves both
  files as they were written also then, for you to read in parts.
- `Running` is a program under way. Its start takes `output:` and `errors:` as `run` does, and `input:`, the path of a
  file the program reads; without it the program reads nothing. `wait` gives its end, also after `askToEnd()` asked it
  to end, or gives it back when it still runs after a time. `wait(stoppingAfter: programTimeBound)` gives it the hour that
  `run` and the three calls above give a program unless they are told another bound. `end()` ends it now and gives its end:
  for a server that your process is done with. `howItEnded()` gives its end, or nil while it runs, and
  waits for nothing, for a caller that looks at several programs. `waitWithNoBound()` gives its end however long it
  runs: for a server of the work's that is to run until a signal ends your process, and for a program whose words your
  own caller gave, where a bound is that caller's to set. `pid` is its number, and `processes()` gives those of all the
  processes it runs as, to look at one that hangs before it is ended. `endWhatItStartedThenItself()` ends one that passes on
  another's output so that it writes all of it, and with it what it started, also where it ends by itself once that other
  one has ended. `killThenEndWhatItStarted()` kills the program at once, and lets the filters it writes to end by
  themselves.

A program's end is an `End`: `.exited` with its status, `.signaled` with the signal, or `.stoppedByThisProcess` where it was
ended before it was done. The `Stop` of the last says which bound it ran past, if one did, whether it was killed with its
cleanup undone, and what of it may still run. That is `mayStillRun`, nil where nothing is: the numbers of the process groups
that were still there 10 seconds after they were killed, as one that waits for a disk is, or that run as another user; or that
it is not known, as the system's processes could not be read, on Linux where no file is left for your process to open, or where
more run than this library has room for. Print the end, as by `"\(end)"`, and all of that is said, with how to look for what is
left. A `case .stoppedByThisProcess:` that prints words of its own leaves it out, unless it reads `mayStillRun`.

`run` and `answer` throw a `Refused` for each end but exit status 0, with the same words and the `end`. Where `attempt`,
`attemptInOneLog` or `answer` throws for what the program printed, as for more than its bound, the `end` is there too where the
program was stopped, and of `answer` where it failed by itself. It is never `.exited(0)`: a program that ended so did what it was
to do, and what is wrong is another thing. A wait throws where a
signal ended it (see [Signals](#signals)) and where your process took the program's end by another way, as by a wait for any
child: the program's number may be another's then, so nothing more is sent to what it left, which runs on, and what is thrown
says so, that of a signal too. `end()`, `endWhatItStartedThenItself()` and `killThenEndWhatItStarted()` throw too where the program
had ended by itself and something of what it left may still run. Where nothing had asked it to end and the processes cannot be
read, they give its end, and what it had started in groups of its own runs on with no word of it, as no look would name that
once the program has ended. The `mayStillRun` of a `Refused` is that value beside its words. Letting go of a program and
`askToEnd()` say nothing. `processes()`, which ends nothing, throws where the processes cannot be read, as it cannot name them.

Where your process ignores SIGCHLD or handles it with SA_NOCLDWAIT, the system keeps the end of no program for it: every
start is refused then. On Linux that is so too where your process was started with SIGCHLD ignored; on macOS one that was
started so, and does nothing of its own about it, runs its programs as ever. Call `signal(SIGCHLD, SIG_DFL)` before the
start and after whatever ignores SIGCHLD; or, where your process is to handle SIGCHLD, give it a handler without
SA_NOCLDWAIT; or, on Linux, have your process started by one that does not ignore SIGCHLD.

Each takes its words as a list, so no shell reads them, and finds the program on the `PATH` of the variables it starts
with; where they hold none, a program named without a `/` is refused. They are your process's own, unless the call says
otherwise: `environment: .ofThisProcess(adding: ["LANG": "C"], leavingOut: ["TOKEN"])` changes them, and
`environment: .only(["PATH": path])` gives the program those named and no other. A program that cannot be started is
refused by `Refused`, whose description says why and what to do. Where your tool knows better, as which package holds a program
that no folder of the PATH does, throw `refused.replacingDescription(with: "…")`: your words, and the `notOnThePath`, the `end` and
the `mayStillRun` of the refusal, which code further out may read.

## Signals

The first program started takes SIGINT, SIGTERM, SIGHUP and SIGPIPE for your whole process, as the programs lead groups
of their own, which a key of the terminal does not reach. What becomes of a program at such a signal is said at its
start: it is the work's, which ends at the first signal, or the cleanup's, which runs to its end.

At the first signal the programs of the work are asked to end, by SIGINT where the signal is that and by SIGTERM at any
other, but none that `askToEnd()` asked before. The wait under way ends them, then what they started in groups of their
own, and throws, so your process can clean up and end by itself: `interruptingSignal` is that signal. After it each
start of the work's, by `Running` or by any of the calls that make one, throws and starts nothing, so your work ends at
its next program, also where the signal came between two; work that starts no program asks `refuseIfInterrupted()`,
which throws then too.

What has to be done all the same is your cleanup: what removes, ends or gives back what the work made. Give each such
start `atASignal: .runsAsCleanup`, which `run`, `attempt`, `attemptInOneLog` and `answer` take only together with a bound,
`stoppingAfter:`. Its program is sent nothing at the first signal, whether that comes before the start, during it or
while the program runs, and no wait for it throws for the signal. A start of the cleanup's in a `defer`:

```swift
import ProcessRunner

/// Does the work, then removes the folder the work wrote, also where a signal ended the work.
func doThenRemove(_ folder: String, _ work: () throws -> Void) throws {
  defer {
    do {
      try run(
        ["rm", "-rf", folder], output: .ofThisProcess, errors: .ofThisProcess,
        stoppingAfter: .seconds(60), atASignal: .runsAsCleanup)
    } catch {
      print("\(folder) is left: \(error)")
    }
  }
  try work()
}
```

Look for your cleanup's starts in each `defer`, `catch` and `deinit`, in the `ended` of a `SignalReport`, in what runs
after the work, and in the helpers those call. Mark them also where they mostly run with no signal come: a signal that
comes while one runs ends it, if it is not marked. Mark none that goes on with the work, as a second try in a `catch`
does. A helper that your work calls too takes the mark from its caller, by a parameter
`atASignal: AtASignal = .endsAsWork` that it gives on to its start, beside a bound that is right for both. A start of
the cleanup's left unmarked is ended at a signal, and skipped after one: its refusal names the program that was not
started, but where the start is written with `try?` nobody sees it.

A program of the cleanup's that hangs is not ended by the first Ctrl-C, but by a second SIGINT or SIGTERM. Where nobody
can send that, as after a closed terminal, it runs until the bound of its wait, and without end in `waitWithNoBound()`.
A server that your work runs beside its other programs is marked so too where a signal is not to end the waits by it: end it
by `end()` once those are over.

As its wait does not throw for the signal, a start of the cleanup's in the midst of the work does not stop the work: the
next start of the work's does, or `refuseIfInterrupted()`.

What the work's programs started in groups of their own is read in the milliseconds before they are asked to end, so it
is ended too where its program ends at once at that. Two are missed, as the system no longer names them as started by
the program: a process whose parent had ended before that look, unless both it and that parent ran as `askToEnd()` asked
the program, and one started after the look whose parent has ended by the time the wait ends the program. To say
something of a signal as it comes, give `setSignalReport` a `SignalReport` before the first program.

A shell that runs a script starts what the script runs by `&` with SIGINT ignored. At a SIGINT nothing asks such a
process of the group of a program of the work's to end, unless it takes that signal by itself, and it is killed once the
program's time to end is over. The library still sends no SIGTERM after the SIGINT: that would be a second signal to a
program that handles them as this library does, and end it at once with its cleanup undone.

A SIGINT or a SIGTERM that comes after the first signal, whichever that was, forces the end: your process ends at once,
its cleanup undone, with its programs killed, the cleanup's too, but not what they started in groups of their own. A
SIGPIPE or a SIGHUP after the first signal does nothing, for the reason `handleSignals()` gives.

Where one of the four has a handler by then, which your process has set or a library in it, as one that reports crashes, every
start is refused, and so is `handleSignals()`: that handler would never be called again. Call `handleSignals()` before it is
set, which leaves that signal to it, so that nothing here is asked to end at it; or set none, and do its work by
`setSignalReport` as the signal comes, and after it by the cleanup's starts, once a start or a wait of the work's has thrown.

A signal your process was started with ignored stays ignored, as nohup and a shell mean it to (nohup ignores SIGHUP, a
shell SIGINT for a program it starts in the background): of the four it is not taken, and each program starts with it
ignored too. Where SIGTERM is such a one, the programs of the work are asked to end by the signal that came, whichever
that is. A SIGPIPE that your process ignores itself stays ignored too, whether it does so before its first program or
after, as a network library does to read the error of a write whose reader is gone. SIGINT, SIGTERM and SIGHUP are taken
by the first program, or by `handleSignals()` where your process calls that first, though your process ignores them by
then; what it sets for one of them after that takes the place of the library's handling. Every signal but those ignored
when your process was started starts at its default in a program, though your process ignores it.

## License

MIT (`LICENSE`).
