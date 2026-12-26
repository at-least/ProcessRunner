# ProcessRunner

Agents write this project entirely, and it is fully optimized for agent vibe coding and debugging.

Starts a program from Swift and waits for it up to a bound, or with none where you ask for that. A program past its
bound is ended with everything it started. Where a wait gives you a program's end, what it started runs on. For macOS 15 and
Linux, with no dependency. It needs Swift 6.2 or newer.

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
`swift test` keeps its tests in.

Here a program is ended where

- it runs past the bound of its wait;
- it prints more than the bound of a call that gives you its text;
- your code lets go of it, or ends it by a call;
- a signal asks your process to end, and the program is one of the work's (see [Signals](#signals)).

What is ended with it is every process of its group and of the groups it started. Each group is asked to end first, and killed
10 seconds later where it still runs.

A program that cleans up when it is asked to end may need longer than that, as one that deletes what it made, or one that ends
what it started and waits for it. It is killed in the midst of its cleanup then. Give it its time at its start, by `Running`'s
`endingWithin: .seconds(60)`.

`try Running.mostTimeToEnd(endingWithin: .seconds(60))` is the longest that ending such a program waits, beside the time that reading the
system's processes takes. Your process needs that itself where another program ends it after a time, as systemd does by TimeoutStopSec.

A program that ends by itself is another case. `run`, `answer`, `attempt`, `attemptInBytes`, `attemptInOneLog` and each wait that gives
its end leave running what it started, a server that a script put in the background too. A program that has ended and is let go of with
no such wait takes with it what it left in its group.

## The calls

`run`, `answer`, `attempt`, `attemptInBytes`, `attemptInOneLog` and the start of `Running` each take `input:`, the path of a file that the
program reads. Without it the program reads nothing.

- `run` runs a program to its end, and throws unless that is exit status 0. Its call says where the program writes.
  - With `output: .ofThisProcess, errors: .ofThisProcess` the program itself writes into your process's own output and errors. Your
    process neither sees nor changes what it writes.
  - `.file(path)` given for either sends that one into the file there, which is emptied first. Where the errors went to a file,
    what `run` throws for a program that ended by itself names that file. Where the path is one of a pipe with a name, the start holds,
    with no bound, until something else has opened the pipe's other end.
- `answer` gives what a program printed to its output, and throws with its last errors unless it ends with exit
  status 0. What a program that succeeds wrote to its errors, as a warning, `answer` leaves out: `attempt` gives that.
- `attempt` gives how a program ended, whatever the end, and what it printed to its output and to its errors, the two apart. It is
  for whoever reads the output, as a program that succeeds may write a warning to its errors.
- `attemptInBytes` is `attempt` for an output that may hold any byte, as names of files and what a git repository holds: it gives the
  output as an array of the bytes that the program wrote, the line ends at its end too. For a reader
  `String(decoding: output, as: UTF8.self)` is a text of it.
- `attemptInOneLog` gives how it ended and both in one text, in the order they were written, for whoever shows that to a
  reader. No data is to be read from it, as nothing tells a warning in it from the output.
- `Running` is a program under way, for all that the five above do not do.

### What four of them give of what a program printed

`answer`, `attempt`, `attemptInBytes` and `attemptInOneLog` give what a program printed in your process's memory, so each bounds it, by
`programOutputBound` unless the call has another in `outputUpTo:`:

- `answer`, `attempt` and `attemptInBytes` by 64 MiB for the output and as many for the errors;
- `attemptInOneLog` by 64 MiB for the output and the errors together. A program that prints three quarters of that to each is ended by
  it, and given by `attempt`.

A program that prints more is ended, and the call throws: a part is never given as the whole.

An output that is no UTF-8 is refused too by `answer` and `attempt`, whose refusal names `attemptInBytes`, which gives it. A log is not
refused: it shows U+FFFD in place of such bytes, and so do the errors of `attempt` and `attemptInBytes`.

A larger output is one for `run` with `output: .file(path)` and `errors: .file(another)`. It throws unless the program ends with exit
status 0. The files are left as they were written also then, for you to read in parts.

### A program under way

The start of `Running` takes `input:`, `output:` and `errors:` as `run` does.

- `wait(upTo:)` gives its end, or gives the program back where it still runs after that time.
- `wait(stoppingAfter: programTimeBound)` ends a program that runs past the bound, here the hour that `run` and the four calls
  beside it give a program unless they are told another.
- `waitWithNoBound()` gives its end however long it runs. It is for a server of the work's that is to run until a signal ends your
  process, and for a program whose words your own caller gave, where a bound is that caller's to set.
- `howItEnded()` gives its end, or nil while it runs, and waits for nothing, for a caller that looks at several programs.
- `askToEnd()` asks it to end and returns at once. A wait after it gives the end.
- `end()` ends it now and gives its end, for a server that your process is done with.
- `endWhatItStartedThenItself()` ends one that passes on another's output so that it writes all of it, and with it what it
  started. It does so also where the program ends by itself once that other one has ended.
- `killThenEndWhatItStarted()` kills the program at once, and lets the filters it writes to end by themselves.
- `pid` is its number, and `processes()` gives those of all the processes it runs as, to look at one that hangs before it is ended.

The bound of a wait begins once the program is started, and a start has none, that of the five calls neither: a pipe with a name holds it
as `input:` too, until something has opened that for writing.

## How a program is found, and its variables

Each call takes the program's words as a list, so no shell reads them. The program is looked for on the `PATH` of the variables it starts
with. Where they hold none, a program named without a `/` is refused.

The variables are your process's own, unless the call says otherwise:

- `environment: .ofThisProcess(adding: ["LANG": "C"], leavingOut: ["TOKEN"])` changes them;
- `environment: .only(["PATH": path])` gives the program those named and no other.

## How a program ended

A program's end is an `End`:

- `.exited`, with its status;
- `.signaled`, with the signal;
- `.stoppedByThisProcess`, with a `Stop`, where it was ended before it was done.

The `Stop` says which bound the program ran past, if one did, whether it was killed with its cleanup undone, and what of it may still
run. That last is `mayStillRun`, nil where nothing is. It holds one or both of these:

- the numbers of the process groups that were still there 10 seconds after they were killed. One that waits for a disk may be, and one
  that runs as another user;
- that it is not known what still runs, as the system's processes could not be read (see [Rare failures](#rare-failures)).

Print the end, as by `"\(end)"`, and all of that is said, with how to look for what is left. A `case .stoppedByThisProcess:` that prints words
of its own leaves it out, unless it reads `mayStillRun`. So does `_ = try program.end()`: `print(try program.end())` says it.

The end's words advise too: to end what the program waited for, and which arguments of the calls here give it longer, as `stoppingAfter:`. A
library or a tool that starts programs for its own callers, who have no such argument to give, prints the `whatHappened` of the `End`: the
same words, and what may still run, without either advice. Of what `run` and `answer` throw it is `refused.end?.whatHappened`.

### What is thrown

A program that cannot be started is refused by a `Refused`, whose description says why and what to do. It has no `end`, as nothing ran, but
in one rare case on Linux: the program ran and was ended again, as your process could not be given back its score for the kernel's choice out
of memory. `isOfAStartWhoseProgramRan` is true then, and in no other refusal. Read it where your code does its work again, or says that
nothing was done, for a start by `Running` that is refused.

`run` and `answer` throw a `Refused` for each end but exit status 0, with the same words as the end's and with the `end` itself.

`attempt`, `attemptInBytes`, `attemptInOneLog` and `answer` throw too for what the program printed, as for more than its bound. The
`end` is there then where the program was stopped, and of `answer` also where it failed by itself. It is never `.exited(0)`, but in the
rare case above: a program that ended so did what it was to do, and what is wrong is another thing. Where the program ended by itself and
that is not why the call is refused, `endThatIsNotTheCause` has its end, `.exited(0)` too.

These four have the program print into a folder of their own, in the temporary folder, and remove it. Where the system does not read back
what was printed, or refuses to remove the folder, that is left for you to look at. `folderOfWhatWasPrinted` of the `Refused` is its path
then, and nil where none is left. Read it where your tool removes a temporary folder of its own as it ends, which may hold that one.

A wait throws in three cases:

- a signal ended it (see [Signals](#signals));
- it was given a time that it refuses, `wait(stoppingAfter:)` one of 0 or less and `wait(upTo:)` one below 0: the program is ended then.
  `run`, `attempt`, `attemptInBytes`, `attemptInOneLog` and `answer` refuse a bound of 0 or less before they start the program;
- your process took the program's end by another way, as by a wait for any child (see [Rare failures](#rare-failures)).

`end()`, `endWhatItStartedThenItself()` and `killThenEndWhatItStarted()` throw too where the program had ended by itself and something of what
it left may still run. The `end` of what they throw is the program's own.

The `mayStillRun` of a `Refused` is the value of that name beside its words. Letting go of a program and `askToEnd()` say nothing of what may
still run.

Where your tool knows better than a refusal, as which package holds a program that no folder of the PATH does, throw
`refused.replacingDescription(with: "…")`. It has your words, and keeps each value of the refusal, as its `end`, which code further out may
read. Where `mayStillRun` is not nil, have your words hold what it says too, as nothing puts it there.

## Signals

The first program started takes SIGINT, SIGTERM, SIGHUP and SIGPIPE for your whole process, as the programs lead groups
of their own, which a key of the terminal does not reach. What becomes of a program at such a signal is said at its
start:

- it is the work's, which ends at the first signal;
- or it is the cleanup's, which runs to its end.

### The work

At the first signal the programs of the work are asked to end, by SIGINT where the signal is that and by SIGTERM at any
other. One that `askToEnd()` asked before is not asked again. The wait under way ends them, then what they started in groups
of their own, and throws. So your process can clean up and end by itself: `interruptingSignal` is that signal.

After the signal each start of the work's throws and starts nothing, by `Running` or by any of the calls that make one. So your work ends
at its next program, also where the signal came between two. Work that starts no program asks `refuseIfInterrupted()`, which throws
then too.

### The cleanup

What has to be done all the same is your cleanup: what removes, ends or gives back what the work made. Give each such
start `atASignal: .runsAsCleanup`. `run`, `attempt`, `attemptInBytes`, `attemptInOneLog` and `answer` take it only together with a
bound, `stoppingAfter:`. The program is sent nothing at the first signal, whether that comes before the start, during it or while the
program runs. No wait for it throws for the signal. A start of the cleanup's in a `defer`:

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
after the work, and in the helpers those call.

- Mark them also where they mostly run with no signal come: a signal that comes while one runs ends it, if it is not marked.
- Mark none that goes on with the work, as a second try in a `catch` does.
- A helper that your work calls too takes the mark from its caller, by a parameter `atASignal: AtASignal = .endsAsWork`. It gives
  that on to its start, beside a bound that is right for both.

A start of the cleanup's left unmarked is ended at a signal, and skipped after one. Its refusal names the program that was not
started, but where the start is written with `try?` nobody sees it.

A program of the cleanup's that hangs is not ended by the first Ctrl-C, but by a second SIGINT or SIGTERM. Where nobody
can send that, as after a closed terminal, it runs until the bound of its wait, and without end in `waitWithNoBound()`.

A server that your work runs beside its other programs is marked so too where a signal is not to end the waits by it. End it
by `end()` once those are over.

As its wait does not throw for the signal, a start of the cleanup's in the midst of the work does not stop the work. The
next start of the work's does, or `refuseIfInterrupted()`.

### What a signal does not end

What the work's programs started in groups of their own is read in the milliseconds before they are asked to end. So it
is ended too where its program ends at once at that. Two are missed, as the system no longer names them as started by
the program:

- a process whose parent had ended before that look, unless both it and that parent ran as `askToEnd()` asked the program;
- one started after the look whose parent has ended by the time the wait ends the program.

A shell that runs a script starts what the script runs by `&` with SIGINT ignored. At a SIGINT nothing asks such a
process of the group of a program of the work's to end, unless it takes that signal by itself. It is killed once the
program's time to end is over. The library still sends no SIGTERM after the SIGINT: that would be a second signal to a
program that handles them as this library does, and end it at once with its cleanup undone.

### A second signal

A SIGINT or a SIGTERM that comes after the first signal, whichever that was, forces the end. Your process ends at once,
its cleanup undone, unless another thread than the one that the signal comes on ends it first, with a status of its own, as
`handleSignals()` says. Its programs are killed, the cleanup's too, but not what they started in groups of their own. A
SIGPIPE or a SIGHUP after the first signal does nothing, for the reason `handleSignals()` gives.

### Your own handling of a signal

To say something of a signal as it comes, give `setSignalReport` a `SignalReport` before the first program.

One of the four may have a handler by then, which your process has set or a library in it, as one that reports crashes. Every
start is refused then, and so is `handleSignals()`, as that handler would never be called again. There are two ways out:

- Call `handleSignals()` before that handler is set. This leaves the signal to the handler, so that nothing here is asked to end at
  it.
- Set no handler. Do its work by `setSignalReport` as the signal comes, and after it by the cleanup's starts, once a start or a wait
  of the work's has thrown.

A signal your process was started with ignored stays ignored, as nohup and a shell mean it to: nohup ignores SIGHUP, a
shell SIGINT for a program it starts in the background. Such a one of the four is not taken, and each program starts with it
ignored too. Where SIGTERM is such a one, the programs of the work, and what they started in groups of their own, are asked
to end by the signal that came, whichever that is.

A signal that your process ignores itself is another case:

- A SIGPIPE stays ignored too, whether your process ignores it before its first program or after, as a network library does to
  read the error of a write whose reader is gone.
- SIGINT, SIGTERM and SIGHUP are taken though your process ignores them by then: by the first program, or by `handleSignals()` where
  your process calls that first. What it sets for one of them after that takes the place of the library's handling.
- A program starts with each signal at its default, though your process ignores it. Those ignored when your process was started are
  the exception.

## Rare failures

**The system's processes cannot be read.** What a program started in groups of its own is found among them. On Linux they are files, and your
process may have none left to open. On either system more may run than this library has room for. What the program started in groups of
its own is not known then, and runs on:

- A call that ended the program says so in the `mayStillRun` of the end that it gives.
- `end()`, `endWhatItStartedThenItself()` and `killThenEndWhatItStarted()` give the end of a program that had ended by itself, where nothing had
  asked it to end. They say no word of what it had started, as no look would name that once the program has ended.
- `processes()`, which ends nothing, throws, as it cannot name them. `whyItsProcessesCannotBeNamed` of what it throws is the cause, equal to the
  `mayStillRun?.notKnown` that a stop of the program at that moment has, where your tool says both and wants the cause once.

**Your process took the end of a program by another way**, as by a wait for any child. The program's number may be another's then, so nothing
more is sent to what it left, which runs on. What is thrown says so, and where a signal came as well, what is thrown for that says so too.

**Your process ignores SIGCHLD, or handles it with SA_NOCLDWAIT.** The system keeps the end of no program for it then, and every start is
refused. On Linux that is so too where your process was started with SIGCHLD ignored. On macOS one that was started so, and does nothing of
its own about it, runs its programs as ever. One of these mends it:

- Call `signal(SIGCHLD, SIG_DFL)` before the start and after whatever ignores SIGCHLD.
- Where your process is to handle SIGCHLD, give it a handler without SA_NOCLDWAIT.
- On Linux, have your process started by one that does not ignore SIGCHLD.

## License

MIT (`LICENSE`).
