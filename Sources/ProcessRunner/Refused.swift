import Foundation

/// Why something was not done, in the words its reader acts on. A refusal of something that is wrong says what is wrong
/// and how it is mended, for whoever has to mend it, also where that is in the call. A refusal after a signal is of
/// nothing wrong, as this process was asked to end: it says what was not done, and no mend. Nor does one of a program
/// that ended by itself otherwise than with exit status 0, as the library cannot know what mends that: it gives the
/// program's own words, or names the files they went to, and says nothing of them where they went to this process's own
/// errors, as they stand above it there. Nor does one of a program that was stopped as it was given no time, as its
/// caller was done with it, but for what kept the library from reading the processes. Where the library cannot know what
/// mends another thing, the refusal says that it is not known here, and what to look at.
public struct Refused: Error, CustomStringConvertible, Sendable {
  public let description: String
  /// Where a program's end is the cause.
  public let end: End?
  /// Where the cause is that no folder of the PATH holds the program, for a caller that knows how it is installed there.
  /// Nil where there was no PATH to look on.
  public let notOnThePath: NotOnThePath?
  /// Where the cause is that the system's processes could not be read, as on Linux with no file left for this process to
  /// open: why, in words for a sentence of the caller's, as "no file was left to open", "/proc held no process", that a file
  /// of /proc did not say what is asked of a process or that more are there than this library has room for, or the system's
  /// own of another error. " as the signal came" stands after them where the handler of a signal could not read them and this
  /// process can by now, which `Running.killAlone()` alone gives. Where they cannot be read now either, it gives the words
  /// without that. What may still run, how to look for it and, but where " as the signal came" stands, what mends the cause
  /// are in the description alone.
  ///
  /// For a caller that knows better than this library what follows for its program, as one whose program takes with it all
  /// that it started, or that has said the same cause just before. `Running.processes()`, `Running.killAlone()`,
  /// `Running.endAfterWhatItStarted()` and a wait past its bound set it, and so do `run`, `attempt` and `answer` past
  /// theirs. The refusal of a wait, and so that of `run`, `attempt` and `answer`, gives `.stopped` as `end` beside it: the
  /// program was ended before it was done, whatever this value says. Where `attempt` or `answer` could not remove its
  /// folder either, the description alone says so.
  ///
  /// Nil in the refusal of a signal, also in one that says what may still run: its cause is the signal, and a caller that
  /// goes on where this value is there must not go on after that. That this value is there does not mean that no signal
  /// came: `Running.processes()` and `Running.killAlone()` throw for no signal, nor does any call for a program of the
  /// cleanup's, so each gives it after one too, and most often without " as the signal came". Ask `isInterrupted` whether
  /// one came.
  public let whyTheProcessesWereNotRead: String?

  public struct NotOnThePath: Equatable, Sendable {
    public let program: String
    /// The PATH it was looked for on.
    public let path: String
  }

  public init(_ description: String) { self.init(description, end: nil) }

  public init(_ description: String, end: End?) {
    self.init(description, end: end, notOnThePath: nil)
  }

  init(
    _ description: String, end: End? = nil, notOnThePath: NotOnThePath?,
    whyTheProcessesWereNotRead: String? = nil
  ) {
    self.description = description
    self.end = end
    self.notOnThePath = notOnThePath
    self.whyTheProcessesWereNotRead = whyTheProcessesWereNotRead
  }
}

/// How a program ended. A signal's number is never read as an exit status.
public enum End: Equatable, Sendable, CustomStringConvertible {
  case exited(Int32)
  case signaled(Int32)
  /// Run past the bound of a wait, counted from that call, and ended with every process it started, as far as the words on
  /// `Running` say.
  case stopped(after: Duration)

  public var description: String {
    switch self {
    case .exited(let status): "exit status \(status)"
    case .signaled(let signal): "signal \(signal)"
    // who gives no time is done with the program: nothing hung, and there is nothing to mend
    case .stopped(after: .zero): "its stop at once, with its group, as it was given 0 s"
    case .stopped(let bound):
      "its stop past its bound of \(bound.inWords), with its group: end what it waited for (a test that hangs, a lock "
        + "another process holds), or give it longer"
    }
  }

  /// For one whose bound is the argument of a call: it names that argument where the mend is to give it longer.
  var saidToTheCaller: String {
    switch self {
    case .exited, .signaled, .stopped(after: .zero): "\(self)"
    case .stopped: "\(self) (stoppingAfter:)"
    }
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
