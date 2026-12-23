import Foundation

/// Why something was not done, in the words its reader acts on. A refusal of something that is wrong says what is wrong
/// and how it is mended, for whoever has to mend it, also where that is in the call. A refusal after a signal is of
/// nothing wrong, as this process was asked to end: it says what was not done, and no mend. Nor does one of a program that
/// ended by itself otherwise than with exit status 0, as the library cannot know what mends that: it gives the program's own
/// words, or names the files they went to, and says nothing of them where they went to this process's own errors, as they
/// stand above it there. Where the library cannot know what mends another thing, the refusal says that it is not known
/// here, and what to look at.
public struct Refused: Error, CustomStringConvertible, Sendable {
  public let description: String
  /// Where a program's end is the cause.
  public let end: End?
  /// Where the cause is that no folder of the PATH holds the program, for a caller that knows how it is installed there.
  /// Nil where there was no PATH to look on.
  public let notOnThePath: NotOnThePath?

  public struct NotOnThePath: Equatable, Sendable {
    public let program: String
    /// The PATH it was looked for on.
    public let path: String
  }

  public init(_ description: String) { self.init(description, end: nil) }

  public init(_ description: String, end: End?) {
    self.init(description, end: end, notOnThePath: nil)
  }

  init(_ description: String, end: End? = nil, notOnThePath: NotOnThePath?) {
    self.description = description
    self.end = end
    self.notOnThePath = notOnThePath
  }
}

/// How a program ended. A signal's number is never read as an exit status.
public enum End: Equatable, Sendable, CustomStringConvertible {
  case exited(Int32)
  case signaled(Int32)
  /// Run past its bound, and ended with every process it started, as far as the words on `Running` say.
  case stopped(after: Int)

  public var description: String {
    switch self {
    case .exited(let status): "exit status \(status)"
    case .signaled(let signal): "signal \(signal)"
    case .stopped(let seconds):
      "its stop past its bound of \(seconds) s, with its group: end what it waited for (a test that hangs, a lock "
        + "another process holds), or give it longer"
    }
  }

  /// For one whose bound is the argument of a call.
  var saidToTheCaller: String {
    if case .stopped = self { "\(self) (stoppingAfter:)" } else { "\(self)" }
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
