import Foundation
import ProcessTable
import SignalsAtTheStart
import Synchronization

/// The time that `run`, `attempt`, `attemptInOneLog` and `answer` give a program before it is taken as hung, unless their
/// caller gives its own bound: one that waits for a lock another process holds (SwiftPM's build folder), or for a thread
/// blocked for good, would hold its caller without end. A wait of `Running` has it only where its caller writes it, as in
/// `wait(stoppingAfter: programTimeBound)`.
public let programTimeBound: Duration = .seconds(3600)

/// The bytes that `attempt`, `attemptInOneLog` and `answer` give a program for its output, and as many for its errors, unless their
/// caller gives its own bound by `outputUpTo:`: 64 MiB, which is more than a program prints that is to be read whole, and which
/// this process can hold. `run` has no such bound, as it reads nothing of what the program prints, nor has `Running`.
///
/// A text takes as much of this process's memory as it has bytes in its file, and is held once also as it is read. But a byte that
/// is no UTF-8 is given as the three bytes of U+FFFD in the `errors` of `attempt` and in the `log` of `attemptInOneLog`, so each of
/// these may take up to three times the bound. An `attempt` may take four times its bound then, one of them for its `output`; an
/// `attemptInOneLog` three times; and an `answer` once, as it gives no errors. An output that is no UTF-8 is read no further than
/// its first such byte, for which it is refused.
public let programOutputBound = 64 << 20

@available(
  *, unavailable, renamed: "programTimeBound",
  message: "it is a Duration, where programBound was a number of seconds"
)
public var programBound: Duration { fatalError("no use of it compiles") }

/// What a wait of a time found.
public enum Waited: ~Copyable, Sendable {
  case ended(End)
  case running(Running)
}

/// Where a program writes what it prints, or its errors.
public enum OutputDestination: Equatable, Sendable {
  /// This process's own standard output, or its own standard errors: the program writes there by itself, and this
  /// process sees none of it.
  case ofThisProcess
  /// The file at the path, emptied first, or made where it is not there, with the rights 0644 less those that this process's
  /// umask takes away: who else may read it hangs on that, and on the folder it is in. A program's output and its errors may
  /// be one file. A path that does not begin with "/" is read in this process's folder, and not in the one `in:` names,
  /// where the program reads such paths itself.
  case file(String)
}

/// A program under way. It is waited for by `wait` or `waitWithNoBound`, and ended by `end()`, which consume it. A wait that
/// gives `.exited` or `.signaled` ends nothing: what the program started runs on, in its group and in groups of their own.
/// One let go of is ended first, with every process it started, and the thread waits for that: its group is asked to end by
/// SIGTERM, unless `askToEnd()` or, where it is the work's, a signal to this process had asked it before, and is killed once
/// its time to end is over. Then each group of what it started is asked and killed the same way. Where each ignores SIGTERM
/// that takes some two times that. What was killed is waited for until it is over, but no longer than 10 seconds, however
/// few or many the program had to end: at the most, where each is still there then, that is 20 seconds more. A program that
/// is not over by then, as one that holds much memory may be, is waited for by a thread of its own, for which nothing else
/// holds; where the system lets this process make no thread more, it stays a zombie until this process ends.
///
/// Where this process has waited for the program by another way, as by a wait for any child, nothing is sent to its number, which
/// may be another's: no call that ends a program does, nor a signal to this process, unless that is another child of this
/// process by then, which nothing tells from the program. What the program left in its group and in groups of their own runs
/// on then. Each wait, `howItEnded()` and each call that ends the program throw for it and say so, by the refusal's words and by
/// `MayStillRun.isEndTakenElsewhere`, that of a signal too. Letting go of the program and `askToEnd()` do not.
///
/// Where the processes cannot be read, as on Linux with no file left for this process to open, or where more run than
/// this library has room for, what the program started in groups of their own is not known and runs on. So may a process that is
/// not over 10 seconds after it was killed, or that runs as another user, whom this process may not signal. Letting go of the
/// program says nothing of either. Each call that ends it and gives its `End` does, by `Stop.mayStillRun`, also where
/// `askToEnd()` could not read them, and so does what a wait throws for a signal; of one that had ended by itself, where the
/// words at `end()` say. Of one that ended by itself before it is
/// let go of, `howItEnded()` says what is ended.
public struct Running: ~Copyable, Sendable {
  /// The program's number. It names the program for as long as this value is held, also once the program has ended, as the
  /// number is given back only when the program is waited for or let go of; but not where this process waited for it by
  /// another way than this library: it may be another process's then.
  public let pid: Int32
  /// Its place in the list that the handler of the signals reads, by which it is found there: its number may be another program's
  /// of this process as soon as it is waited for.
  private let slot: Int
  /// Such a one is not asked to end for the first signal, whenever that comes, and the signal ends no wait for it.
  private let isOfTheCleanup: Bool
  /// The time its group has to end by itself once it is let go of, asked to end then or by `askToEnd()` before.
  private let grace: Duration
  /// Its first words, as it is named where it was ended.
  private let words: String
  /// What the program had started as `askToEnd()` first asked it, and what each look of `endWhatItStartedThenItself()` found that
  /// none before had: what starts one may have ended by the next look, which then does not find it.
  private var startedByTheLooks: [ProcessRow]?
  /// Why what it had started could not be looked for, as `askToEnd()` asked it or by `endWhatItStartedThenItself()`. A later
  /// look finds less than that one would have, so it does not take this away.
  private var lookThatFailed: ProcessesNotRead?
  /// Whether a call has ended it or given it up, so that nothing is left for the `deinit` to do: its number may be another's by
  /// then. A value that holds an array cannot be discarded, which would leave the `deinit` out.
  private var isGivenUp = false

  /// The time a program has to end by itself once it is let go of, its wait is past its time or a signal ends its
  /// wait, unless its start gives its own by `endingWithin:`, as it must for one whose cleanup takes longer. `askToEnd()`
  /// alone begins none. It is not the time that what was killed has to be over, which is 10 seconds for its group and
  /// 10 for those that it started in groups of their own, all together.
  public static var timeToEnd: Duration { .seconds(10) }

  @available(*, unavailable, renamed: "timeToEnd")
  public static var secondsToEnd: Int { fatalError("no call of it compiles") }

  /// No refusal shows a word after these, which may be a secret.
  static let shownWords = 12

  /// A program's first 12 words and how many more, as each refusal names it. Of a word of more than 400 bytes, as a script given
  /// to a shell may be, it shows the first 400, cut before a letter that they would divide, with "…" and how many bytes the
  /// word has behind them. A NUL in a word is shown as `\0`, and of such a long word the part around its first NUL is shown.
  public static func firstWords(of words: [String]) -> String {
    let more = words.count - shownWords
    let rest = more > 0 ? " and \(more) more \(more == 1 ? "word" : "words")" : ""
    let shown = words.prefix(shownWords).map { word in
      let part = PartOfAText(of: word)
      return part.isAll ? part.shown : "\(part.shown) (\(bytes(of: word)))"
    }
    return shown.joined(separator: " ") + rest
  }

  deinit { if !isGivenUp { _ = endItAndWhatItStarted() } }

  /// What it came to that a program was ended.
  private struct Ended {
    /// Its own, where it had ended by itself before this library sent it anything for that.
    var endBefore: End?
    /// This process waited for it by another way: this call sent it nothing.
    var isTaken = false
    /// It had ended by itself with no signal come, and what it left in its group was left to run.
    var isLeft = false
    var isKilled = false
    var mayStillRun: MayStillRun?

    var stop: Stop { Stop(after: nil, isKilled: isKilled, mayStillRun: mayStillRun) }
  }

  /// Asks its group to end, kills it once its time is over, and then does the same to each group that it had started. Where
  /// `isKilledFirst` the program itself is killed in the place of being asked. Where it had ended by itself, what it left in its
  /// group is ended all the same, but where `leavesWhatOneThatHadEndedLeft`. The end of one let go of cannot say what may still
  /// run, and the words on this type do.
  private borrowing func endItAndWhatItStarted(
    isKilledFirst: Bool = false, leavesWhatOneThatHadEndedLeft: Bool = false
  ) -> Ended {
    // it sends nothing, and may take long: it reads each process, and holds for a handler that another thread is in
    var others = noLookNamesWhatItLeft() ? (found: [], notRead: nil) : otherGroupsItStarted()
    var ended = Ended()
    // directly before the first signal, as `endIsTaken(of:)` says
    do { ended.endBefore = try itsEndNow() } catch { ended.isTaken = true }
    if ended.isTaken {
      freeTheSlot()
      ended.mayStillRun = Self.leftOfOneWhoseEndIsTaken(pid, notRead: others.notRead)
      // the caller that kills it is refused, and nothing says that it ended this one
      if !isKilledFirst { tell(ended, itsEnd: nil) }
      return ended
    }
    if leavesWhatOneThatHadEndedLeft, ended.endBefore != nil, !aSignalAskedItToEnd() {
      freeTheSlot()
      waitpid(pid, nil, WNOHANG)
      ended.isLeft = true
      return ended
    }
    if isKilledFirst {
      ended.isKilled = ended.endBefore == nil && kill(pid, SIGKILL) == 0
    } else {
      unsafe programs[slot].signalOnce(SIGTERM, to: pid)
    }
    let group = endGroup(droppingThoseGoneFrom: &others.found)
    ended.isKilled = ended.isKilled || group.isKilled
    let left = endGroups(others.found, within: grace)
    let notRead = others.notRead ?? group.notRead ?? left.notRead
    if notRead != nil || !group.known.isEmpty || !left.known.isEmpty {
      ended.mayStillRun = MayStillRun(
        program: pid, groups: group.known + left.known, notKnown: notRead?.notKnown)
    }
    tell(ended, itsEnd: group.itsEnd)
    return ended
  }

  /// What had ended is the parent of nothing any more, so a look from then on names nothing of it: that such a look cannot be made
  /// loses nothing. One that was made before, by `askToEnd()`, `endWhatItStartedThenItself()` or as a signal came, may have found
  /// something, or could not be made while there was something to find.
  private borrowing func noLookNamesWhatItLeft() -> Bool {
    guard (try? itsEndNow()) != nil else { return false }
    return startedByTheLooks?.isEmpty ?? true && lookThatFailed == nil && !aSignalAskedItToEnd()
  }

  /// So that nothing is left to the `deinit`: its place in the list is another program's as soon as this is over.
  private mutating func endForGood(
    isKilledFirst: Bool = false, leavesWhatOneThatHadEndedLeft: Bool = false
  ) -> Ended {
    isGivenUp = true
    return endItAndWhatItStarted(
      isKilledFirst: isKilledFirst, leavesWhatOneThatHadEndedLeft: leavesWhatOneThatHadEndedLeft)
  }

  /// The report is told of a program of the work's alone, as the first signal does not end one of the cleanup's.
  private borrowing func tell(_ ended: Ended, itsEnd: End?) {
    guard interruptingSignal != nil, !isOfTheCleanup else { return }
    ProcessRunner.tell(
      of: EndedProgram(
        words: words, pid: pid, end: itsEnd, isKilled: ended.isKilled,
        mayStillRun: ended.mayStillRun, timeToEnd: grace))
  }

  /// Ends it for good, and throws, for a program of the work's, where a signal came by then, which it was ended for as well.
  private consuming func endThrowingForASignal(
    leavesWhatOneThatHadEndedLeft: Bool = false
  ) throws(Refused) -> Ended {
    let ended = endForGood(
      leavesWhatOneThatHadEndedLeft: leavesWhatOneThatHadEndedLeft)
    // one that comes after such a look ended nothing of it
    if !ended.isLeft, aSignalAskedItToEnd() { throw refusalOfTheSignal(thatEnded: ended) }
    return ended
  }

  private borrowing func refusalOfTheSignal(thatEnded ended: Ended) -> Refused {
    ProcessRunner.refusalOfTheSignal(
      killed: ended.isKilled ? words : nil, mayStillRun: ended.mayStillRun)
  }

  /// Its own end where it had ended by itself before, else its stop by the call that gives this. An end of its own has no place for
  /// what may still run of what it left: it is refused with that then.
  private static func end(
    of words: String, _ pid: pid_t, _ ended: Ended
  ) throws(Refused) -> End {
    if ended.isTaken {
      throw refusalOfTheEndNotGiven(of: pid, for: ECHILD, mayStillRun: ended.mayStillRun)
    }
    guard let own = ended.endBefore else { return .stoppedByThisProcess(ended.stop) }
    guard let left = ended.mayStillRun else { return own }
    let kill = ended.isKilled ? "\(Stop.saidOfTheKill(of: "It")). " : ""
    throw Refused(
      "\(words) had ended with \(own) before this call sent it anything, and what it had left was to be ended too. \(kill)\(left)",
      end: own,
      mayStillRun: left)
  }

  /// Starts the program `words` name, its first looked for on the PATH of `environment`, the variables it starts with:
  /// refused where they hold none, unless that word has a "/" and so needs none. It is given them sorted by the bytes of
  /// their names. An entry of that PATH that is not from the root is read in the folder the program starts in. A program
  /// found by such an entry is started by the entry with its name behind it, "bin/tool", or by "./tool" for an empty entry,
  /// and not by a path from the root, and a script has that "bin/tool" or "./tool" as its `$0`. The program has `input`,
  /// `output` and `errors` as its standard files: the path of `input` is read in this process's folder, as that of `.file`
  /// is, and not in the one `in:` names. It leads a process group of its own, with no signal blocked, none ignored but
  /// those ignored when this process began, as `handleSignals()` says, and no other file of this process open. Once it
  /// is let go of, its wait is past its time or a signal ends its wait, it is asked to end, unless it was before, and
  /// is killed `grace` later with its cleanup undone where that is not over: one that needs longer to delete
  /// what it made, or to end what it started, is given its time here, as in `endingWithin: .seconds(60)`. The call that ends
  /// it, or the end of the scope that lets go of it, may hold its thread for two times that and 20 seconds more, as
  /// the words on this type say, and `endWhatItStartedThenItself()` for five times that and 40 seconds more: with
  /// `endingWithin: .zero` too, which kills the program as soon as it was asked to end.
  ///
  /// A secret goes to the program by a variable, in `environment:`, or by a file that it reads, and never by one of `words`: each
  /// refusal shows the first 12 of those, as `firstWords(of:)` gives them, and the system shows all of them to its other users,
  /// as by `ps`.
  ///
  /// What this process wrote to its standard output and errors is flushed first, so it stays before what the program
  /// writes there. What it wrote by another C stream (`fopen`, `fdopen`) is not: flush or close that one before the
  /// start of a program that reads that file, or that writes where the stream writes.
  ///
  /// On Linux what the program runs is the first the kernel kills out of memory: this process has the score for that while it
  /// starts one. The program starts with this process's own score where the system lets that be read or raised by nobody, or
  /// has no file left to open for it. Where this process cannot be given its own score back, the program is ended and the
  /// start is refused, as this process would be among the first that is killed with no word of it.
  ///
  /// The first start in a process takes SIGINT, SIGTERM, SIGHUP and SIGPIPE from then on, as `handleSignals()` says, and is
  /// refused where one of them has a handler already.
  /// Once one of them has asked this process to end the start is refused, unless `atASignal` says that it is the
  /// cleanup's, which holds for as long as the program runs: see `AtASignal`. A start of no words, in no such folder or
  /// of no such program says that first, and so does one that is refused for what it was given, as said here.
  ///
  /// A start is refused before any file is opened where one of its words, a path or the name or the value of a variable
  /// holds a NUL, a byte of 0: the system ends each at that, and would start the program with less than was given, as
  /// `rm -rf /data/` for "/data/\0old". So is it where `environment` is given a variable whose name is empty or holds
  /// "=", at which the system ends a name: "A=B" would become the variable "A". One of no name that this process was itself
  /// started with refuses no start, and the program has it too, also where `.only` hands on this process's variables.
  ///
  /// A start is refused too, before any file is emptied, where its output or its errors would go to the file of the
  /// program itself, or to that of its input, by a link too: the system would empty that one before the program reads it.
  /// macOS has cases that are otherwise for the file of the input, as said below. A device, as /dev/null or a terminal, holds
  /// nothing to empty, and may be both.
  ///
  /// A path that names a descriptor is opened in the program, which has its input as 0 by then: one is seen by the spellings
  /// /dev/stdin, /dev/fd/0 and /proc/self/fd/0. Spelled otherwise, as by a link to /dev/stdin, by /dev/./stdin or by
  /// /proc/thread-self/fd/0, it is not seen, and Linux empties the input and starts the program.
  ///
  /// On Linux a path that names a descriptor which is closed in the program by then is refused by the system itself, whatever
  /// file this process has by it: any from 3 up, and the one that the file is to be, 0 for `input`, 1 for `output` and 2 for
  /// `errors`. It empties neither that file nor one behind it: give the path of the file itself, or `.ofThisProcess`.
  ///
  /// macOS empties no file by a path that names a descriptor. It opens that descriptor again, and only for what it is open for
  /// already. So it is the spelling of `input` that counts there too, where `output` or `errors` names the program's input by its
  /// descriptor, as by `.file("/dev/stdin")`, or by the descriptor that `input` names, and that is a file:
  /// - With `input: "/dev/stdin"`, or another name of a descriptor that is seen, this library refuses the start, before any
  ///   file is opened: nothing would be emptied, but where this process has that file open for writing too, the program would
  ///   write into it while it reads it.
  /// - With the file's own path as `input` the system refuses the start, as the program has its input open for reading alone.
  /// - With a name of the descriptor that is not seen, as "/dev/./stdin" or a link to /dev/stdin, in `input`, or in `output` or
  ///   `errors` where `input` names a descriptor, neither refuses it where this process has the file open for writing too, and
  ///   the program writes into it. With such an `input` the file's own path in `output` or `errors` is not seen as the same
  ///   file either: it is emptied, and the program started.
  ///
  /// One more case is refused on macOS by neither this library nor the system, however `input` is given: `output` or `errors`
  /// names another descriptor, by which this process has the input's file open for writing. So it is with
  /// `output: .file("/dev/stdout")` in a process started as `tool < f >> f`: nothing is emptied, and the program writes into
  /// the file that it reads, as it does with `.ofThisProcess`.
  ///
  /// A refused start may have emptied the files of `output` and `errors` all the same, or made them. It has where the
  /// system refused the program itself, as a script whose interpreter is not there, or the folder it was to start in: the
  /// system opens `input`, `output` and `errors` first, in that order, then enters the folder and runs the program. Where
  /// it could not open `errors`, the file of `output` is emptied and that of `errors` is not; where it could not open
  /// `input` or `output`, neither is. Neither is where the system could make no process, as at a limit of processes, nor
  /// where this library refused the start before it asked the system: each refusal said above and below, and that of a
  /// folder that is not there, of a program that is not found or may not be run, and of a start after a signal. The file of
  /// `input` is emptied by no refused start but one where it is not seen that `output` or `errors` is that file too, as said
  /// above.
  ///
  /// A start is refused before its files are emptied too where the system keeps the end of no program: where this process
  /// ignored SIGCHLD itself or handles it with SA_NOCLDWAIT, and on Linux also where it was started with SIGCHLD ignored. On
  /// macOS one that was started so, and does nothing of its own about it, runs its programs and has their ends.
  /// `signal(SIGCHLD, SIG_DFL)` before the start and after whatever ignores SIGCHLD mends that, and so does a handler
  /// without SA_NOCLDWAIT; on Linux also to have this process started by one that does not ignore SIGCHLD.
  public init(
    _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
    input: String = "/dev/null",
    output: OutputDestination, errors: OutputDestination,
    endingWithin grace: Duration = Self.timeToEnd,
    atASignal: AtASignal = .endsAsWork
  ) throws {
    try self.init(
      words, in: folder, environment: environment, input: input, output: output, errors: errors,
      endingWithin: grace, atASignal: atASignal, scratch: nil)
  }

  /// `scratch` is the folder that this library made for what the program prints, where its caller names no file for that: a
  /// refusal does not ask the caller for another file then.
  init(
    _ words: [String], in folder: String?, environment: ProgramEnvironment,
    input: String = "/dev/null",
    output: OutputDestination, errors: OutputDestination,
    endingWithin grace: Duration = Self.timeToEnd,
    atASignal: AtASignal, scratch: String?
  ) throws {
    guard let first = words.first else {
      throw Refused(
        "no program to start: the words given are empty: give the program's name, or its path, as the first word"
      )
    }
    if grace < .zero {
      throw Refused(
        "cannot start \(Self.firstWords(of: words)): endingWithin: is \(grace.inWords), and a time is 0 or more: write .zero for a "
          + "program that is killed as soon as it was asked to end")
    }
    do { try handleSignals() } catch {
      throw Refused("cannot start \(Self.firstWords(of: words)): \(error)")
    }
    let steps = StepOfAStart.all(
      input: input, output: output, errors: errors, folder: folder, scratch: scratch)
    try refuseWhatTheSystemReadsAsAnother(words: words, steps: steps, variables: environment.given)
    let variables = environment.variables
    var actions = unsafe emptyFileActions()
    var results = unsafe [prepare(&actions, toDo: steps)]
    defer { unsafe posix_spawn_file_actions_destroy(&actions) }
    // on Linux the program has this process's own with nothing asked
    #if canImport(Darwin)
      for (descriptor, destination) in [(Int32(1), output), (2, errors)]
      where destination == .ofThisProcess {
        unsafe results.append(posix_spawn_file_actions_addinherit_np(&actions, descriptor))
      }
    #endif
    // no signal blocked, and none ignored but those ignored when this process began: the mask and the signals this
    // process ignores would pass to the program
    #if canImport(Darwin)
      var attributes: posix_spawnattr_t?
    #else
      var attributes = posix_spawnattr_t()
    #endif
    unsafe results.append(posix_spawnattr_init(&attributes))
    defer { unsafe posix_spawnattr_destroy(&attributes) }
    var none = sigset_t()
    var toDefault = signalsNotIgnoredWhenThisProcessBegan
    unsafe sigemptyset(&none)
    unsafe results.append(posix_spawnattr_setsigmask(&attributes, &none))
    unsafe results.append(posix_spawnattr_setsigdefault(&attributes, &toDefault))
    var flags = POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETPGROUP
    #if canImport(Darwin)
      flags |= POSIX_SPAWN_CLOEXEC_DEFAULT
    #endif
    unsafe results.append(posix_spawnattr_setflags(&attributes, Int16(flags)))
    // a group of its own, led by it, so that what asks it to end reaches every process it starts
    unsafe results.append(posix_spawnattr_setpgroup(&attributes, 0))
    if let failed = results.first(where: { $0 != 0 }) {
      throw Refused(
        unsafe "cannot prepare \(Self.firstWords(of: words)): \(String(cString: strerror(failed))): what mends it is not known "
          + "here. Look at this process's limit of open files (ulimit -n), which has to be above 3, and at the memory left "
          + "to it")
    }
    let program: String
    do {
      program = try fileThatStarts(for: first, in: folder, with: variables)
    } catch {
      throw Refused(
        "cannot start \(Self.firstWords(of: words)): \(error)", notOnThePath: error.notOnThePath)
    }
    let argv = unsafe words.map { unsafe strdup($0) } + [nil]
    let envp =
      unsafe variables.map { unsafe strdup($0.entry.map { CChar(bitPattern: $0) } + [0]) } + [nil]
    defer {
      for unsafe pointer in unsafe argv + envp {
        unsafe free(pointer)
      }
    }
    // asked at each start, as nothing tells the library when it is set
    if endsOfProgramsAreLostNow() == 1 {
      throw Refused(
        "cannot start \(Self.firstWords(of: words)): this process \(howTheEndsOfProgramsAreLost), and the system "
          + "keeps the end of no program for it then: \(havingTheEndsOfProgramsKept)")
    }
    for (file, path) in filesThatTheStartOpens(steps)
    where file.use != .input && isOneFile(path, asReadHere(program, in: folder)) {
      let use = file.use.rawValue
      throw Refused(
        "cannot start \(Self.firstWords(of: words))\(folder.map { " in \($0)" } ?? ""): its \(use) "
          + "\(file.use == .output ? "goes" : "go") to the file of the program itself: give another file in \(use):"
      )
    }
    try refuseAnOutputThatIsTheInput(input, before: words, in: folder, steps: steps)
    // what this process printed stays before what the program prints. A stream of the caller's own is the caller's to
    // flush, as the words on this start ask: fflush(nil) would wait for the lock of each stream there is, and one that
    // another thread reads would hold the start until its read ends
    flushStandardOutputAndErrors()
    let isOfTheCleanup = atASignal == .runsAsCleanup
    // looked for once: at a signal that comes after this look a program of the work's is asked to end by the handler,
    // where it is in the handler's list by then, and by this start, below, where it is not
    if !isOfTheCleanup, theWorksProgramsWereAskedToEndAtASignal() {
      throw ProcessRunner.refusalOfTheSignal(toStart: words)
    }
    let started: pid_t
    let slot: Int
    let status: Int32
    let scoreNotSetBack: ScoreNotSetBack?
    do {
      // held from this thread until the program is in the list that the handler reads; another thread may take one
      // meanwhile, whose handler looks at the list before the program is in it
      var before = sigset_t()
      var handled = signalsHandled()
      unsafe pthread_sigmask(SIG_BLOCK, &handled, &before)
      defer { unsafe pthread_sigmask(SIG_SETMASK, &before, nil) }
      (started, slot, status, scoreNotSetBack) = try oneStartAtATime.withLock { _ throws(Refused) in
        guard let slot = (0..<programSlots).first(where: { unsafe programs[$0].isFree }) else {
          throw Refused(
            "cannot start \(Self.firstWords(of: words)): \(programSlots) programs are started and not waited for: wait for "
              + "one of them, or let go of it, before this start")
        }
        var started = pid_t()
        let (status, scoreNotSetBack) = scoredToDieFirst {
          unsafe posix_spawn(&started, program, &actions, &attributes, argv, envp)
        }
        guard status == 0 else { return (started, slot, status, scoreNotSetBack) }
        unsafe programs[slot].take(for: started, isOfTheCleanup: isOfTheCleanup)
        if !isOfTheCleanup, let signal = interruptingSignal {
          unsafe programs[slot].signalOnce(
            signalThatAsksToEnd(atTheFirst: signal), to: started)
        }
        return (started, slot, status, scoreNotSetBack)
      }
    }
    // looked at with no other start held
    guard status == 0 else {
      let refused = RefusedStart(
        words: words, program: program, folder: folder, steps: steps, error: status
      ).refusal()
      guard let scoreNotSetBack else { throw refused }
      throw Refused("\(refused); and \(scoreNotSetBack.said). \(scoreNotSetBack.whatFollows)")
    }
    if let scoreNotSetBack {
      var program = Self(
        started: started, in: slot, of: words, grace: grace, isOfTheCleanup: isOfTheCleanup)
      let ended = program.endForGood()
      throw Refused(
        "cannot start \(Self.firstWords(of: words)): \(scoreNotSetBack.said). The program had started, and was ended. "
          + (ended.mayStillRun.map { "\($0). " } ?? "") + scoreNotSetBack.whatFollows,
        mayStillRun: ended.mayStillRun)
    }
    self.init(
      started: started, in: slot, of: words, grace: grace, isOfTheCleanup: isOfTheCleanup)
  }

  /// Of a program that is in the list that the handler reads.
  private init(
    started pid: pid_t, in slot: Int, of words: [String], grace: Duration, isOfTheCleanup: Bool
  ) {
    self.pid = pid
    self.slot = slot
    self.words = Self.firstWords(of: words)
    self.grace = grace
    self.isOfTheCleanup = isOfTheCleanup
  }

  /// Waits for its end. What the program started runs on after that end; where the program runs past `bound`, it is
  /// ended together with what it started, as one let go of is, and its end is `.stoppedByThisProcess`, which says by its `Stop`
  /// whether it was killed and what may still run. A bound of 0 or less is refused: `end()` ends a program now, and `wait(upTo:
  /// .zero)` gives up one that has ended and leaves running what it started.
  ///
  /// `bound` counts from this call, and not from the program's start: one that `wait(upTo: .seconds(30))` was called for just
  /// before, and this with 570 seconds, has had 600, and its end has 570 seconds as `after`. A caller that waits in turns writes
  /// the sum there itself.
  ///
  /// There is no bound by default: `programTimeBound` is the hour that `run` has, and `waitWithNoBound()` waits however long it
  /// takes.
  ///
  /// A signal that asks this process to end ends no wait for a program of the cleanup's, as `AtASignal.runsAsCleanup`
  /// says. For one of the work's this throws once such a signal has come, but only after the program and what it
  /// started have ended or are killed. The program is asked to, as `handleSignals()` says, unless `askToEnd()` asked it
  /// before, and is killed once its time to end is over. Then each group of what it started is ended the same way. Those
  /// are read before the program is asked, as it may end at once. Two are not found: a process whose parent had ended
  /// before that look, unless both it and that parent ran as `askToEnd()` asked the program, and one started after the
  /// look whose parent has ended by the time the program is let go of. It throws also where the program had ended by
  /// itself before the wait saw the signal, and its end is then not given. What may still run is in the refusal's words and in its
  /// `mayStillRun`.
  ///
  /// A server that runs beside other programs, and is ended by a call of this process once those are done, is started with
  /// `atASignal: .runsAsCleanup` where a signal is not to end the wait for them: as the work's it is ended by the signal, and each
  /// wait for it and `howItEnded()` throw. It is then this process that ends it after a signal too, as by `end()` in a `defer`.
  public consuming func wait(stoppingAfter bound: Duration) throws -> End {
    if bound <= .zero {
      throw Refused(
        "wait(stoppingAfter:) was given \(bound.inWords) for \(words): write end() in its place, which asks the program to end now "
          + "and gives its end, and ends what one that has ended left in its group; or wait(upTo: .zero), which gives up one that has ended "
          + "and leaves running what it started; or give a bound above 0. The program is ended by this refusal, as one that is let go of is"
      )
    }
    return try wait(stoppingAfter: bound, printingInto: []).end
  }

  /// As `wait(stoppingAfter:)`, of a bound above 0; and a program that has printed more into one of `files` than that may hold is
  /// ended as one past its time is. With what each of them held past its bound as the program was ended for that, and 0 for one
  /// that it was not ended for.
  consuming func wait(stoppingAfter bound: Duration, printingInto files: [PrintedFile]) throws
    -> (end: End, endedFor: [Int])
  {
    // which it was ended for is known by the look that ended the wait alone: the file may be shorter by the next
    var sizes: [Int] = []
    let waited = try wait(upTo: bound, orUntilOneIsPastItsBound: files, sizes: &sizes)
    switch consume waited {
    case .ended(let end): return (end, files.map { _ in 0 })
    case .running(let still):
      let passed = zip(files, sizes).first { $0.bound < $1 }?.0
      let (words, pid) = (still.words, still.pid)
      let ended = try still.endThrowingForASignal(leavesWhatOneThatHadEndedLeft: true)
      var end = try Self.end(of: words, pid, ended)
      if case .stoppedByThisProcess(var stop) = end {
        if let passed { stop.outputBoundPassed = passed.bound } else { stop.after = bound }
        end = .stoppedByThisProcess(stop)
      }
      return (end, zip(files, sizes).map { $0.bound < $1 ? $1 : 0 })
    }
  }

  /// Asks the program to end now, for a caller that is done with it, as with a server. It is killed once its time to end is over,
  /// and what it started in groups of its own is ended the same way after it: this call holds until all of that has ended or is
  /// killed.
  ///
  /// Its end is its own where it had ended by itself before, also at an `askToEnd()`: what it left in its group is ended
  /// then as well, as where such a one is let go of, and `wait(upTo: .zero)` is the call that leaves it. Else its end is
  /// `.stoppedByThisProcess`, whose `after` is nil. An end of its own does not say that a process which it had left in its
  /// group was killed.
  ///
  /// Throws as `wait(stoppingAfter:)` does. It throws too where the program had ended before this call sent it anything and
  /// something of what it left may still run: the refusal's `end` is the program's own then, and its `mayStillRun` says the rest.
  /// That is so where a process of its group, or of a group that it had started, is still there once it was killed, or runs as
  /// another user; and where the processes could not be read, now or before, and
  /// - `askToEnd()` had asked the program before it ended, and its look at what the program had started had found something or
  ///   could not be made, or the program ended while this call ran: what it had started in groups of its own by then is not known;
  /// - or a process of its group is still there once that was killed: whether it runs is not known.
  ///
  /// Else its end is given also where the processes cannot be read: a program that has ended is the parent of nothing, so no look
  /// would name what it had started in groups of its own, which runs on.
  public consuming func end() throws -> End {
    let (words, pid) = (self.words, self.pid)
    return try Self.end(of: words, pid, try endThrowingForASignal())
  }

  /// How long `waitWithNoBound()` waits before it begins its wait again: it means nothing to the caller, as the next
  /// turn begins where one is over.
  static let timeOfATurn: Duration = .seconds(1)

  /// Waits for its end however long it runs: for a server of the work's that is to run until a signal ends this
  /// process, and for a program whose words this process was given, where a bound is for the one who gave them to set.
  /// What the program started runs on after that end. The program is never stopped for its time, so `.stoppedByThisProcess` is
  /// never its end. Throws as `wait(stoppingAfter:)` does. For a program of the cleanup's it does not throw for a signal: one
  /// that hangs is then ended by a second SIGINT or SIGTERM alone.
  public consuming func waitWithNoBound() throws -> End {
    var program = self
    while true {
      switch try program.wait(upTo: Self.timeOfATurn) {
      case .ended(let end): return end
      case .running(let still): program = still
      }
    }
  }

  /// Its end, or the program itself where it still runs after `time`, to wait for again. What the program started
  /// runs on after that end; where the program runs past `time`, nothing is ended. Whether it has ended by now, and
  /// how, is asked of `howItEnded()`, which leaves the program to the caller. Throws as `wait(stoppingAfter:)` does,
  /// with `.zero` too; a time below 0 is refused. It throws for a signal only once the program and what it started have
  /// ended or are killed, which may take as long as letting go of the program does: a caller whose thread may not be held so
  /// long makes this call on another.
  public consuming func wait(upTo time: Duration) throws -> Waited {
    if time < .zero {
      throw Refused(
        "wait(upTo:) was given \(time.inWords) for \(words), and a time is 0 or more: write .zero for a look that holds for nothing, "
          + "as by max(.zero, …) of what is left of a time. The program is ended by this refusal, as one that is let go of is"
      )
    }
    var sizes: [Int] = []
    return try wait(upTo: time, orUntilOneIsPastItsBound: [], sizes: &sizes)
  }

  /// As `wait(upTo:)`, of a time of 0 or more, but no longer than until one of `files` holds more than it may. `sizes` are
  /// what each held at the last look at a program that ran.
  private consuming func wait(
    upTo time: Duration, orUntilOneIsPastItsBound files: [PrintedFile], sizes: inout [Int]
  ) throws -> Waited {
    let pid = self.pid
    let end = Result { try endWithin(time, orUntilOneIsPastItsBound: files, sizes: &sizes) }
    // not by `endThrowingForASignal`: that may return, and the program is needed below where no signal came
    if aSignalAskedItToEnd() {
      let ended = endForGood()
      throw refusalOfTheSignal(thatEnded: ended)
    }
    switch end {
    case .success(nil): return .running(self)
    case .success(let end?):
      // before its number is free to be given to another process
      giveUp()
      // it only gives the number back, as the end is known. Another thread of this process may have taken the child
      // since the look, and the number may be that of another child by now, whose end this does not wait for, but
      // takes where that one has ended already
      waitpid(pid, nil, WNOHANG)
      return .ended(end)
    case .failure(let error):
      giveUp()
      throw error
    }
  }

  /// Its end, or nil where it still runs after `time`, or as one of `files` holds more than it may, or as a signal that asked
  /// it to end came: that is looked for by the caller, after this, so that the end is the signal's also where the program was
  /// waited for elsewhere. Its number stays its own.
  private borrowing func endWithin(
    _ time: Duration, orUntilOneIsPastItsBound files: [PrintedFile], sizes: inout [Int]
  ) throws -> End? {
    let limit = ContinuousClock.now + time
    // short at first, as most programs (git, a version) end in a few milliseconds
    var pause: useconds_t = 1_000
    while true {
      if let end = try itsEndNow() { return end }
      // one whose size cannot be read is refused once the program has ended, where it is read
      sizes = files.map { (try? $0.size()) ?? 0 }
      // polled once more after the time, so a program that ended within it is not given back
      if aSignalAskedItToEnd() || ContinuousClock.now > limit
        || zip(files, sizes).contains(where: { $0.bound < $1 })
      {
        return nil
      }
      usleep(pause)
      pause = min(pause * 2, 20_000)
    }
  }

  /// For one of the work's alone. Holds, where a signal has come, until the programs were asked.
  private borrowing func aSignalAskedItToEnd() -> Bool {
    !isOfTheCleanup && theWorksProgramsWereAskedToEndAtASignal()
  }

  /// Lets go of it and ends nothing: of one that has ended, or that a refused wait has shown to be no child of this process.
  /// The number of that one may be given to another's, which the handler of a signal would ask to end.
  private consuming func giveUp() {
    freeTheSlot()
    isGivenUp = true
  }

  private borrowing func freeTheSlot() { unsafe programs[slot].free() }

  /// How the program ended, and nil while it runs: `.stoppedByThisProcess` is never its end. It ends nothing, so what the program
  /// started runs on. To leave that running, give the program up by `wait(upTo: .zero)` once this has given its end:
  /// letting go of it ends what it left in its group, as said below.
  ///
  /// It waits for nothing and takes nothing away: asked again it gives the same, and so does a wait after it. For a
  /// caller that looks at several programs in turn, or whose thread may not be held.
  ///
  /// Once a signal has asked this process to end it throws for a program of the work's as the waits do, also where the
  /// program has ended by itself, but it ends nothing, and holds no longer than until the programs were asked to end.
  /// The program is still the caller's to let go of, which holds for as long as that takes. For a program of the
  /// cleanup's it neither throws nor holds for the signal: a server that runs beside other programs is started as that where a
  /// signal is not to end the look at it, nor the wait for the others, as `wait(stoppingAfter:)` says.
  ///
  /// It throws also where this process waited for the program by another way: its end is gone then, and its number may
  /// be another's. So nothing is sent to that number from then on, neither by letting go of the program nor by any other call
  /// or a signal to this process, and all that the program left runs on, in its group and in groups of their own, as the
  /// refusal's `mayStillRun` says, that of a signal too: end that by another way where it is to end, as by the numbers that
  /// `processes()` gave while the program ran.
  ///
  /// Where a program that has ended is let go of, what it left in its group is asked to end, unless it was asked
  /// before, and killed once the program's time to end is over. What it started in groups of their own is left all the
  /// same, as nothing names it as the program's by then: only where the program still ran as `askToEnd()` asked it, or,
  /// one of the work's, as a signal to this process came, is what it had started then ended too. `wait(upTo: .zero)` leaves
  /// all of it, unless the program is the work's and such a signal has come by then.
  public borrowing func howItEnded() throws -> End? {
    let end = Result { try itsEndNow() }
    // looked for after the program's end, which is the signal's then, as in `wait(upTo:)`
    if aSignalAskedItToEnd() {
      if case .failure = end {
        throw ProcessRunner.refusalOfTheSignal(
          mayStillRun: Self.leftOfOneWhoseEndIsTaken(
            pid, notRead: whyTheProcessesWereNotReadAtTheSignal() ?? lookThatFailed))
      }
      throw ProcessRunner.refusalOfTheSignal()
    }
    return try end.get()
  }

  /// The numbers of the processes the program runs as now: its own first, then each one it started and those started,
  /// but one whose parent has ended. For a look at a program that hangs, as its stacks, before it is let go of: a number
  /// is another process's soon after its own has ended, so it is used at once and not kept. The program's own alone is `pid`.
  /// Throws where the processes cannot be read, as on Linux with no file left for this process to open.
  public borrowing func processes() throws -> [Int32] {
    let now: [ProcessRow]
    do throws(ProcessesNotRead) {
      now = try processesNow()
    } catch {
      throw error.refusal("what the program \(pid) had started cannot be named")
    }
    return [pid] + ProcessRunner.processes(startedBy: pid, among: now).map(\.pid)
  }

  /// Asks the program to end, as letting go of it does first, by SIGTERM to its group, and returns at once: a wait then
  /// gives how it ended, `.exited` or `.signaled(SIGTERM)`, where it does within the time of that wait, and
  /// `howItEnded()` gives it with no wait. It is asked once: a second call sends it nothing, and looks for what it had
  /// started only where the first could not; nor does letting go of it or a wait past its time, which gives it its time to
  /// end from then on and kills it.
  ///
  /// A program that ends at this is as one that ended by itself: a wait that gives its end leaves running what it
  /// started, in groups of their own, which are not asked, and in its group what does not end at the SIGTERM. Who wants
  /// that ended too calls `end()` in the place of that wait, or lets go of the program, also once it has ended: what it had
  /// started as this asked it is ended then, in groups of their own too, but one whose parent had ended before, and one that
  /// was started between that look at the processes and the SIGTERM and whose parent has ended by the time the program is
  /// let go of.
  ///
  /// Of a program that had ended by itself before, what it left in its group is asked all the same. A program that runs
  /// as another user is sent nothing, which this does not say. Nor does it say that this process waited for the program by another
  /// way, where nothing is sent either: `howItEnded()` throws for it.
  ///
  /// Where a signal to this process had the program asked before, by the one that `handleSignals()` names, this sends
  /// it nothing. Where the first such signal comes after this, the program is sent nothing for it, and its wait throws
  /// as ever. A program of the cleanup's is sent nothing for such a signal: this asks it, once, whether before such a
  /// signal or after, and its wait gives its end.
  public mutating func askToEnd() {
    // read before the SIGTERM: what ends at it no longer links what it had started to the program. Where it cannot be
    // read the program is asked all the same, and the call that ends it says so. What has ended is the parent of nothing, so a
    // look then finds nothing, and one that cannot be made loses nothing
    if startedByTheLooks == nil, (try? itsEndNow()) == nil {
      do throws(ProcessesNotRead) {
        startedByTheLooks = ProcessRunner.processes(startedBy: pid, among: try processesNow())
      } catch {
        // a later ask looks again, and may miss what ended by this one
        lookThatFailed =
          lookThatFailed ?? ProcessesNotRead(error: error.error, when: .asItWasAskedToEnd)
      }
    }
    unsafe programs[slot].signalOnce(SIGTERM, to: pid)
  }

  /// Ends what the program started in groups of their own, asked first and killed once its time to end is over, and gives
  /// the program the same time to end by itself, in which each it starts next is ended too. One that passes on what
  /// another prints then writes what it still holds of it, as `swift test` does with its tests' output, which is lost
  /// where the program itself is asked to end first; it runs the tests of one target after another's. Then the program is
  /// ended as one let go of is, whether it has ended by itself or not: with what it left in its group, and with each
  /// group of what it had started by the last look at the processes, or as `askToEnd()` asked it. Two in groups of their
  /// own are not found and run on: a process whose parent had ended before a look could find it, and one started after
  /// the last look, just before the program ends by itself or is ended.
  ///
  /// Where each ignores SIGTERM and the program starts another at the end of its time, this takes some five times
  /// that time, and at the most, where each is still there 10 seconds after it was killed, 40 seconds more.
  ///
  /// Throws as `end()` does, and has ended all of that by then too: where the program ended by itself after a look of this
  /// call, that look counts there as the one of `askToEnd()` does. A signal that comes ends the looks: what the program started
  /// is left to it to ask, and is asked by this only once the program has ended, but what this had asked before the signal it
  /// goes on to end first. Where this process waited for the program by another way it throws, and nothing is sent to its
  /// number: see `howItEnded()`.
  ///
  /// Its end is the program's own where it ended by itself, and so wrote all that it held, which does not say that a process
  /// left in its group was killed, and `.stoppedByThisProcess` where it was cut short, with nil as `after`: what it held
  /// unwritten may be lost then. So it is also where the processes cannot be read, as on Linux with no file left for this
  /// process to open: the program is ended at once as one let go of is, and the `mayStillRun` of its `Stop` says that what
  /// still runs is not known.
  ///
  /// `isEndedFirst` chooses among the processes by their numbers, each with all it started: where the one that passes on
  /// what another prints was itself started in a group of its own, by a program between, it is to be left out, and is
  /// ended after the program. One that shares its group with a process left out is left out too.
  public consuming func endWhatItStartedThenItself(
    where isEndedFirst: (Int32) -> Bool = { _ in true }
  ) throws -> End {
    let (words, pid) = (self.words, self.pid)
    var limit: ContinuousClock.Instant?
    do {
      while true {
        // asked before the first look too: where this process waited for it by another way, its number may be another's
        var sizes: [Int] = []
        let hasEndedByItself =
          try endWithin(
            limit == nil ? .zero : .milliseconds(10), orUntilOneIsPastItsBound: [], sizes: &sizes)
          != nil
        if hasEndedByItself || aSignalAskedItToEnd() { break }
        if let limit, ContinuousClock.now > limit { break }
        let now: [ProcessRow]
        do throws(ProcessesNotRead) {
          now = try processesNow()
        } catch {
          lookThatFailed = error
          break
        }
        let before = startedByTheLooks ?? []
        startedByTheLooks =
          before
          + ProcessRunner.processes(startedBy: pid, among: now).filter { row in
            !before.contains { $0.pid == row.pid && $0.started == row.started }
          }
        let groups = otherGroups(startedBy: pid, among: now, where: isEndedFirst)
        // `isEndedFirst` may take long. A program that handles signals as this library does asks what it started by the
        // signal, and a SIGTERM beside that would be a second one, which cuts the cleanup of such a one short
        if aSignalAskedItToEnd() { break }
        // one that is still there is found again below, and said then
        _ = endGroups(groups, within: grace)
        limit = limit ?? ContinuousClock.now + grace
      }
    } catch {
      // after a signal it is ended as in `wait(upTo:)`
      if !aSignalAskedItToEnd() {
        giveUp()
        throw error
      }
    }
    return try Self.end(of: words, pid, try endThrowingForASignal())
  }

  @available(
    *, unavailable, renamed: "endWhatItStartedThenItself(where:)",
    message:
      "it gives the program's end, which says what may still run of what it was to end, where endAfterWhatItStarted(where:) threw for that: print the end, or read mayStillRun of the Stop that a .stoppedByThisProcess holds"
  )
  public consuming func endAfterWhatItStarted(
    where isEndedFirst: (Int32) -> Bool = { _ in true }
  ) throws { fatalError("no call of it compiles") }

  /// Kills the program at once, and gives the rest of its group the time it has to end by itself before that is
  /// killed too: a filter it writes to meets the end of its input and writes what it holds. Then what it started in groups
  /// of its own is asked to end, and killed once that time is over.
  ///
  /// Its end is its own where it had ended by itself before, and else `.stoppedByThisProcess`, with nil as `after`. It does not
  /// throw for a signal, but as `end()` does for a program that had ended by itself where something of what it left may still
  /// run. That is so here too where the program is the work's, a signal to this process came before this call, and the
  /// processes could not be read, now or as that came: what the program had started in groups of its own by then is not known.
  /// As there, an end of its own does not say that a process which it had left in its group was killed.
  ///
  /// Where this process waited for the program by another way it throws as the waits do, and nothing is sent to the
  /// program's number, which may be another's: what the program left runs on, and the refusal says it. So it is after a signal too.
  public consuming func killThenEndWhatItStarted() throws -> End {
    let ended = endForGood(isKilledFirst: true)
    return try Self.end(of: words, pid, ended)
  }

  @available(
    *, unavailable, renamed: "killThenEndWhatItStarted()",
    message: "it ends what the program started too, and gives its end"
  )
  public consuming func killAlone() throws { fatalError("no call of it compiles") }

  /// With why the processes could not be read, now or before, where they could not: others may run then.
  ///
  /// One of the cleanup's is not asked to end at the signal, so nothing it started lost its link to it by that. It may
  /// also have been started after the signal, and its number be that of another process which ran as the signal came:
  /// what that one had started would be taken for its own.
  private borrowing func otherGroupsItStarted() -> (
    found: Set<pid_t>, notRead: ProcessesNotRead?
  ) {
    var found: Set<pid_t> = []
    var notRead: ProcessesNotRead?
    do throws(ProcessesNotRead) {
      found = otherGroups(startedBy: pid, among: try processesNow())
      var before: [ProcessRow] = []
      if !isOfTheCleanup {
        // asked after that look: before a signal that comes after it ends what links one, the processes are read
        do throws(ProcessesNotRead) { before = try processesAtTheSignal() } catch {
          notRead = error
        }
      }
      let byTheLooks = startedByTheLooks ?? []
      if before.isEmpty, byTheLooks.isEmpty { return (found, notRead ?? lookThatFailed) }
      // read anew, as the processes at the signal may hold what was started since that look, and the program may have started
      // others since
      let now = try processesNow()
      found.formUnion(otherGroups(startedBy: pid, among: now))
      // each by itself: a number may be that of one process in the one and of another in the other
      let atTheSignal = ProcessRunner.processes(startedBy: pid, among: before)
      found.formUnion(otherGroupsLeft(by: pid, of: atTheSignal + byTheLooks, to: now))
    } catch { notRead = error }
    return (found, notRead ?? lookThatFailed)
  }

  /// Nil while it runs. Its number stays its own, as it is not waited for by this.
  private borrowing func itsEndNow() throws(Refused) -> End? {
    var end = ChildEnd()
    guard unsafe readChildEnd(pid, &end) == 0 else {
      let error = errno
      throw Self.refusalOfTheEndNotGiven(
        of: pid, for: error,
        mayStillRun: error == ECHILD
          ? Self.leftOfOneWhoseEndIsTaken(pid, notRead: lookThatFailed) : nil)
    }
    return Self.end(as: end)
  }

  private static func leftOfOneWhoseEndIsTaken(
    _ pid: pid_t, notRead: ProcessesNotRead?
  ) -> MayStillRun {
    MayStillRun(program: pid, notKnown: notRead?.notKnown, isEndTakenElsewhere: true)
  }

  /// Nil while it runs.
  private static func end(as read: ChildEnd) -> End? {
    if read.hasEnded == 0 { return nil }
    return read.isBySignal == 1 ? .signaled(read.number) : .exited(read.number)
  }

  /// By the system's number of its error, with what may still run of the program where nothing is sent to it from then on.
  private static func refusalOfTheEndNotGiven(
    of pid: pid_t, for error: Int32, mayStillRun: MayStillRun?
  ) -> Refused {
    let mend =
      error == ECHILD
      ? "this process took its end by another way, as by a wait of its own for any child (waitpid(-1, …)), or has "
        + "ignored SIGCHLD at some time since the start: leave the wait for the programs of this library to the library, "
        + "and SIGCHLD at its default"
      : "what mends it is not known here: look at the program with ps -o pid,ppid,stat,args -p \(pid)"
    return Refused(
      unsafe "cannot wait for the program \(pid): \(String(cString: strerror(error))): \(mend)"
        + (mayStillRun.map { ". \($0)" } ?? ""),
      mayStillRun: mayStillRun)
  }

  /// So that the cleanup after a signal finds no process still writing in what it removes.
  ///
  /// The program may not be over once this has waited long enough: it is no longer in the list that the handler reads then, and
  /// its end is left to `waitOnAThreadOfItsOwn(for:)`.
  ///
  /// The groups that it had started are asked only after this, by their numbers: one that is gone meanwhile is taken out at each
  /// turn, as its number may be given to another group by then.
  private borrowing func endGroup(droppingThoseGoneFrom others: inout Set<pid_t>) -> (
    itsEnd: End?, isKilled: Bool, known: [MayStillRun.Group], notRead: ProcessesNotRead?
  ) {
    var itsEnd: End?
    var isWaitedFor = false
    var limit = ContinuousClock.now + grace
    var isKillSent = false
    var isKilled = false
    var hasEnded = false
    var looks: LooksForGroupsEnded?
    while true {
      others = others.filter(isThere)
      if !isWaitedFor {
        var end = ChildEnd()
        if unsafe readChildEnd(pid, &end) != 0 {
          isWaitedFor = errno == ECHILD
        } else if end.hasEnded == 1 {
          itsEnd = Self.end(as: end)
          // before it is waited for, as the handler finds no end of it after that
          unsafe programs[slot].markAsWaitedFor()
          waitpid(pid, nil, WNOHANG)
          isWaitedFor = true
        }
      }
      // the program is a process of the group too until it is waited for
      if isWaitedFor {
        hasEnded = !isThere(pid)
        // the first is made some time after the program's end, when most groups are gone
        if looks == nil { looks = LooksForGroupsEnded() }
        if !hasEnded { hasEnded = looks?.groupsNotFoundEnded(among: [pid]).isEmpty == true }
        if hasEnded { break }
      }
      if ContinuousClock.now > limit {
        if isKillSent { break }
        // the system takes a SIGKILL to a group in which each has ended by now for one that it sent, and nothing was killed by it
        if isWaitedFor, (try? groupsThatRun(among: [pid]))?.isEmpty == true {
          hasEnded = true
          break
        }
        // refused where all that is left of it runs as another user
        isKilled = kill(-pid, SIGKILL) == 0
        isKillSent = true
        // a cleanup would meet it still writing
        limit = ContinuousClock.now + timeToBeOverOnceKilled
      }
      usleep(2_000)
    }
    freeTheSlot()
    // asked before the last look at the program, as `groupsLeft(of:)` does
    let itself = MayStillRun.Group(number: pid, isOfAnotherUser: refusesSignals(pid))
    let stillRuns = !isWaitedFor && isNotOver(pid)
    if !isWaitedFor { waitOnAThreadOfItsOwn(for: pid) }
    if hasEnded { return (itsEnd, isKilled, [], nil) }
    // its own number says that it is there: no look at the processes is needed for that
    if stillRuns { return (itsEnd, isKilled, [itself], nil) }
    let left = groupsLeft(of: [pid])
    return (itsEnd, isKilled, left.known, left.notRead)
  }
}

/// Whether this process has waited for the program by another way than this library, as by a wait for any child: its number may
/// be another process's from then on, and is sent nothing. Asked directly before each first signal, as nothing else tells it:
/// another thread may take the end at any time. The few instructions between the two cannot be closed by `kill`, which takes a
/// number, whosever that is. A signal handler may ask it.
private func endIsTaken(of pid: pid_t) -> Bool {
  var end = ChildEnd()
  return unsafe readChildEnd(pid, &end) != 0 && errno == ECHILD
}

private func isNotOver(_ pid: pid_t) -> Bool {
  var end = ChildEnd()
  return unsafe readChildEnd(pid, &end) == 0 && end.hasEnded == 0
}

/// How long what was killed is waited for: a busy machine takes a while to end it, and so does the system to take back the
/// memory of one that holds much. Not the time that its caller gives a program to clean up in, which may be none.
let timeToBeOverOnceKilled: Duration = .seconds(10)

/// For a program that was not over by then: it stays a child of this process, a zombie once it is over, until it is waited for.
/// The thread lasts for as long as the program does, and there is one for each such program, so no more than the processes that
/// the system lets this user have. It ends with nothing done where this process waits for that child by another way first. Where
/// the system lets this process make no thread more, the program stays a zombie until this process ends, and nobody hears of it:
/// Foundation does not say that the thread was not made.
private func waitOnAThreadOfItsOwn(for pid: pid_t) {
  Thread {
    // a signal that this thread handles cuts the wait short
    while waitpid(pid, nil, 0) == -1, errno == EINTR {}
  }.start()
}

/// Ends the groups a program started beside its own. Where its own is to be ended too, that is done first, but for those
/// that `endWhatItStartedThenItself` ends first: one that handles signals as this library does ends what it started itself, and
/// a second signal would cut its cleanup short.
private func endGroups(
  _ groups: Set<pid_t>, within grace: Duration
) -> (known: [MayStillRun.Group], notRead: ProcessesNotRead?) {
  var looks = LooksForGroupsEnded()
  // one that is gone is not asked for again: its number may be given to another group before the second signal
  var left = groups.filter(isThere)
  for (signal, time) in [(SIGTERM, grace), (SIGKILL, timeToBeOverOnceKilled)] {
    for group in left { kill(-group, signal) }
    let limit = ContinuousClock.now + time
    while !left.isEmpty, ContinuousClock.now < limit {
      usleep(2_000)
      left = looks.groupsNotFoundEnded(among: left.filter(isThere))
    }
    if left.isEmpty { return ([], nil) }
  }
  return groupsLeft(of: left)
}

/// Of this process, as `endsOfProgramsAreLostNow` finds it, and what mends that.
#if canImport(Darwin)
  private let howTheEndsOfProgramsAreLost =
    "ignores SIGCHLD by itself, or has it handled with SA_NOCLDWAIT"
  private let havingTheEndsOfProgramsKept = keepingTheEndsOfProgramsInItsCode
#else
  private let howTheEndsOfProgramsAreLost =
    "ignores SIGCHLD, by itself or as it was started so, or has it handled with SA_NOCLDWAIT"
  // for who runs a tool that is built on this library, and cannot change its code
  private let havingTheEndsOfProgramsKept =
    "\(keepingTheEndsOfProgramsInItsCode); or have this process started by one that does not ignore SIGCHLD"
#endif

private let keepingTheEndsOfProgramsInItsCode =
  "call signal(SIGCHLD, SIG_DFL) before this start and after whatever ignores SIGCHLD; or, where this process is to "
  + "handle SIGCHLD, give it a handler without SA_NOCLDWAIT"

private let programSlots = 256

/// What a signal handler reads of a program started and not yet waited for.
private struct ProgramSlot: ~Copyable {
  /// 0 where the slot is free, and below 0 for a program that was sent a signal to end.
  // one-owner: signal-handler: the handler of the four signals reads which program to signal, and marks the one that it has asked to end
  private let number = Atomic<pid_t>(0)
  /// Not to be asked to end at the first signal. Written while the slot is free, before the number, and left as it is
  /// when the slot is given up: it says something only of the program whose number was read before it.
  // one-owner: signal-handler: the handler of the first signal reads whether it is to leave the program alone
  private let isOfTheCleanup = Atomic<Bool>(false)
  /// Whether this library has waited for the program, as it ends it. Its number stands for what is left of its group then, and
  /// for that alone, which a signal asks to end, unless it was asked before, and a second one kills.
  // one-owner: signal-handler: the handler of a signal tells by it an end that this library took from one that is gone by another way
  private let isWaitedForByThisLibrary = Atomic<Bool>(false)

  var isFree: Bool { number.load(ordering: .sequentiallyConsistent) == 0 }

  /// By a start alone, which holds `oneStartAtATime`, of a slot that is free.
  func take(for pid: pid_t, isOfTheCleanup isMarked: Bool) {
    // before the number: another thread's handler that finds the number reads what this says of it
    isOfTheCleanup.store(isMarked, ordering: .sequentiallyConsistent)
    isWaitedForByThisLibrary.store(false, ordering: .sequentiallyConsistent)
    number.store(pid, ordering: .sequentiallyConsistent)
  }

  /// By the one that holds its program, and once: another start may take it from then on.
  func free() { number.store(0, ordering: .sequentiallyConsistent) }

  func markAsWaitedFor() {
    isWaitedForByThisLibrary.store(true, ordering: .sequentiallyConsistent)
  }

  /// Sends it the signal where it holds the slot, unless it was sent one this way before: the
  /// handler, a start under way on another thread as the signal came, `askToEnd()` and the end of one let go of may each ask
  /// it to end, and one that handles signals as this library does would end at once at a second, its cleanup undone.
  func signalOnce(_ signal: Int32, to pid: pid_t) {
    let (isMarked, _) = number.compareExchange(
      expected: pid, desired: -pid, ordering: .sequentiallyConsistent)
    if isMarked { sendWhereItIsItsOwn(signal, to: pid) }
  }

  /// From a signal handler, at the first signal.
  func signalOnceWhereItIsTheWorks(_ signal: Int32) {
    // the number first: a slot may be given up and taken meanwhile, and the mark is then that of a later program, for
    // which this number no longer stands there
    let pid = number.load(ordering: .sequentiallyConsistent)
    if pid > 0, !isOfTheCleanup.load(ordering: .sequentiallyConsistent) {
      signalOnce(signal, to: pid)
    }
  }

  /// From a signal handler.
  func kill() {
    let pid = abs(number.load(ordering: .sequentiallyConsistent))
    if pid > 0 { sendWhereItIsItsOwn(SIGKILL, to: pid) }
  }

  /// Not where the program's end was taken by another way. Where this library took it, as it ends what the program left in its
  /// group, that is what gets the signal. The system is asked first and the mark is read after: the library stores the mark before
  /// it takes the end, so an end that it took is never found with the mark not there yet.
  private func sendWhereItIsItsOwn(_ signal: Int32, to pid: pid_t) {
    if !endIsTaken(of: pid) || isWaitedForByThisLibrary.load(ordering: .sequentiallyConsistent) {
      _ = Foundation.kill(-pid, signal)
    }
  }
}

/// A block made once, as a signal handler may not allocate. The handler asks each program of the work's to end, as a
/// signal sent to this process alone would leave them running. A slot is taken by a start that holds `oneStartAtATime`, and
/// given up by the one that holds its program, which waits for nothing.
private nonisolated(unsafe) let programs: UnsafeMutablePointer<ProgramSlot> = {
  let block = UnsafeMutablePointer<ProgramSlot>.allocate(capacity: programSlots)
  for slot in 0..<programSlots { unsafe (block + slot).initialize(to: ProgramSlot()) }
  return unsafe block
}()

/// Held by a start from its look for a free slot until its program is in it, which is as long as the system takes to make the
/// program: a pipe with a name among its files holds that until its other end is opened. Two starts at once would find the same
/// slot free; and on Linux one would take the raised score for this process's own and leave it with that. macOS has no such
/// score, and there it is the choice of the free slot alone that takes one start at a time. It guards no value: what is
/// known of a program is held by its `Running`. It is a lock, as a start is made in a `defer` or a `deinit` and on threads that
/// have no task, where no owner can be waited for.
// one-owner: outside-the-process: this process's own score for the kernel's choice out of memory, one for the whole process, which a start on Linux raises, makes its program under and writes back
private let oneStartAtATime = Mutex<Void>(())

func makeProgramSlots() { _ = unsafe programs }

/// From a signal handler: two words read of each slot, and two calls to the system.
func killPrograms() {
  for slot in 0..<programSlots { unsafe programs[slot].kill() }
}

/// From a signal handler, as `killPrograms`: at the first signal, by what `signalThatAsksToEnd` gives for it.
func signalTheWorksProgramsOnce(_ signal: Int32) {
  for slot in 0..<programSlots { unsafe programs[slot].signalOnceWhereItIsTheWorks(signal) }
}

/// Starts a program by `start`. On Linux, out of memory, the kernel kills the process whose score is highest, and a
/// session's own (an agent's, its shell's) is often larger than any one test: what this library starts is scored above
/// them, so what dies is work that can run again. A program takes its score from its parent as it is made, so this
/// process has the score while it starts one, and its own again after; a score written to the started program would
/// miss what that had started by then. One caller at a time, as the score is the whole process's.
///
/// By one descriptor, taken before the score is raised: another thread may have taken the last file by the time it is to be
/// written back. Where none is to be had, as the system has no such file, lets it be read or raised by nobody or has no file
/// left to open, the program starts with the score that this process has.
private func scoredToDieFirst(
  _ start: () -> Int32
) -> (status: Int32, scoreNotSetBack: ScoreNotSetBack?) {
  #if os(Linux)
    let file = scoreOfThisProcessOpened()
    if file == -1 { return (start(), nil) }
    defer { close(file) }
    // as many as a number from -1000 to 1000 takes, and the end of its line
    var own = [UInt8](repeating: 0, count: 6)
    let size = unsafe read(file, &own, own.count)
    let raised = Array("\(ScoreNotSetBack.raised)".utf8)
    guard size > 0, unsafe write(file, raised, raised.count) == raised.count else {
      return (start(), nil)
    }
    let status = start()
    if unsafe write(file, own, size) == size { return (status, nil) }
    let error = errno
    let number = String(decoding: own[..<size].filter { $0 != UInt8(ascii: "\n") }, as: UTF8.self)
    return (status, ScoreNotSetBack(own: number, error: error))
  #else
    return (start(), nil)
  #endif
}

/// This process's own score, which it is left without.
private struct ScoreNotSetBack {
  static let raised = 900
  let own: String
  /// The system's number of its error.
  let error: Int32

  var said: String {
    unsafe "the score by which the kernel chooses what it kills out of memory was raised to \(Self.raised) for this start, for this "
      + "process too, and could not be set back to \(own): \(String(cString: strerror(error)))"
  }
  /// With what mends it, as a sentence without its full stop.
  var whatFollows: String {
    "This process is now among the first that the kernel kills, and what it starts by another way too: write it back by echo "
      + "\(own) > /proc/\(getpid())/oom_score_adj run as root, or start this process again"
  }
}

#if os(Linux)
  /// Its descriptor, or -1. From 3 up, as a program is given 0, 1 and 2: where this process has one of those closed, a path of
  /// the program's files that names it, as /dev/stdout, would be of this file.
  private func scoreOfThisProcessOpened() -> Int32 {
    let opened = unsafe open("/proc/self/oom_score_adj", O_RDWR | O_CLOEXEC)
    if opened == -1 || opened > 2 { return opened }
    defer { close(opened) }
    return fcntl(opened, F_DUPFD_CLOEXEC, 3)
  }
#endif

/// Where a program of that name is looked for, in turn, each as the system reads it in the folder the program starts in: a
/// path from the root in its place names nothing where that folder has none, or where one above it may not be entered. An
/// empty entry has "./" for it, and not the name alone, which an interpreter would take for an option where it begins with
/// "-", and which would be a script's `$0` with no "/".
func candidates(_ program: String, on path: String) -> [String] {
  if program.bytesHold("/") { return [program] }
  return path.parts(betweenBytesOf: ":").map { entry in
    "\(entry.isEmpty ? "." : entry)/\(program)"
  }
}

/// The file that a start of a program of that name in `folder` runs, with these variables: what `Running` starts and what
/// `programOnPath` says. The path is as the system reads it in that folder.
private func fileThatStarts(
  for program: String, in folder: String?, with variables: [Variable]
) throws(Refused) -> String {
  if let folder { try refuseWhereThatIsNoFolder(folder) }
  // one named with a "/" is looked for on no PATH
  guard let path = program.bytesHold("/") ? "" : variables.value(of: "PATH") else {
    throw Refused(
      "the variables it starts with hold no PATH to look for \(Running.firstWords(of: [program])) on: add one, as \"PATH\": "
        + "\"/usr/local/bin:/usr/bin:/bin\" in environment: .only([…]) or .ofThisProcess(adding: […]), and do not "
        + "name it in leavingOut:, or name the program by its path from the root")
  }
  return try found(program, on: path, startingIn: folder)
}

private func refuseWhereThatIsNoFolder(_ folder: String) throws(Refused) {
  if folder.isEmpty {
    throw Refused(
      "the path of the folder it is to start in is empty. "
        + "FileManager.default.currentDirectoryPath is empty where the system gives no path of the folder that this "
        + "process runs in, as it was removed, its path is too long or, on macOS, a folder above it may not be entered, "
        + "and most often such a path comes from there. Where it was removed, start this process in a folder that is "
        + "there. Where it is still there, leave in: out, and the program starts in it. Or, in the code of this start, "
        + "name one in in:"
    )
  }
  var isFolder: ObjCBool = false
  if unsafe FileManager.default.fileExists(atPath: folder, isDirectory: &isFolder),
    isFolder.boolValue
  {
    return
  }
  let mend =
    readInAFolderWithNoPath(
      fromTheRoot(folder), whereThatIsThere: "\(folder) has to name a folder"
    ).map { "its path \($0) in in:" }
    ?? "make it before this start, or name another in in:"
  throw Refused("the folder \(folder) it is to start in is not there or is no folder: \(mend)")
}

private func found(
  _ program: String, on path: String, startingIn folder: String?
) throws(Refused) -> String {
  for file in candidates(program, on: path) {
    let here = asReadHere(file, in: folder)
    // a folder of the program's name is passed over, as the system passes over it
    if isRegularFile(here),
      FileManager.default.isExecutableFile(atPath: here)
    {
      return file
    }
  }
  let shown = Running.firstWords(of: [program])
  if program.bytesBegin(with: "/") {
    throw Refused("\(shown) is no file that runs: give the path of one")
  }
  if program.bytesHold("/") {
    let file = fromTheRoot(program, in: folder)
    let shownFile = Running.firstWords(of: [file])
    if let read = readInAFolderWithNoPath(
      file, whereThatIsThere: "\(shownFile) has to name a file that this process may run")
    {
      throw Refused("\(shownFile) is no file that runs: its path \(read)")
    }
    throw Refused(
      "\(shownFile), \(shown) read in the folder it starts in, is no file that runs: give its path from that "
        + "folder, or from the root")
  }
  throw Refused(
    "no folder of the PATH holds \(shown) (\(path)): install it, or add its folder to the PATH",
    notOnThePath: Refused.NotOnThePath(program: program, path: path))
}

/// The path from the root of the file that `Running` starts for a program of that name with the same `in:` and `environment:`,
/// looked for as a start looks for it: refused where that start would be, for the folder, the name, the variables or as no
/// folder of their PATH holds the program. Nothing is started by it, and what else a start is refused for is not looked at, as a
/// signal or the program's files.
///
/// A path that is not from the root stays so where the system gives this process no path of its own folder, as that was removed,
/// its path is too long or, on macOS, a folder above it may not be entered: "bin/sh" then, or "./sh" for an empty entry of the
/// PATH, behind `folder` where one is given, which this process reads in its own folder. Where a folder above this process's
/// may not be entered, Linux gives a path from the root all the same, and that path, which goes through the closed folder,
/// starts nothing: give `Running` the name there.
public func programOnPath(
  _ program: String, in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess()
) throws(Refused) -> String {
  try refuseWhatTheSystemReadsAsAnother(
    words: [program], steps: folder.map { [.enters(folder: $0)] } ?? [],
    variables: environment.given)
  return fromTheRoot(
    try fileThatStarts(for: program, in: folder, with: environment.variables), in: folder)
}

@available(
  *, unavailable,
  message: """
    write environment: .ofThisProcess(adding: ["PATH": path]) in the place of path: path, or the in: and the environment: \
    that the start is given
    """
)
public func programOnPath(_ program: String, path: String?) throws -> String {
  fatalError("unavailable")
}
