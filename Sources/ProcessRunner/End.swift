import Foundation

/// How a program ended. A signal's number is never read as an exit status.
///
/// Its description says all that is to be said of it: whoever writes `"\(end)"` and nothing else has told what may still run too.
public enum End: Equatable, Sendable, CustomStringConvertible {
  case exited(Int32)
  case signaled(Int32)
  /// It was ended before it was done, together with what it had started, as far as `Stop.mayStillRun` and `Running.processes()` say.
  /// `case .stoppedByThisProcess:` alone leaves out what may still run: read `mayStillRun`, or print the end.
  case stoppedByThisProcess(Stop)

  public var description: String {
    switch self {
    case .exited(let status): "exit status \(status)"
    case .signaled(let signal): signalInWords(signal)
    case .stoppedByThisProcess(let stop): "\(stop)"
    }
  }

  /// The description where the program ended by itself, and of a stop `Stop.whatHappened`: how it was stopped and all that may still run,
  /// without the advice that names arguments of this library's calls.
  ///
  /// For a library or a tool that starts programs for its own callers: they have no `stoppingAfter:` or `endingWithin:` to give, and it
  /// puts behind this what they can do. It follows "ended with" too, and ends without a full stop. Of what `run` and `answer` throw for an
  /// end it is `refused.end?.whatHappened`.
  public var whatHappened: String {
    switch self {
    case .stoppedByThisProcess(let stop): stop.whatHappened
    case .exited, .signaled: description
    }
  }

  /// As each refusal says it, with what that says behind it. The words of a stop are several sentences: behind those stands
  /// `itsOwnSentence`, where there is one. Of a SIGKILL it says last where that may come from, which `description` leaves out: a
  /// `SignalReport` is given such an end of a program that this library itself has killed too.
  func followed(by more: String, or itsOwnSentence: String?) -> String {
    switch self {
    case .stoppedByThisProcess: "\(self)\(itsOwnSentence.map { ". \($0)" } ?? "")"
    case .signaled(SIGKILL): "\(self)\(more). \(whereASIGKILLMayComeFrom)"
    case .signaled, .exited: "\(self)\(more)"
    }
  }
}

/// Of the one call and the program itself, as this library may have sent others: `end()` kills what such a program left in its group;
/// the handler of a second signal kills the programs of the cleanup, whose end a wait on another thread may still see; and who started
/// this process may use this library too, and end all that it started.
private let whoSentTheSIGKILL =
  "This call did not send the SIGKILL that ended the program itself, and who did is not known here"

#if os(Linux)
  // the count is the whole system's, a container's too, and every user may read it, where most systems show the kernel's log to
  // root alone. It names no process, so one look that finds more than 0 tells nothing of this program
  private let whereASIGKILLMayComeFrom =
    whoSentTheSIGKILL
    + ". Where memory runs out the kernel sends one, and to what this library starts before most others, where the system let it raise "
    + "their score for that: grep oom_kill /proc/vmstat shows how many processes the kernel has killed so since the system started. 0 "
    + "says that it was not the kernel for want of memory, and a number that grows as the program is run again and ends so again that it "
    + "most likely was. That number says nothing of a service that ends programs before memory runs out, as systemd-oomd: journalctl -u "
    + "systemd-oomd run as root shows what that one ended. dmesg run as root shows the kernel's log, which names each process that the "
    + "kernel killed for want of memory"
#else
  // the first was seen, of a program whose code signature was broken; the second is known by the documentation alone
  private let whereASIGKILLMayComeFrom =
    whoSentTheSIGKILL
    + ". ls -t ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports shows the reports that the system writes, the newest of "
    + "each folder first, and those of the second folder to root and to administrators alone: one named by the program, "
    + "within a second or two of its end, where the system ended it, as for a code signature that is broken; and, by Apple's documentation, one named JetsamEvent where memory ran out"
#endif

extension End {
  // These are here for the compiler's words alone. A pattern on a case that is itself unavailable compiles, so none of them is a
  // case; and the compiler does not say the message where a pattern has something in brackets, as case .stopped(let seconds) or
  // case .stopped(_), but the type that it finds in the place of an End: so the name of that type says what to write. Of a "_" in a
  // switch it says that alone, whatever is declared here

  @available(
    *, unavailable, renamed: "stoppedByThisProcess",
    message:
      "it holds a Stop, and no number of seconds: read the bound by case .stoppedByThisProcess(let stop), as stop.after, which is nil where no bound ended the program; make one, as in a test, by .stoppedByThisProcess(Stop(after: .seconds(60), isKilled: false)), which equals no stop of a program that was killed, nor one of which something may still run"
  )
  public static var stopped: End { fatalError("no use of it compiles") }

  @available(*, unavailable, renamed: "stoppedByThisProcess")
  public static func stopped(_ seconds: Int) -> IsNowStoppedByThisProcessWhichHoldsAStop {
    fatalError("no call of it compiles")
  }

  @available(*, unavailable, renamed: "stoppedByThisProcess")
  public static func stopped(after seconds: Int) -> IsNowStoppedByThisProcessWhichHoldsAStop {
    fatalError("no call of it compiles")
  }

  @available(*, unavailable, message: "write End.stoppedByThisProcess, which holds a Stop")
  public enum IsNowStoppedByThisProcessWhichHoldsAStop: Sendable {}
}

/// How a program was ended before it was done. Made by a caller too: one that waits in turns writes the sum of its waits into
/// `after`, and a test of a caller's makes one.
public struct Stop: Equatable, Sendable, CustomStringConvertible {
  /// The bound that it ran past, counted from the wait that was given it. Nil where the caller ended the program and no bound did,
  /// as by `Running.end()`, and where it was ended for what it had printed.
  public var after: Duration?
  /// The bytes that its output or its errors were to have at the most, `outputUpTo:` of `attempt`, `attemptInBytes`, `attemptInOneLog`
  /// or `answer`, where it was ended as it had printed more. Nil where that did not end it.
  public var outputBoundPassed: Int?
  /// The program, or a process of its group, was killed, with its cleanup undone: what that was to remove or to end may be left.
  /// A process that the program started in a group of its own may be killed too where it does not end as it is asked, which this
  /// does not say. Where the processes cannot be read (`MayStillRun.NotKnown`), this is true also of a group in which every process
  /// had ended and one is not waited for yet, as `kill` finds such a group as it finds one that runs.
  public var isKilled: Bool
  /// What of it may still run. Nil where nothing may, but for what `Running.processes()` says that a look misses.
  public var mayStillRun: MayStillRun?

  public init(
    after: Duration?, isKilled: Bool, mayStillRun: MayStillRun? = nil,
    outputBoundPassed: Int? = nil
  ) {
    self.after = after
    self.isKilled = isKilled
    self.mayStillRun = mayStillRun
    self.outputBoundPassed = outputBoundPassed
  }

  /// It follows "ended with", and its first sentence is of that. It ends without a full stop, as each description here does.
  ///
  /// It is `whatHappened` with what to do about it: what to end, and which argument of this library's calls gives the program longer.
  /// So it is for whoever writes those calls.
  public var description: String {
    var advice: [String] = []
    if isKilled { advice.append(Self.whatGivesLongerToCleanUp) }
    if after != nil {
      advice.append(
        "End what it waited for (a test that hangs, a lock another process holds), or give stoppingAfter: a longer time"
      )
    }
    return inWords(withTheAdvice: advice)
  }

  /// The bound that it ran past or that its caller ended it, whether it was killed, and all that `mayStillRun` says, with what that one
  /// advises. Of `description` this alone is left out: the advice to end what the program waited for, and which arguments of this
  /// library's calls give it longer. `End.whatHappened` gives this of an end, and says for whom it is.
  public var whatHappened: String { inWords(withTheAdvice: []) }

  /// What may still run stands last, behind the advice.
  private func inWords(withTheAdvice advice: [String]) -> String {
    let bounds = [after?.inWords, outputBoundPassed.map { "\($0) bytes" }].compactMap(\.self)
    let by =
      bounds.isEmpty
      ? "its stop by its caller" : "its stop past its bound of \(bounds.joined(separator: " and "))"
    let isLeftToAnotherUser =
      mayStillRun?.groups.contains { $0.number == mayStillRun?.program && $0.isOfAnotherUser }
      == true
    let how =
      if isKilled {
        Self.saidOfTheKill(of: "it")
      } else if isLeftToAnotherUser {
        "it was to end, and was not killed, as what is left of it runs as another user"
      } else {
        "it was asked to end, and neither it nor its group was killed (what it had started in groups of its own may have been)"
      }
    let still = mayStillRun.map { ["\($0)"] } ?? []
    return (["\(by): \(how)"] + advice + still).joined(separator: ". ")
  }
}

extension Stop {
  /// For a reader who writes the program's start, as whoever writes the call that ends it does.
  static func saidOfTheKillWithTheAdvice(of program: String) -> String {
    "\(saidOfTheKill(of: program)). \(whatGivesLongerToCleanUp)"
  }

  /// Wherever it is known that a program was killed. With no advice, as its reader may be one who writes no start of it.
  static func saidOfTheKill(of program: String) -> String {
    "\(program), or a process of its group, was killed with its cleanup undone, so what that was to remove or to end may be left"
  }

  fileprivate static let whatGivesLongerToCleanUp =
    "What gives a program longer to clean up once it is asked to end is endingWithin: at its start by Running"
}

/// What a program had started, or the program itself, that may still run though it was to be ended. It is known to be there, by the
/// numbers of its groups, or it is not known, or both: another group may be there than those found. Or it is sent nothing any more,
/// as the program's number may be another's.
public struct MayStillRun: Equatable, Sendable, CustomStringConvertible {
  /// A process group that was still there, with a process in it that runs, when the time to be over once it was killed was up.
  public struct Group: Equatable, Sendable {
    public var number: Int32
    /// Why it is there, where the system says that: what is left of it runs as another user, whose processes this one may not
    /// signal (EPERM).
    public var isOfAnotherUser: Bool

    public init(number: Int32, isOfAnotherUser: Bool = false) {
      self.number = number
      self.isOfAnotherUser = isOfAnotherUser
    }
  }

  /// That the system's processes could not be read, so that it is not known what still runs. On Linux they are files, and this process
  /// may have none left to open, or no /proc of the kernel's; on either system more may run than this library has room for.
  ///
  /// What a program started in groups of its own is then not found: it is sent nothing and runs on. The program itself and its group
  /// are ended as ever. Each call that ends a program and gives its `End` says so by `Stop.mayStillRun`, also where it was
  /// `Running.askToEnd()` that could not read them, and what a wait throws for a signal says so too. Of a program that had ended by
  /// itself, `Running.end()` tells when it is thrown. Letting go of a program and `Running.askToEnd()` say nothing of it.
  public struct NotKnown: Equatable, Sendable {
    /// Why they could not be read, in words for a sentence, as "no file was left to open".
    public var why: String
    /// When they could not be read. They may be read by now where that was before the call that ended the program, and what a look
    /// would have found then is not found any more.
    public var when: When
    /// What mends it, in sentences whose last has no full stop. Nil where nothing is to be mended by now, as where it was as a
    /// signal came.
    public var mend: String?

    public enum When: Equatable, Sendable {
      /// As the program was ended, by the call that says it.
      case atThisCall
      /// As `Running.askToEnd()` asked the program, which may have ended at that what links to it what it had started.
      case asItWasAskedToEnd
      /// As the first signal came, by its handler, and not at a call of this process.
      case asTheSignalCame

      fileprivate var inWords: String {
        switch self {
        case .atThisCall: ""
        case .asItWasAskedToEnd: " as the program was asked to end"
        case .asTheSignalCame: " as the signal came"
        }
      }
    }

    public init(why: String, when: When = .atThisCall, mend: String? = nil) {
      self.why = why
      self.when = when
      self.mend = mend
    }
  }

  /// The program's own number, by which what it left is looked for: that of its group. Nil where this is of each program of the
  /// work's, as in the refusal of a start after a signal.
  public var program: Int32?
  /// Those known to be there. The program's own group has the program's number.
  public var groups: [Group]
  /// Where the processes could not be read. Nil where `groups` holds all that is there, but where `isEndTakenElsewhere`.
  public var notKnown: NotKnown?
  /// This process took the program's end by another way than this library, as by a wait for any child, so that its number
  /// may be another's: from then on nothing is sent to what it left, in its group and in groups of its own, which may have
  /// been asked to end before, and none of that is in `groups`.
  public var isEndTakenElsewhere: Bool

  public init(
    program: Int32?, groups: [Group] = [], notKnown: NotKnown? = nil,
    isEndTakenElsewhere: Bool = false
  ) {
    self.program = program
    self.groups = groups
    self.notKnown = notKnown
    self.isEndTakenElsewhere = isEndTakenElsewhere
  }

  /// What may still run, how it is looked for, and what to do, in one whole sentence; and behind it, where the processes
  /// could not be read, what mends that, by `NotKnown.mend`. It ends without a full stop.
  public var description: String {
    notKnown?.mend.map { "\(withoutTheMend). \($0)" } ?? withoutTheMend
  }

  /// For the refusal of a signal, which says no mend, as `Refused` tells.
  var withoutTheMend: String {
    let own = groups.filter { !$0.isOfAnotherUser }.map(\.number)
    let others = groups.filter(\.isOfAnotherUser).map(\.number)
    var said: [String] = []
    if !own.isEmpty {
      let (them, were) = own.count == 1 ? ("it", "was") : ("them", "were")
      said.append(
        "\(Self.named(own)) \(were) still there \(timeToBeOverOnceKilled.inWords) after the SIGKILL: look at \(them) with ps -eo pgid,pid,ppid,stat,user,args | "
          + "awk '\(own.map { "$1 == \($0)" }.joined(separator: " || "))', where one whose stat begins with D (U on macOS) waits for "
          + "the system, as for a disk or a folder of the network, and is over once that answers")
    }
    if !others.isEmpty {
      said.append(
        "\(Self.named(others)) \(others.count == 1 ? "runs" : "run") as another user, so that this process may not end "
          + "\(others.count == 1 ? "it" : "them"): run kill -s TERM -- \(others.map { "-\($0)" }.joined(separator: " ")) as that user or "
          + "as root")
    }
    if isEndTakenElsewhere {
      let itself = program.map { "the program \($0)" } ?? "a program"
      let byItsGroup =
        program.map { "by the pgid \($0) where that is not another's and else " } ?? ""
      said.append(
        "what \(itself) left, in its group and in groups of its own, may still run and is sent nothing any more, as this process "
          + "took the end of the program by another way and its number may be another's by now: look for it with ps -eo pid,ppid,pgid,args, "
          + "\(byItsGroup)by its words, and end what you know to be the program's")
    }
    if let notKnown {
      let looked =
        "as the system's processes could not be read\(notKnown.when.inWords) (\(notKnown.why)): look for it with ps -eo "
        + "pid,ppid,pgid,args"
      said.append(
        program.map {
          "what the program \($0) had started may still run, which is not known, \(looked), by the pgid \($0) where it stayed in the "
            + "program's group and else by its words, and end what you know to be the program's"
        }
          ?? "what the programs had started in groups of their own may still run, which is not known, \(looked), by its words, and "
          + "end what you know to be theirs"
      )
    }
    if said.isEmpty {
      return "Nothing of the program\(program.map { " \($0)" } ?? "") is known to run still"
    }
    let sentence = said.joined(separator: "; and ")
    return sentence.prefix(1).uppercased() + sentence.dropFirst()
  }

  private static func named(_ groups: [Int32]) -> String {
    "the process \(groups.count == 1 ? "group" : "groups") \(groups.map { "\($0)" }.joined(separator: ", "))"
  }
}
