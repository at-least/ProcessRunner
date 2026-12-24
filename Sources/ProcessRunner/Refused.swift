import Foundation

/// Why something was not done, in the words its reader acts on. A refusal of something that is wrong says what is wrong
/// and how it is mended, for whoever has to mend it, also where that is in the call. A refusal after a signal is of
/// nothing wrong, as this process was asked to end: it says what was not done, and no mend but what gives a program longer that
/// was killed with its cleanup undone. Nor does one of a program
/// that ended by itself otherwise than with exit status 0, as the library cannot know what mends that: it gives the
/// program's own words, or names the files they went to, and says nothing of them where they went to this process's own
/// errors, as they stand above it there. Where the library cannot know what mends another thing, the refusal says that it is
/// not known here, and what to look at.
public struct Refused: Error, CustomStringConvertible, Sendable {
  public let description: String
  /// Where a program's end is the cause. Also the `.stopped` of `attempt` where what the program had printed by then could not be
  /// read, or its folder not be removed, as nothing else gives it then.
  public let end: End?
  /// What may still run of what was to be ended, whose words the description holds too. That of `end` where that is a
  /// `.stopped`; and beside a signal as the cause, or beside an `end` of the program's own, what was ended with it. So too
  /// where the cause is another and a program was ended: the output or the folder of `attempt` past its bound, or a start
  /// that left this process with a score that is not its own. And where this process took the program's end by another way: what
  /// that left was sent nothing.
  ///
  /// For a caller that knows of the signal already and says nothing of the refusal: it says this.
  public let mayStillRun: MayStillRun?
  /// Where the cause is that no folder of the PATH holds the program, for a caller that knows how it is installed there.
  /// Nil where there was no PATH to look on.
  public let notOnThePath: NotOnThePath?
  /// Where the cause is that the system's processes could not be read, as on Linux with no file left for this process to
  /// open, so that `Running.processes()` cannot name them: why, in words for a sentence of the caller's, as "no file was left
  /// to open", "/proc held no process", that a file of /proc did not say what is asked of a process or that more are there
  /// than this library has room for, or the system's own of another error. That a program was ended and what it had started
  /// could not be looked for is no refusal of its own: `mayStillRun` says it, by its `notKnown`.
  public let whyTheProcessesWereNotRead: String?

  public struct NotOnThePath: Equatable, Sendable {
    public let program: String
    /// The PATH it was looked for on.
    public let path: String
  }

  public init(_ description: String) { self.init(description, end: nil) }

  /// The description is to hold what `mayStillRun` says, as nothing puts it there.
  public init(_ description: String, end: End?, mayStillRun: MayStillRun? = nil) {
    self.init(description, end: end, mayStillRun: mayStillRun, notOnThePath: nil)
  }

  init(
    _ description: String, end: End? = nil, mayStillRun: MayStillRun? = nil,
    notOnThePath: NotOnThePath? = nil, whyTheProcessesWereNotRead: String? = nil
  ) {
    self.description = description
    self.end = end
    if case .stopped(let stop) = end, mayStillRun == nil {
      self.mayStillRun = stop.mayStillRun
    } else {
      self.mayStillRun = mayStillRun
    }
    self.notOnThePath = notOnThePath
    self.whyTheProcessesWereNotRead = whyTheProcessesWereNotRead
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
    "End programs that hold many files open, as it is the whole system that has none left, or raise its limit"
  default: nil
  }
}
