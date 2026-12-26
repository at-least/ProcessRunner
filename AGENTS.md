# ProcessRunner

- Two or more projects use this library, OneGate among them: a change is weighed against each, and each is told of a new
  version.
- This repository is public. What a user of the library met is told as what it does with the library, "a tool that runs `swift test`",
  in each file, test and commit message, with no name of a private repository, a customer or a machine of theirs.
- It knows nothing of its users: what one of them says of a signal or of a refusal is that one's own.
- The signal handler, and `SignalReport`'s `came` and `programsSignaled`, call the system alone: they may have
  interrupted the thread that holds the lock of an allocation. In the handler's Swift the compiler refuses an allocation
  and a lock, where its version is one that the condition in Sources/ProcessRunner/SignalHandler.swift names.
- A version is tagged once `one-gate test --all` passed on Linux, in the container of `one-gate.Dockerfile`, and on macOS.
- A tag's message says what a user has to know of the change since the tag before: what a caller sees otherwise now, and
  what it has to write.

## On macOS

What the mini alone can do: build and test the macOS branches of the code (`#if canImport(Darwin)`, in C
`#if defined(__APPLE__)`). No checkout stands there: each command is called in a checkout on Linux, whose files it takes along.

- `on-mini one-gate test`, for a change;
- `on-mini one-gate test --all`, before a tag.

## Weighed, and not done

Each was asked for or looked at, and has the reason beside it. It is not raised again without what would change it.

- An async form of the waits, of `end()` and the other calls that end a program, or of letting go: every wait holds its
  thread, and letting go happens at the end of a scope, where nothing can be awaited. Two programs call the library from
  async code by now, each on a thread of its own. Async waits would be calls beside these, for all of them together, so
  no caller has to move for them later, and nothing here waits for them.
- A pipe of this library's to a program that runs, to write its input as it runs or to read its output as it comes: a caller names
  files, and may read the file of the output while the program runs. Who holds a conversation with a program, or closes its input to
  end it, takes swift-subprocess, which is made for that: it needs reads and writes that wait beside each other, each with a bound
  of its own, which would be a second library in this one.
- A call that gives up a program that has ended and leaves what it had started: `wait(upTo: .zero)` does it.
- `Stop.after` counted from the program's start: it is the bound that the caller gave that wait, and one that waits in
  turns alone knows which of its waits are to count, and writes the sum there.
- The cause and the mend of every refusal as two values, or a second description for programs: which of the two a
  reader needs differs by the place that prints it, not by the refusal. A cause gets a value of its own (`end`,
  `mayStillRun`, `notOnThePath`, `folderOfWhatWasPrinted`, `whyItsProcessesCannotBeNamed`,
  `isOfAStartWhoseProgramRan`) where a caller knows better than the library what follows from it.
  `endThatIsNotTheCause` is no cause and so no `end`: a caller takes an `.exited` in `end` for the program's answer, which it is not
  where what the program printed is not given.
- A field of `Refused` that says whether the program was started: what the wait of `Running` throws is of one that was, and
  what `Running(…)` throws is of one that was not. The one case in which a refused start does not mean that nothing ran has a value,
  `isOfAStartWhoseProgramRan`. A caller of `run`, `attempt`, `attemptInBytes`, `attemptInOneLog` or `answer` that has to know of
  each refusal starts by `Running`.
- A line of the library's own on standard error where a start is refused after a signal: it cannot tell a cleanup's
  start that lacks its mark from a start of the work's, and what is said of a refusal is the caller's.
- `endingWithin:` at `run`, `attempt`, `attemptInBytes`, `attemptInOneLog` and `answer`, and `programTimeBound` changed
  from outside a call: a start by `Running` takes the first, and those five and `wait(stoppingAfter:)` take a bound of
  their own each.
- A `mostTimeToEnd(endingWithin:)` that throws nothing, as a caller whose time is a constant has a `try` for a refusal that cannot come:
  the compiler does not tell a constant from a time that was read. A number for a time below 0 would set a supervisor's time wrong with no
  word said, and a trap would end a caller for what it was given from outside. A caller that knows its time to be good says so at its
  own call, by `try!` or a `fatalError` with the reason.
- `attempt`, `attemptInBytes`, `attemptInOneLog` and `answer` that give their result where only their folder could not
  be removed: an error is an error, and the refusal names the folder, by `folderOfWhatWasPrinted` too.
- A second try of a start whose program is held open for writing: the refusal says how to see who holds it, and what to
  do for each cause.
- Fewer declarations that refuse a dictionary for `environment:` than EnvironmentGivenAsADictionary.swift has: with one
  for each name the compiler's words mislead.
