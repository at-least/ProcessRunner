import Foundation

/// Why something was not done, in the words its reader acts on. A refusal of something that is wrong says what is wrong
/// and how it is mended, for whoever has to mend it, also where that is in the call. Who runs a tool that is built on this library has no
/// call to change: a mend that names an argument or a call of the library stands behind what that one can do, and says "in the code of this
/// call", but where the cause is itself in the call. A refusal after a signal is of
/// nothing wrong, as this process was asked to end: it says what was not done, or that a program was killed with its cleanup
/// undone, and no mend. Nor does one of a program
/// that ended by itself otherwise than with exit status 0, as the library cannot know what mends that: it gives the
/// program's own words, or names the files they went to, and says nothing of them where they went to this process's own
/// errors, as they stand above it there. Of a SIGKILL it says that the call which throws did not send it, and what to look at for
/// who did. Where the library cannot know what mends another thing, the refusal says that it is
/// not known here, and what to look at.
public struct Refused: Error, CustomStringConvertible, Sendable {
  public private(set) var description: String
  /// Where a program's end is the cause: what `run` and `answer` throw for each end but exit status 0 has that end here, whatever
  /// else is wrong too. No refusal has it that is of a signal which asked this process to end, or of an end that this process took
  /// by another way, as by a wait for any child.
  ///
  /// `attempt`, `attemptInBytes` and `attemptInOneLog` throw for no end, but where they cannot give what the program printed: it is
  /// more than `outputUpTo:` allows, it was made shorter after the program's end, it could not be read, its folder could not be
  /// removed, or, of `attempt` alone, the output is no UTF-8. For each of these this is the `.stoppedByThisProcess` of a program that
  /// was ended, for its time or for what it printed, as nothing else gives it then; and nil where the program ended by itself, however
  /// it did: `endThatIsNotTheCause` has that end. What `answer` throws for one of these is so too where the program ended with exit
  /// status 0.
  /// So `.exited(0)` is never the end of what `run` or one of these four throws: it says that all went well, and what is wrong is
  /// another thing.
  ///
  /// The one exception to all of this is a start that is refused though its program ran, as this process could not be given back its
  /// score for the kernel's choice out of memory: what `Running(…)`, `run` and these four throw for that has the program's end,
  /// however it ended, `.exited(0)` too, unless this process took that by another way. `isOfAStartWhoseProgramRan` is true of that
  /// refusal, with an `end` or with none. No other refusal of a start has an `end`. See the start of `Running`.
  ///
  /// What `Running`'s `end()` throws, and the two calls beside it, may have it: that tells how the
  /// program had ended before the call, where something of what it left may still run.
  public let end: End?
  /// How the program had ended by itself where that is not why the call is refused: where `attempt`, `attemptInBytes`, `attemptInOneLog` or
  /// `answer` cannot give what it printed, as said at `end`. It is `.exited` or `.signaled`, `.exited(0)` too; of `answer` it is
  /// `.exited(0)` alone, as each other end is the cause there, which `end` has. For a caller that says how the program ended, or goes by it,
  /// though what it printed is not given.
  ///
  /// Of this and `end` one at the most is not nil. Both are nil where a signal asked this process to end, where this process took the
  /// program's end by another way, and where a start is refused, but in the one case said at `end`.
  public let endThatIsNotTheCause: End?
  /// What may still run of what was to be ended, whose words the description holds too, but in the refusal of a signal: that leaves
  /// out what mends that the processes could not be read, which `NotKnown.mend` has here. That of `end` where that is a
  /// `.stoppedByThisProcess`; and beside a signal as the cause, or beside an `end` of the program's own, what was ended with
  /// it. So too where the cause is another and a program was ended: the output or the folder of `attempt`, `attemptInBytes` or
  /// `attemptInOneLog` past its bound, or a start that left this process with a score that is not its own. And where this process took
  /// the program's end by another way: what that left is sent nothing any more.
  ///
  /// For a caller that knows of the signal already and says nothing of the refusal: it says this.
  public let mayStillRun: MayStillRun?
  /// Where the cause is that the program was found in no folder of the PATH, for a caller that knows how it is installed there. So it is
  /// nil where a folder holds it as a file that this process may not run: that wants the right to run, which the description says how to
  /// give, and "install it" would send its reader away from that. It is there where what hindered the look is a folder that this process
  /// may not enter or a link to nothing, which the description names. Nil too where there was no PATH to look on, and for a
  /// name that no file in a folder has: an empty one, "." or "..".
  public let notOnThePath: NotOnThePath?
  /// Where `attempt`, `attemptInBytes`, `attemptInOneLog` or `answer` leaves the folder that it made for what the program printed, that
  /// folder: its path from the root, as a call that opens files takes it, and not quoted for a shell, as it is in the commands of the
  /// description. It is left where the system did not read back what was printed, and where it cannot be removed, also where the
  /// call is refused for another cause as well, whose values stand beside this one.
  ///
  /// Where TMPDIR names the temporary folder by a path that is not from the root, and the system gives no path of the folder that this
  /// process runs in, as that is too long, it is not from the root either: this process reads it in that folder.
  ///
  /// So a caller whose own temporary folder holds this one, and is removed as the caller ends, knows by it what to keep. It is the caller's
  /// to remove from then on. Nil where no such folder is there: it was removed, by the call or by the program itself, or none was made.
  public private(set) var folderOfWhatWasPrinted: String?

  /// Why `Running.processes()` could not name the processes that its program runs as: of that call alone, and nil in the refusal of each
  /// other. It has the same words in it as a stop of the program at that moment has for the same cause, and is equal to that, so that who
  /// says both says the cause once. Of what was to be ended the cause is `mayStillRun?.notKnown`, which is nil here, as `processes()` ends
  /// nothing.
  public let whyItsProcessesCannotBeNamed: MayStillRun.NotKnown?
  /// Whether this is the one refusal of a start whose program ran: on Linux, where this process could not be given back its score for the
  /// kernel's choice out of memory, as said at the start of `Running`. The program may have done some of its work, or all of it. It is
  /// true whatever became of the program there: ended by this process, ended by itself before that, which `end` tells apart, or its end
  /// taken by another way, where `end` is nil. True too where `run`, `attempt`, `attemptInBytes`, `attemptInOneLog` or `answer` throws that
  /// refusal, also with the words of a folder that could not be removed behind it.
  ///
  /// False in each other refusal, and that says that nothing ran only of what a start by `Running(…)` throws. What a wait or another call of
  /// a `Running` throws is of a program that was started, and has false here; and what those five throw may be of one that was
  /// started or of one that was not, with false for both.
  ///
  /// For a caller that does its work again, or says that nothing was done, where a start is refused.
  public let isOfAStartWhoseProgramRan: Bool

  @available(
    *, unavailable,
    message:
      "read whyItsProcessesCannotBeNamed?.why of what Running.processes() throws, and mayStillRun?.notKnown?.why of each other refusal, which has the cause where a program was ended and what it had started could not be looked for"
  )
  public var whyTheProcessesWereNotRead: String? { fatalError("no call of it compiles") }

  public struct NotOnThePath: Equatable, Sendable {
    public let program: String
    /// The PATH it was looked for on.
    public let path: String

    /// By the bytes of both, as the system reads them: two spellings of one letter are two names.
    public static func == (one: Self, other: Self) -> Bool {
      one.program.bytesAre(other.program) && one.path.bytesAre(other.path)
    }
  }

  public init(_ description: String) { self.init(description, end: nil) }

  /// The description is to hold what `mayStillRun` says, as nothing puts it there.
  public init(_ description: String, end: End?, mayStillRun: MayStillRun? = nil) {
    self.init(description, end: end, mayStillRun: mayStillRun, notOnThePath: nil)
  }

  /// This refusal with other words in the place of its own, and with all else that it says: for a caller that knows more of the cause
  /// than this library, as which package holds a program that is on no PATH. A `Refused` that is made anew says "not found" by its
  /// words alone, and code further out takes it for another failure.
  ///
  /// The new description is to hold what `mayStillRun` says, as nothing puts it there.
  public func replacingDescription(with description: String) -> Refused {
    // a copy, so that a property added later is kept too
    var refused = self
    refused.description = description
    return refused
  }

  /// This refusal with all that it says, of a call that leaves the folder too. The description is to name it, as nothing puts it there.
  func leaving(theFolderOfWhatWasPrinted folder: String) -> Refused {
    // a copy, for the same reason
    var refused = self
    refused.folderOfWhatWasPrinted = folder
    return refused
  }

  init(
    _ description: String, end: End? = nil, endThatIsNotTheCause: End? = nil,
    mayStillRun: MayStillRun? = nil, notOnThePath: NotOnThePath? = nil,
    whyItsProcessesCannotBeNamed: MayStillRun.NotKnown? = nil,
    isOfAStartWhoseProgramRan: Bool = false
  ) {
    self.description = description
    self.end = end
    self.endThatIsNotTheCause = endThatIsNotTheCause
    if case .stoppedByThisProcess(let stop) = end, mayStillRun == nil {
      self.mayStillRun = stop.mayStillRun
    } else {
      self.mayStillRun = mayStillRun
    }
    self.notOnThePath = notOnThePath
    self.whyItsProcessesCannotBeNamed = whyItsProcessesCannotBeNamed
    self.isOfAStartWhoseProgramRan = isOfAStartWhoseProgramRan
  }
}

/// What to do where no file is left to open: a sentence without its full stop, as a refused start says after it that this is
/// to be done before that start. No other refusal says before what: who reads one in the output of a program makes no call.
/// Nil for an error of another cause.
func mendOfNoFileLeftToOpen(_ error: Int32) -> String? {
  switch error {
  case EMFILE:
    "Close files that this process holds open, or raise its limit of open files (ulimit -n)"
  case ENFILE:
    "End programs that hold many files open, as it is the whole system that has none left, or raise its limit (\(howTheLimitOfTheSystemIsRaised))"
  default: nil
  }
}

#if canImport(Darwin)
  private let howTheLimitOfTheSystemIsRaised =
    "sysctl kern.num_files kern.maxfiles shows how many are open and the limit, and sysctl kern.maxfiles=, with a larger number behind it, run as root, "
    + "raises the limit until the system starts anew; where sysctl does not start either, as no file is left for it, end a program first"
#else
  private let howTheLimitOfTheSystemIsRaised =
    "cat /proc/sys/fs/file-nr shows how many are open, how many of those are unused, and the limit, and sysctl "
    + "fs.file-max=, with a larger number behind it, raises the limit until the system starts anew: the second needs root, and so does the first while "
    + "no file is left, as root alone is given one then"
#endif
