import Foundation

/// Runs a program to its end, as `Running` starts it, with what it prints written where `output` and `errors` say; another end than
/// exit status 0 is refused, by the end's whole words and with it as `end`.
///
/// What runs on after the program's end, and what is ended past `bound`: see `Running.wait(stoppingAfter:)`. The signals that the
/// first call takes for this process: see `handleSignals()`. The program is the work's: see `AtASignal`, which another form
/// of this takes as `atASignal:`.
///
/// `input` is the path of the file that the program reads, as the start of `Running` takes it, whose words say in which folder it is read
/// and which is refused: without it the program reads nothing. A pipe with a name holds the start, with no bound, until something has
/// opened it for writing, as `OutputDestination.file` says: the time of `stoppingAfter:` has not begun by then. So it is at `attempt`,
/// `attemptInBytes`, `attemptInOneLog` and `answer`.
///
/// A `stoppingAfter:` of 0 or less is refused before the program is started, here and at `attempt`, `attemptInBytes`, `attemptInOneLog`
/// and `answer`.
/// `Running.wait(stoppingAfter:)` refuses it too, but of a program that runs, which it ends.
///
/// Where the start is refused, the files of `output` and `errors` are as they were if this library refused it, as for a
/// program that is on no PATH, and emptied already if the system refused the program, as a script whose interpreter is not
/// there: the words at the start of `Running` say which refusal has emptied which. One refusal of a start is of a program that ran, and
/// may have written them: it is said there too, and `Refused.isOfAStartWhoseProgramRan` is true of it.
///
/// A secret is no word of `words`: the start of `Running` says why, and how it goes to the program.
public func run(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  output: OutputDestination, errors: OutputDestination,
  stoppingAfter bound: Duration = programTimeBound
) throws {
  try run(
    words, in: folder, environment: environment, input: input, output: output, errors: errors,
    stoppingAfter: bound, atASignal: .endsAsWork)
}

/// As `run(_:in:environment:input:output:errors:stoppingAfter:)`, for a program whose start says whose it is: see `AtASignal`, which tells
/// too why the bound is to be named.
public func run(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  output: OutputDestination, errors: OutputDestination,
  stoppingAfter bound: Duration, atASignal: AtASignal
) throws {
  try refuseNoTime(bound, for: words)
  let end = try Running(
    words, in: folder, environment: environment, input: input, output: output, errors: errors,
    atASignal: atASignal
  ).wait(stoppingAfter: bound)
  guard end == .exited(0) else {
    throw Refused(
      "\(Running.firstWords(of: words)) ended with "
        + end.followed(by: whereItsWordsAre(input: input, output: output, errors: errors), or: nil),
      end: end)
  }
}

/// Before the program is started.
private func refuseNoTime(_ bound: Duration, for words: [String]) throws(Refused) {
  if bound > .zero { return }
  throw Refused(
    "cannot start \(Running.firstWords(of: words)): stoppingAfter: is \(bound.inWords), and a bound is above 0: give the time that the "
      + "program may run for, or start it by Running and end it now by end()")
}

/// Nothing where its errors went to this process's own, as they stand above the refusal then. The refusal of a program that this
/// process stopped leaves it out: what ended that one is its bound, which the words of the stop say, and no error of its own.
private func whereItsWordsAre(input: String, output: OutputDestination, errors: OutputDestination)
  -> String
{
  let files = filesAsTheProgramHasThem(
    StepOfAStart.all(input: input, output: output, errors: errors, folder: nil))
  guard let errors = files.first(where: { $0.file.use == .errors })?.path else { return "" }
  // a pipe's and a terminal's size say nothing of what was written there
  let status = fileStatus(errors)
  let isEmpty = status.map { $0.st_mode & S_IFMT == S_IFREG && $0.st_size == 0 } ?? false
  let isNowhere = isOneFile(errors, "/dev/null")
  let errorsFile = "\(fromTheRoot(errors))\(isEmpty ? ", which holds nothing" : "")"
  guard let output = files.first(where: { $0.file.use == .output })?.path else {
    return "; its errors went to \(errorsFile)"
  }
  if isOneFile(output, errors) { return "; its output and its errors went to \(errorsFile)" }
  let andItsOutput = isEmpty || isNowhere ? ", and its output to \(fromTheRoot(output))" : ""
  return "; its errors went to \(errorsFile)\(andItsOutput)"
}

/// How a program ended, what it printed to its output, and what it printed to its errors, the two apart: for whoever reads the
/// output, as a warning stands in `errors`, of a program that ended with exit status 0 too, and is no part of `output`. In which
/// order the two were written is not told: `attemptInOneLog` keeps it, for whoever shows both to a reader.
///
/// Of either text each "\n" and each "\r\n" that stands at its end is left out, and nothing else: `attemptInBytes` gives those of the
/// output too. `output` is what the program wrote and no other character: where that is no UTF-8, also as a stop cut the program short
/// within a character, the call is refused, with the place of the first such byte, how the program ended, and the way to the bytes,
/// which is `attemptInBytes`. So that is the call for an output that may hold any byte, as names of files and what a git repository
/// holds. `errors` are for a reader, and have U+FFFD in place of such bytes.
///
/// `input` is the path of the file that the program reads, as at `run`: without it the program reads nothing.
///
/// What runs on after the program's end, and what is ended past `bound`: see `Running.wait(stoppingAfter:)`. Of a program ended so
/// `output` and `errors` are what it had printed by its end, in the time that it had to end too.
///
/// `outputUpTo` is how many bytes the output may have, and as many the errors, each of the two by itself, as both are held in
/// this process's memory. A program that prints more is ended as one past its time is, and the call is refused, as a part is
/// never given as the whole: the refusal says which of the two it was, how much that held and how the program ended. Its `end`
/// is the `.stoppedByThisProcess` of a program that was ended, and nil where the program had ended by itself first, whose end is its
/// `endThatIsNotTheCause`. The sizes
/// are looked at each time that this call looks whether the program has ended, some milliseconds apart, and once more
/// after its end: what it writes between two looks, and in its time to end, stands beyond the bound on the disk of the
/// temporary folder until this call is over. What is larger is had by the same call of `run`, with both files named, which the
/// caller reads in parts. A bound of 0 or less is refused.
///
/// Each of the two files is open in this process from before the start until this call is over, and is looked at and read by that
/// alone, whatever the program does to its name. Where no file is left for them the call is refused, before the program has done
/// anything. A stop of the program needs one file more on Linux: see `MayStillRun.NotKnown`.
///
/// What is given is what the two held at the look at their sizes right after the program's end: nothing that the program left
/// running prints after that is given, and where something makes a file shorter after that, the call is refused, with both sizes,
/// as a part is never given as the whole. What stays unknown is what is done between the program's end and that look, as nothing
/// tells it from what the program itself did; and a file that is made shorter after it, and written full again before it is read.
///
/// Refused too where the system does not read back what it printed, as from a disk that fails: the folder it printed
/// into is left then, for that to be read there, and the refusal says how both are done, to read it and to remove the folder.
/// Refused too where that folder cannot be removed, which may hold what was printed still. `Refused.folderOfWhatWasPrinted` is the
/// folder that is left, by either. Of a program that was ended
/// either refusal has the `.stoppedByThisProcess` as its `end`; an end of the program's own is not the cause, and is its
/// `endThatIsNotTheCause`.
///
/// The signals that the first call takes for this process: see `handleSignals()`. The program is the work's: see `AtASignal`, which
/// another form of this takes as `atASignal:`.
///
/// A secret is no word of `words`: the start of `Running` says why, and how it goes to the program.
public func attempt(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration = programTimeBound
) throws -> (end: End, output: String, errors: String) {
  try attempt(
    words, in: folder, environment: environment, input: input, outputUpTo: bytes,
    stoppingAfter: bound,
    atASignal: .endsAsWork)
}

/// As `attempt(_:in:environment:input:outputUpTo:stoppingAfter:)`, for a program whose start says whose it is: see `AtASignal`, which
/// tells too why the bound is to be named.
public func attempt(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration, atASignal: AtASignal
) throws -> (end: End, output: String, errors: String) {
  try attemptApart(
    words, in: folder, environment: environment, input: input, outputUpTo: bytes,
    stoppingAfter: bound,
    atASignal: atASignal, reading: { try $0.text(of: .output) })
}

/// As `attempt(_:in:environment:input:outputUpTo:stoppingAfter:)`, with `output` as every byte that the program wrote there, the line ends at
/// its end too, whatever they are: for data that may be no UTF-8, as names of files and what a git repository holds, which `attempt`
/// refuses. Whoever wants a text of it for a reader writes `String(decoding: output, as: UTF8.self)`, which has U+FFFD in place of
/// bytes that are no UTF-8.
///
/// `errors` are a text for a reader, as at `attempt`, and all else is as there: the `input`, the bounds, what is refused, and the signals.
///
/// A secret is no word of `words`: the start of `Running` says why, and how it goes to the program.
public func attemptInBytes(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration = programTimeBound
) throws -> (end: End, output: [UInt8], errors: String) {
  try attemptInBytes(
    words, in: folder, environment: environment, input: input, outputUpTo: bytes,
    stoppingAfter: bound,
    atASignal: .endsAsWork)
}

/// As `attemptInBytes(_:in:environment:input:outputUpTo:stoppingAfter:)`, for a program whose start says whose it is: see `AtASignal`, which
/// tells too why the bound is to be named.
public func attemptInBytes(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration, atASignal: AtASignal
) throws -> (end: End, output: [UInt8], errors: String) {
  try attemptApart(
    words, in: folder, environment: environment, input: input, outputUpTo: bytes,
    stoppingAfter: bound,
    atASignal: atASignal, reading: { try $0.allBytes(of: .output) })
}

/// What `attempt` and `attemptInBytes` are but for what each gives of the output.
private func attemptApart<Output>(
  _ words: [String], in folder: String?, environment: ProgramEnvironment, input: String,
  outputUpTo bytes: Int, stoppingAfter bound: Duration, atASignal: AtASignal,
  reading output: (Printed) throws -> Output
) throws -> (end: End, output: Output, errors: String) {
  try refuseNoTime(bound, for: words)
  try refuseNoOutput(bytes, for: words)
  return try inScratch(of: words, atASignal) { scratch in
    let printed = try Printed(
      by: words, in: folder, environment: environment, input: input, isInOneFile: false,
      isRefusedForItsFailure: false, outputUpTo: bytes,
      stoppingAfter: bound, atASignal: atASignal, scratch: scratch)
    try printed.refuseWhatIsPastItsBound()
    let (output, errors) = (try output(printed), try printed.textToShow(of: .errors))
    return (made: (printed.end, output, errors), end: printed.end, isItsEndSaid: true)
  }
}

/// How a program ended, and all it printed, its output and its errors in one text, in the order they were written: for whoever
/// shows it to a reader, as a test that failed or a build. No data is to be read from it: a warning stands in it as a part of what
/// the program answers, of one that ended with exit status 0 too, and nothing tells the two apart. `attempt` gives them apart,
/// and `answer` the output alone.
///
/// Each "\n" and each "\r\n" that stands at the end of `log` is left out, and nothing else. It has U+FFFD in place of bytes that
/// are no UTF-8. Whoever needs either as the program wrote it, or more than `outputUpTo` allows, calls `run` with
/// `output: .file(…)` and `errors: .file(…)` of one path: it throws unless the program ends with exit status 0, and leaves the
/// file as it was written also then.
///
/// `outputUpTo` is how many bytes the two may have together. This process has the one file open. All else is as at
/// `attempt(_:in:environment:input:outputUpTo:stoppingAfter:)`.
///
/// A secret is no word of `words`: the start of `Running` says why, and how it goes to the program.
public func attemptInOneLog(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration = programTimeBound
) throws -> (end: End, log: String) {
  try attemptInOneLog(
    words, in: folder, environment: environment, input: input, outputUpTo: bytes,
    stoppingAfter: bound,
    atASignal: .endsAsWork)
}

/// As `attemptInOneLog(_:in:environment:input:outputUpTo:stoppingAfter:)`, for a program whose start says whose it is: see `AtASignal`,
/// which tells too why the bound is to be named.
public func attemptInOneLog(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration, atASignal: AtASignal
) throws -> (end: End, log: String) {
  try refuseNoTime(bound, for: words)
  try refuseNoOutput(bytes, for: words)
  return try inScratch(of: words, atASignal) { scratch in
    let printed = try Printed(
      by: words, in: folder, environment: environment, input: input, isInOneFile: true,
      isRefusedForItsFailure: false, outputUpTo: bytes,
      stoppingAfter: bound, atASignal: atASignal, scratch: scratch)
    try printed.refuseWhatIsPastItsBound()
    return (
      made: (printed.end, try printed.textToShow(of: .output)), end: printed.end, isItsEndSaid: true
    )
  }
}

// The four below are here for the compiler's words alone: it takes them for a use of the one text that attempt gave before, which its
// own words at the call above would not send to attemptInOneLog. The two that take an Int are for a bound as it was written then: of
// that alone the compiler would speak first, and of the text in the build after it.

@available(
  *, unavailable,
  message:
    "attempt gives the output and the errors apart, as (end, output, errors), for whoever reads the output; for both in one text, in the order they were written, to show it to a reader, write attemptInOneLog, which gives (end, log)"
)
public func attempt(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  stoppingAfter bound: Duration = programTimeBound
) throws -> (end: End, text: String) { fatalError("no call of it compiles") }

@available(
  *, unavailable,
  message:
    "attempt gives the output and the errors apart, as (end, output, errors), for whoever reads the output; for both in one text, in the order they were written, to show it to a reader, write attemptInOneLog, which gives (end, log)"
)
public func attempt(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  stoppingAfter bound: Duration, atASignal: AtASignal
) throws -> (end: End, text: String) { fatalError("no call of it compiles") }

@available(
  *, unavailable,
  message:
    "stoppingAfter: takes a Duration: write .seconds(60) for 60, which is all where output or errors is read of it; and attempt gives the output and the errors apart, as (end, output, errors), for whoever reads the output; for both in one text, in the order they were written, to show it to a reader, write attemptInOneLog, which gives (end, log)"
)
public func attempt(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  stoppingAfter seconds: Int
) throws -> (end: End, text: String) { fatalError("no call of it compiles") }

@available(
  *, unavailable,
  message:
    "stoppingAfter: takes a Duration: write .seconds(60) for 60, which is all where output or errors is read of it; and attempt gives the output and the errors apart, as (end, output, errors), for whoever reads the output; for both in one text, in the order they were written, to show it to a reader, write attemptInOneLog, which gives (end, log)"
)
public func attempt(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  stoppingAfter seconds: Int, atASignal: AtASignal
) throws -> (end: End, text: String) { fatalError("no call of it compiles") }

/// What a program printed to its output, up to its end, and nothing of its errors: what one that ended with exit status 0 wrote
/// there, as a warning, is not told, and `attempt` gives it. Each "\n" and each "\r\n" that stands at the end of the text is left
/// out, and nothing else: `attemptInBytes` gives those too.
///
/// Refused where the program ended otherwise than with exit status 0, with the last lines of its errors before the end's
/// whole words, and with that end as `end`. Where it wrote no error they are the last of its output, and none where that is
/// more than `outputUpTo` allows, as such a flood is not the program's word on why it failed: the refusal says how much it
/// held. They have U+FFFD in place of bytes that are no UTF-8. They are the last 40 lines, and of those no more than the last
/// 16 KiB; what is left out is said before them.
///
/// `input` is the path of the file that the program reads, as at `run`: without it the program reads nothing.
///
/// What runs on after the program's end, and what is ended past `bound`: see `Running.wait(stoppingAfter:)`.
///
/// `outputUpTo` is as at `attempt(_:in:environment:input:outputUpTo:stoppingAfter:)`: the bound of the output, and of the errors by
/// themselves, though they are not given. The `end` of the refusal is the `.stoppedByThisProcess` of a program that was ended for
/// it, the program's own end where it had ended by itself first otherwise than with exit status 0, and nil where that was exit
/// status 0, which is its `endThatIsNotTheCause` then. Refused, as there, where the output is no UTF-8, with `attemptInBytes` as the way to the bytes: that throws for no end,
/// so its caller looks at the `end`.
///
/// This process has the two files open, as at `attempt`, and the output is refused as there where something made it shorter
/// after the program's end. Of the errors of a program that failed what is there is shown then, and the output where nothing of
/// them is. Refused too, with nothing of what it printed, where the system does not read that back: the folder it printed into
/// is left then, for that to be read there, and the refusal says how both are done, to read it and to remove the folder.
/// Refused too where that folder cannot be removed, which may hold what was printed still. `Refused.folderOfWhatWasPrinted` is the
/// folder that is left, by either.
///
/// The signals that the first call takes for this process: see `handleSignals()`. The program is the work's: see `AtASignal`, which
/// another form of this takes as `atASignal:`.
///
/// A secret is no word of `words`: the start of `Running` says why, and how it goes to the program.
public func answer(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration = programTimeBound
) throws -> String {
  try answer(
    words, in: folder, environment: environment, input: input, outputUpTo: bytes,
    stoppingAfter: bound,
    atASignal: .endsAsWork)
}

/// As `answer(_:in:environment:input:outputUpTo:stoppingAfter:)`, for a program whose start says whose it is: see `AtASignal`, which tells
/// too why the bound is to be named.
public func answer(
  _ words: [String], in folder: String? = nil, environment: ProgramEnvironment = .ofThisProcess(),
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration, atASignal: AtASignal
) throws -> String {
  try refuseNoTime(bound, for: words)
  try refuseNoOutput(bytes, for: words)
  return try inScratch(of: words, atASignal) { scratch in
    let printed = try Printed(
      by: words, in: folder, environment: environment, input: input, isInOneFile: false,
      isRefusedForItsFailure: true, outputUpTo: bytes,
      stoppingAfter: bound, atASignal: atASignal, scratch: scratch)
    let end = printed.end
    guard end == .exited(0) else {
      // an output past its bound is not the program's word on why it failed
      let said =
        try printed.lastLines(of: .errors)
        ?? (printed.isPastItsBound(.output) ? nil : printed.lastLines(of: .output))
      try printed.refuseWhatIsPastItsBound(after: said)
      throw Refused(
        (said.map { "\($0)\n" } ?? "") + "\(Running.firstWords(of: words)) ended with "
          + end.followed(
            by: said == nil ? "; it printed no text" : "",
            or: said == nil ? "It printed no text" : nil),
        end: end)
    }
    try printed.refuseWhatIsPastItsBound()
    return (made: try printed.text(of: .output), end: end, isItsEndSaid: false)
  }
}

/// Before the program is started.
private func refuseNoOutput(_ bytes: Int, for words: [String]) throws(Refused) {
  if bytes > 0 { return }
  throw Refused(
    "cannot start \(Running.firstWords(of: words)): outputUpTo: is \(bytes), and a bound is above 0: give the bytes that the "
      + "program may print, or, where nothing of them is to be read, call run with output: .file(\"/dev/null\") and errors: "
      + ".file(\"/dev/null\"), which throws unless the program ends with exit status 0"
  )
}

/// A program that has been run, with what it printed in files of its folder, or in one.
struct Printed {
  let words: [String]
  let end: End
  /// With what each held at the program's end, or as it was ended for that where this was more. The same file twice where it is in
  /// one.
  private let output, errors: (file: PrintedFile, size: Int)
  private let isInOneFile: Bool
  /// The `end` of each refusal of what it printed: never exit status 0, as what is wrong is another thing then.
  private let endOfARefusal: End?

  /// For what is wrong with what it printed.
  private func refused(_ description: String) -> Refused {
    Refused(
      description, end: endOfARefusal, endThatIsNotTheCause: endOfARefusal == nil ? end : nil)
  }

  /// `isRefusedForItsFailure` is of a caller that throws for each end but exit status 0 in any case.
  init(
    by words: [String], in folder: String?, environment: ProgramEnvironment, input: String,
    isInOneFile: Bool,
    isRefusedForItsFailure: Bool,
    outputUpTo bytes: Int, stoppingAfter bound: Duration, atASignal: AtASignal, scratch: String
  ) throws {
    func made(_ name: FileOfAStart.Use, for holds: [FileOfAStart.Use]) throws -> PrintedFile {
      let path = "\(scratch)/\(name.rawValue)"
      do { return try PrintedFile(making: path, for: holds, bound: bytes) } catch {
        // as where the folder is not made (`inScratch`)
        try refuseAStartOfTheWorksAfterASignal(of: words, atASignal)
        throw RefusedStart(
          words: words, program: "", folder: folder, steps: [], error: error.error
        ).refusal(toOpen: FileOfAStart(use: name, path: path, isOfThisLibrary: true))
      }
    }
    let output = try made(.output, for: isInOneFile ? [.output, .errors] : [.output])
    let errors = isInOneFile ? output : try made(.errors, for: [.errors])
    let (end, endedFor) = try Running(
      words, in: folder, environment: environment, input: input, output: .file(output.path),
      errors: .file(errors.path), atASignal: atASignal, scratch: scratch
    ).wait(stoppingAfter: bound, printingInto: isInOneFile ? [output] : [output, errors])
    self.words = words
    self.end = end
    let endOfARefusal = isRefusedForItsFailure && end != .exited(0) ? end : onlyAStop(end)
    self.endOfARefusal = endOfARefusal
    func size(of file: PrintedFile, atLeast endedFor: Int) throws -> Int {
      do { return max(try file.size(), endedFor) } catch {
        throw NotReadBack(
          file.path, error, printedBy: words, whichEndedWith: end, end: endOfARefusal)
      }
    }
    self.output = (output, try size(of: output, atLeast: endedFor[0]))
    self.errors = (errors, try size(of: errors, atLeast: endedFor[endedFor.count - 1]))
    self.isInOneFile = isInOneFile
  }

  private func printed(as use: FileOfAStart.Use) -> (file: PrintedFile, size: Int) {
    use == .errors ? errors : output
  }

  func isPastItsBound(_ use: FileOfAStart.Use) -> Bool {
    let (file, size) = printed(as: use)
    return size > file.bound
  }

  /// `said` is what the refusal shows of what the program printed, before its own words. A part is not given as all there is.
  func refuseWhatIsPastItsBound(after said: String? = nil) throws(Refused) {
    let past = (isInOneFile ? [output] : [output, errors]).filter { $0.size > $0.file.bound }
    guard let bound = past.first?.file.bound else { return }
    let held = past.map { file, size in
      "its \(file.holds.map(\.rawValue).joined(separator: " and its ")) held \(size) bytes"
        + (file.holds.count > 1 ? " together" : "")
    }.joined(separator: " and ")
    let more = "more than the \(bound) of outputUpTo:, and a part of it is not given as the whole"
    let mend =
      "have it print less, or, \(inTheCodeOfThisCall) give a larger outputUpTo:, or "
      + "\(callingRun(intoOneFile: isInOneFile)), to be read in parts"
    throw refused(
      (said.map { "\($0)\n" } ?? "") + "\(Running.firstWords(of: words)) ended with "
        + end.followed(
          by: ", but \(held), \(more): \(mend)",
          or: "\(held.prefix(1).uppercased() + held.dropFirst()), \(more): \(mend)"))
  }

  private func refusal(of file: PrintedFile, thatHeld size: Int, andNowHolds now: Int) -> Refused {
    let its =
      file.holds.count > 1
      ? "its output and its errors together held \(bytes(size)) as it ended, and hold \(now) now"
      : "its \(file.holds[0].rawValue) held \(bytes(size)) as it ended, and \(file.holds[0] == .errors ? "hold" : "holds") \(now) now"
    let causeAndMend =
      "something that the program left running made the file shorter, and a part of it is not given as the whole: have the "
      + "program wait for what it starts before it ends, or have that write elsewhere, as by > /dev/null 2>&1"
    return refused(
      "\(Running.firstWords(of: words)) ended with "
        + end.followed(
          by: ", but \(its): \(causeAndMend)",
          or: "\(its.prefix(1).uppercased() + its.dropFirst()): \(causeAndMend)"))
  }

  /// For a reader: with U+FFFD for what is no UTF-8.
  func textToShow(of use: FileOfAStart.Use) throws -> String {
    try textAndFirstOfNoUTF8(of: use, isToShow: true).text
  }

  /// For whoever reads data from it: a character that the program did not write is not given.
  func text(of use: FileOfAStart.Use) throws -> String {
    let (text, firstOfNoUTF8) = try textAndFirstOfNoUTF8(of: use, isToShow: false)
    guard let first = firstOfNoUTF8 else { return text }
    let said =
      "\(use.rawValue) is no UTF-8: the first byte that is of no character is byte \(first.place + 1) of "
      + "\(printed(as: use).size), 0x\(String(first.byte, radix: 16)): "
      + "have it print UTF-8, or, \(inTheCodeOfThisCall) call attemptInBytes, which gives the output as the bytes that the program "
      + "wrote, with its end and its errors, and throws for no end: look at the end that it gives"
    throw refused(
      "\(Running.firstWords(of: words)) ended with "
        + end.followed(by: ", but its \(said)", or: "Its \(said)"))
  }

  /// For whoever reads data that may be of any bytes: all that the program wrote, the line ends at its end too.
  func allBytes(of use: FileOfAStart.Use) throws -> [UInt8] {
    try whatItHeld(as: use) { file, size throws(BytesNotGiven) in try file.bytes(0..<size) }
  }

  private func textAndFirstOfNoUTF8(of use: FileOfAStart.Use, isToShow: Bool) throws -> (
    text: String, firstOfNoUTF8: ByteOfNoUTF8?
  ) {
    try whatItHeld(as: use) { file, size throws(BytesNotGiven) in
      try file.text(upTo: size, isToShow: isToShow)
    }
  }

  /// Read by `read`, which is given the file and what that held at the program's end: refused where that is not all given.
  private func whatItHeld<Held>(
    as use: FileOfAStart.Use, _ read: (PrintedFile, Int) throws(BytesNotGiven) -> Held
  ) throws -> Held {
    let (file, size) = printed(as: use)
    do { return try read(file, size) } catch {
      switch error {
      case .notRead(let notRead):
        throw NotReadBack(
          file.path, notRead, printedBy: words, whichEndedWith: end, end: endOfARefusal)
      case .shorter(let now): throw refusal(of: file, thatHeld: size, andNowHolds: now)
      }
    }
  }

  /// For the refusal of a program that failed.
  func lastLines(of use: FileOfAStart.Use) throws(NotReadBack) -> String? {
    let (file, size) = printed(as: use)
    do { return try file.lastLines(of: use, upTo: size) } catch {
      throw NotReadBack(
        file.path, error, printedBy: words, whichEndedWith: end, end: endOfARefusal)
    }
  }
}

/// The system refused a read of what a program printed: the folder it is in is not removed then.
struct NotReadBack: Error {
  /// With the file, the system's words and what to look at, and nothing of the folder.
  let description: String
  /// Where the call is refused for that in any case, and a stop always: nothing else tells the caller then that the bound was
  /// met, nor what may still run.
  let end: End?
  /// How the program ended where `end` is nil.
  let endThatIsNotTheCause: End?

  init(
    _ path: String, _ notRead: FileNotRead, printedBy words: [String],
    whichEndedWith itsEnd: End, end: End?
  ) {
    let temporary = FileManager.default.temporaryDirectory.path
    let causeAndMend =
      "cannot be read from \(path): \(unsafe String(cString: strerror(notRead.error))): what mends it is not known "
      + "here. Look at the disk that holds the temporary folder, as with df -h "
      + "\(quotedForAShell(temporary)), and at what the system's log says of it"
      + whereTheCommandsAreRun(temporary)
    description =
      "\(Running.firstWords(of: words)) ended with "
      + itsEnd.followed(
        by: ", but what it printed \(causeAndMend)", or: "What it printed \(causeAndMend)")
    self.end = end
    endThatIsNotTheCause = end == nil ? itsEnd : nil
  }
}

/// The way to what a program prints that no text gives. `run` takes no call that leaves out one of the two.
func callingRun(intoOneFile isInOneFile: Bool) -> String {
  "call run with output: .file(…) and errors: .file(…)\(isInOneFile ? " of one path" : ""), which throws unless the program ends "
    + "with exit status 0, and leaves the \(isInOneFile ? "file as it was" : "files as they were") written also then"
}

private func onlyAStop(_ end: End) -> End? {
  if case .stoppedByThisProcess = end { end } else { nil }
}

/// A folder for one program's output, deleted after, unless that could not be read.
/// The work gives how `words` ended beside what it made: a refusal for the folder has a stop as its `end` and another end as its
/// `endThatIsNotTheCause`, as where the output could not be read. Its words say the end where the caller is given it (`isItsEndSaid`).
private func inScratch<Made>(
  of words: [String], _ atASignal: AtASignal,
  _ work: (String) throws -> (
    made: Made, end: End, isItsEndSaid: Bool
  )
) throws -> Made {
  let folder: String
  do { folder = try makeScratch() } catch {
    // the start, which comes after the folder and its files are made, is what looks for a signal: a program of the work's is not started
    // after one, whatever could not be made for it, and the cleanup may have removed the temporary folder. Looked for here and where a
    // file is not made, and not before each is: where all can be made, a call of no such program says that first after a signal too
    try refuseAStartOfTheWorksAfterASignal(of: words, atASignal)
    throw error
  }
  let made = Result { try work(folder) }
  if case .failure(let error as NotReadBack) = made {
    let refused = Refused(
      "\(error.description). The folder \(folder) is not removed: \(readingAndRemoving(folder))",
      end: error.end, endThatIsNotTheCause: error.endThatIsNotTheCause)
    // the program may have removed it
    if fileStatus(folder) == nil, errno == ENOENT { throw refused }
    throw refused.leaving(theFolderOfWhatWasPrinted: folder)
  }
  do {
    try removeScratch(folder)
  } catch {
    let isLeft =
      "\(folder) cannot be removed: \(systemsWords(of: error, at: folder)): \(readingAndRemoving(folder))"
    switch made {
    case .failure(let first):
      let said = "\(first); and \(isLeft)"
      throw ((first as? Refused)?.replacingDescription(with: said) ?? Refused(said))
        .leaving(theFolderOfWhatWasPrinted: folder)
    case .success(let (_, end, isItsEndSaid)):
      let said =
        isItsEndSaid
        ? "\(Running.firstWords(of: words)) ended with \(end.followed(by: "; and \(isLeft)", or: isLeft))"
        : isLeft
      let stop = onlyAStop(end)
      throw Refused(said, end: stop, endThatIsNotTheCause: stop == nil ? end : nil)
        .leaving(theFolderOfWhatWasPrinted: folder)
    }
  }
  return try made.get().made
}

/// A folder that is not there is as this leaves one: its program may have removed it, and what it printed is read by the descriptor.
private func removeScratch(_ folder: String) throws {
  // by rmdir first, which opens no file: Foundation's removal on macOS opens a folder, an empty one too, and where no file is left to
  // open the call is refused before it has made one in it
  if unsafe rmdir(folder) == 0 || errno == ENOENT { return }
  do {
    try FileManager.default.removeItem(atPath: folder)
  } catch {
    // somebody else may have removed the folder meanwhile
    if unsafe rmdir(folder) != 0 && errno != ENOENT { throw error }
  }
}

/// Of a folder of a program's output that is left. Some of it may be gone, as by a removal that came no further.
private func readingAndRemoving(_ folder: String) -> String {
  let quoted = quotedForAShell(folder)
  return
    "what the program printed may still be in it: chmod -R u+rwx \(quoted) lets it be read there, and rm -rf \(quoted) after "
    + "that removes it; where that is refused too, rm -rf \(quoted) run as root does"
    + whereTheCommandsAreRun(folder)
}

private func makeScratch() throws(Refused) -> String {
  let temporary = FileManager.default.temporaryDirectory
  func refusal(_ systemsWords: String) -> Refused {
    Refused(
      "cannot make a folder for what the program prints in the temporary folder \(temporary.path): \(systemsWords): "
        + lookAtTheTemporaryFolder())
  }
  do {
    // by its path: the URL is refused where TMPDIR gives one that is not from the root and the system gives no path of this process's
    // folder
    try FileManager.default.createDirectory(
      atPath: temporary.path, withIntermediateDirectories: true)
  } catch { throw refusal(systemsWords(of: error, at: temporary.path)) }
  var template = Array(temporary.appending(path: "process-runner-XXXXXX").path.utf8CString)
  guard let made = unsafe mkdtemp(&template) else {
    throw refusal(unsafe String(cString: strerror(errno)))
  }
  return unsafe String(cString: made)
}

/// With the path that Foundation's error names, where that is another than the one it was asked for: a folder may be
/// refused for a file deep in it.
private func systemsWords(of error: any Error, at asked: String) -> String {
  guard let number = errorOfTheSystem(in: error) else { return "\(error)" }
  let named = (error as? CocoaError)?.filePath.flatMap { $0 == asked ? nil : " (\($0))" } ?? ""
  return unsafe String(cString: strerror(number)) + named
}

/// Its number, which Foundation's error holds. Nil where it holds none.
private func errorOfTheSystem(in error: any Error) -> Int32? {
  ((error as? CocoaError)?.underlying as? POSIXError)?.code.rawValue
}
