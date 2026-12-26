import Foundation
public import ProcessRunner

/// What the test program, `signalled-program`, does in a process of its own, by the word that it is started with: each place
/// starts programs, most of them as a signal comes, prints what the library says of them, and then cleans up.
///
/// The compiler holds the two sides together. The tests start the program by a value of this alone, and the program goes by a
/// switch over it with no `default`, so a case that is added, or whose words change, does not compile until both have it. The
/// way there and back is the compiler's own too: a value is one word, in JSON, by the `Codable` that it writes for an enum.
///
/// `file` is the path of a file that the programs of the place write. It may be read in the folder that the place runs in.
/// Beside it stand files whose names begin with its own, as `<file>.ready`, which a program makes once it takes its signals,
/// and `<file>.may-end`, which lets one end.
public enum Place: Codable, Sendable {
  // MARK: a signal comes

  case inAWait(file: String)
  case withNoReport(file: String)
  case inTheWaitOfRun
  /// The script is in perl, and has the file as its first word.
  case attemptsOneThatSendsTheSignal(file: String, script: String)
  case looksForAProgramAndWaitsWithNoBoundAfterTheSignal
  /// After the one that every place gives before it starts anything.
  case givesASecondReport(signal: SignalToEnd)
  case beforeAWait(file: String)
  case beforeAWaitWithNoBound(file: String)
  case beforeAWaitForOneThatIgnoresTheSignal(file: String, signal: SignalToEnd)
  case beforeAWaitForOneThatWritesItsSignals(file: String, signal: SignalToEnd)
  /// A SIGHUP follows the first signal.
  case beforeAWaitAsTheTerminalIsClosed(file: String, first: SignalToEnd)
  case ignored(file: String)
  case ignoredInAWaitOfNoTime(file: String)
  case group(file: String)
  case otherGroup(file: String)
  case otherGroupOfOneThatEndsAtOnce(file: String)
  /// What the program starts in a group of its own writes the signals that it is sent to the file. The program ends at each of them, and
  /// is ended by the call once the signal has come, where there is one.
  case otherGroupThatWritesItsSignals(
    file: String, signal: SignalToEnd?, isOfTheCleanup: Bool, by: EndOfOneThatStartedAGroup)
  case startsInTheEndedOfItsReport(file: String)
  case startsInTheEndedOfItsReportAsCleanup(file: String)
  case endsOneAfterWhatItStartedAsASignalComes(file: String, when: LookOfAnEnd)
  case letGoAfterTheSignal(file: String)
  case askedToEndBeforeTheSignal(file: String)
  case askedToEndAfterTheSignal(file: String)
  case askedHowItEndedAfterTheSignal(file: String)
  case askedHowItEndedAsTheSignalComes
  case askedHowOneThatHadEndedDidAfterTheSignal
  case asOneLetGoOfEnds(file: String)
  case asOnePastItsTimeEnds(file: String)
  case asOneEndsAfterWhatItStarted(file: String)
  /// The program is asked only once these seconds are over, and has as many to end then.
  case asOneIsAskedAfterWhatItStarted(file: String, secondsToEnd: Int)
  case endsAsTheSignalComes
  case betweenPrograms
  case twice(file: String, first: SignalToEnd, second: SignalToEnd)
  /// `writingItsFolder` is in perl, as the script of `cannotReadBackWhatItsProgramPrinted`: it writes the path of the folder to
  /// `file`. What the program starts in a group of its own writes its number to `<file>.pid`.
  case twiceAsATextIsPrinted(file: String, call: CallThatGivesText, writingItsFolder: String)
  case aSecondSignalComesAsWhatOneLeftIsEnded(file: String)
  case aSignalComesAsWhatAKilledOneLeftIsEnded(file: String)
  /// The program is ended by `end()`, and what it started in a group of its own is asked after it. That one has the signal raised then,
  /// and ends while `came` runs.
  case aSignalComesAsTheOtherGroupOfOneThatIsEndedEnds(file: String)
  /// The program is ended by `end()`, has a SIGHUP raised as it is asked by that, and ends while `came` runs. That returns only once what
  /// the program started in a group of its own, which writes the signals that it is sent to the file, has written one.
  case aSignalComesAsOneThatStartedAGroupIsEnded(file: String)
  /// For `endsOneAfterWhatItStartedAsASignalComes`, whose program this is.
  case runsOneThatWritesItsSignals(file: String)
  #if os(Linux)
    case endsOneThatLeftAnEndedProcessInItsGroup(file: String)
  #endif

  // MARK: a start as a signal comes, or after one

  /// The first two make `<file>.input` and `<file>.output` alone.
  case duringAStart(file: String, signal: SignalToEnd)
  case duringAStartOfTheCleanup(file: String, signal: SignalToEnd)
  case refusedAsTheSignalComes(file: String)
  case runningRefusedAfterASignal(file: String)
  case runRefusedAfterASignal(file: String)
  case attemptRefusedAfterASignal(file: String)
  case answerRefusedAfterASignal(file: String)
  case manyWordsRefusedAfterASignal
  case noSuchProgramAfterASignal
  #if os(Linux)
    /// Nothing can be made in the temporary folder that TMPDIR names then. On Linux alone, as Foundation gives a Mac's user one folder
    /// whatever TMPDIR says.
    case printsAfterASignalWithNoTemporaryFolder(call: CallThatGivesText, isOfTheCleanup: Bool)
  #endif

  // MARK: programs of the cleanup's

  case runningInTheCleanup(file: String)
  case runInTheCleanup(file: String)
  case attemptInTheCleanup(file: String)
  case attemptInBytesInTheCleanup(file: String)
  case attemptInOneLogInTheCleanup(file: String)
  case answerInTheCleanup(file: String)
  case readmesCleanup(folder: String)
  case askedHowTheCleanupsProgramEnded(file: String)
  case letGoInTheCleanup(file: String)
  case cleanupAsTheSignalComes(file: String)
  case cleanupLeavesAProgram(file: String)
  case oneOfEachKindRunsAsTheSignalComes(file: String, signal: SignalToEnd, look: LookAtTheCleanups)
  case endsTheCleanupsProgramThatRanAsTheSignalCame(
    file: String, signal: SignalToEnd, by: EndOfTheCleanups)
  case endsTheCleanupsProgramAfterWhatItStarted(file: String)
  case theCleanupsProgramEndsByItselfAndLeavesAnotherGroup(file: String)
  case theWorksProgramRunsWhereOneOfTheCleanupsDid(file: String)
  case twiceAsTheCleanupsProgramRuns(file: String, first: SignalToEnd, second: SignalToEnd)

  // MARK: signals that are ignored

  /// The signal is to be ignored as the process begins.
  case ignoredFromTheStart(file: String, signal: SignalToEnd)
  /// SIGCHLD is to be ignored as the process begins.
  case startedWithSIGCHLDIgnored
  case ignoredByItself(signal: SignalWhoseDefaultLeavesNoCore)
  case raisesASignalItIgnoredItself(signal: SignalToEnd)
  case readerGone
  case readerGoneInTheCleanup(file: String)
  case readerGoneWhereItsSignalWasIgnoredBeforeHandleSignals(file: String)
  case readerGoneWhereItsSignalWasIgnoredBeforeTheFirstStart(file: String)
  case readerGoneWhereItsSignalWasIgnoredAfterTheFirstStart(file: String)

  // MARK: an end that something else of the process takes

  case waitedForElsewhere
  case waitedForElsewhereAndEndedAfterWhatItStarted
  case waitedForElsewhereAndKilledFirst
  case aSignalComesAfterOneWasWaitedForElsewhere(file: String)
  case twoSignalsComeAfterOneWasWaitedForElsewhere(file: String)
  #if os(Linux)
    case waitedForElsewhereAsItIsKilledFirst
  #endif
  /// The place ignores SIGCHLD from before the call on, so that the system takes the end of each child as that ends, and leaves none for
  /// the library. The program ends as the call asks or kills it, or, for `endWhatItStartedThenItself`, once what it started was asked. It leaves two that run on, one in its group, whose number is
  /// in `<file>.in-its-group`, and one in a group of its own, in `<file>.in-another`. The first ignores each signal that asks, and the
  /// other so for `endWhatItStartedThenItself` alone.
  case waitedForElsewhereOnceTheCallHasSentASignal(file: String, call: CallWhoseProgramsEndIsTaken)
  /// The program ignores what asks it to end, and `end()` is called, after a signal or with none.
  case waitedForElsewhereOnceItIsKilledForItsTime(file: String, isAfterASignal: Bool)

  // MARK: another start holds meanwhile

  /// Each makes `<file>.input` and `<file>.output` alone.
  case endedAfterWhatItStartedDuringAnotherStart(file: String)
  case askedToEndDuringAnotherStart(file: String)
  case letGoDuringAnotherStart(file: String)

  // MARK: no file is left to open, or few

  case noFileLeftToOpen
  case killedFirstAfterASignalWithNoFileLeftToOpen
  case refusedAfterASignalWithStillNoFileLeftToOpen(call: CallThatThrowsForNoSignal)
  case refusedAsTheSignalComesWithNoFileLeftToOpen(file: String)
  case asksAsTheSignalComesWithNoFileLeftToOpen
  case printsAfterASignalWithNoFileLeftToOpen(call: CallThatGivesText)
  case printsWithFewFilesLeftToOpen(file: String, call: CallThatGivesText, left: Int)
  #if os(Linux)
    case noFileLeftToOpenAfterTheSignal
    case endsOneWithNoFileLeftToOpen(file: String, call: CallThatEndsPastABoundOrAtOnce)
    case endsOneAfterWhatItStartedWithNoFileLeftToOpen(file: String, when: FirstLookWithNoFile)
    case endsOneAfterWhatItStartedUntilNoFileIsLeftToOpen(file: String)
    case endsOneThatHadEndedWithNoFileLeftToOpen(
      call: CallThatEndsOneThatHadEnded, how: HowItHadEnded)
    case asksOneToEndWithNoFileLeftToOpen
    /// The place took the end of each of its two programs before: it asks the one and then how that ended, and ends the other.
    case asksAndEndsThoseWaitedForElsewhereWithNoFileLeftToOpen
    case asksOneWithNoFileLeftToOpenAndEndsItOnceThereIs(file: String)
    case asksOneAgainOnceFilesCanBeOpened(file: String)
    case attemptsTwoAtOnceWithFewFilesLeftToOpen(file: String)
    /// It makes `<file>.input` and `<file>.output` alone.
    case startsOneAsAnotherThreadTakesTheLastFiles(file: String)
  #endif

  // MARK: ends that need more of the system

  case endsOneAfterAChildThatItDoesNotWaitFor(file: String)
  #if os(Linux)
    /// The program has the seconds to end once it is asked, and what it started in another group as many after that.
    case endsOneOfWhichAProcessCannotBeEnded(
      file: String, which: ProcessThatCannotBeEnded, secondsToEnd: Int)
    /// By `endWhatItStartedThenItself()`. What the program started leads a group of its own, whose number is in the file, and starts another
    /// process in that once the first look was made, which writes its number to `<file>.later`. That one alone cannot be ended, and the
    /// program ends by itself, with exit status 4, once what it started has.
    case endsOneWhoseLaterProcessCannotBeEnded(file: String)
    /// It starts `goesOnPastAKilledProgramThatIsNotOver`, whose program it holds.
    case holdsBackTheEndOfTheProgramOfAnotherPlace(file: String, call: EndOfOneHeldBack)
    case goesOnPastAKilledProgramThatIsNotOver(file: String, call: EndOfOneHeldBack)
    /// What the program does first in perl, as `setpgrp(0, 0)`, or nothing.
    case letsGoOfOneThatLeavesWhatNobodyWaitsFor(file: String, first: String)
    /// `newRoot` is an empty folder, where no /proc is. With none an empty /proc is mounted, and the process is to have the
    /// right to that.
    case endsOneWhereProcHoldsNoProcess(newRoot: String?)
    /// Process 1 of its /proc is to be one that this process may read nothing of.
    case looksAtTheProcessesBesideOneThatItMayNotRead
    /// It writes its own number to the file, once its main thread has ended.
    case runsOnAsItsMainThreadHasEnded(file: String)
  #endif

  // MARK: files, folders and what a program printed

  case anotherThreadHoldsAStream
  case itsErrorsAreBuffered
  case writesIntoTheOutputsOfThisProcess
  /// Of its output, of its errors, and of both.
  case writesIntoDevNull
  /// Into `<file>.output` and `<file>.errors` alone.
  case writesIntoFilesAndEndsWithAnotherStatusThan0(file: String)
  /// Its folder is the one that it runs in.
  case namesFilesInItsOwnFolderForAProgramInAnother
  case startsOneInTheFolderItRunsInByItsPath
  case namesAPathThatIsReadInTheFolderItRunsIn(of: PathReadInItsFolder)
  case startsAScriptOfNoInterpreterWhoseFirstPipeHasNoOtherEndLeft(file: String, first: FirstPipe)
  /// Of `<file>.input`, `<file>.output` and `<file>.errors`.
  case saysWhoLocks(file: String)
  /// Its lines are of `byte`.
  case saysItsPeakOfMemory(
    call: CallThatGivesText, mebibytesOfOutput: Int, mebibytesOfErrors: Int, status: Int,
    byte: UInt8)
  case answersWithALetterOfManyMarks
  case readsAPathOfALetterOfManyMarks
  case givesWhatOnePrintedPastItsBoundThatHasEnded(call: CallThatGivesText, status: Int)
  /// `script` is in perl: it writes the path of the folder that its program prints into to the file of its first word, which
  /// is `<file>.folder`. The program may remove that folder with what it printed, as the last that it does.
  case cannotReadBackWhatItsProgramPrinted(
    file: String, call: CallThatGivesText, status: Int, script: String, printsInto: FileOfAText,
    descriptor: DescriptorThatIsNotRead, removesItsFolder: Bool)
  #if os(Linux)
    case givesATextThatIsMadeShorterAsItIsRead(file: String, call: CallThatGivesText)
    /// With a file it starts that, a script of no interpreter, whose output goes to `<file>.output`.
    case startsOneWhoseErrorsGoToTheOutputAsThatOfThisProcessIsClosed(file: String?)
    /// The program prints its score, and what it starts prints its own. Where it `cannotBeWritten` the score can be read and not written
    /// from the time that the start opens the program's files.
    case startsOneWithAScoreOfItsOwn(file: String, score: Int, cannotBeWritten: Bool)
    case startsOneWhoseScoreCannotBeWrittenBack(file: String, program: ProgramOfAScore)
    /// The script is in perl, has the file as its first word, and ends by itself before the start finds that.
    case attemptsOneWhoseScoreCannotBeWrittenBack(file: String, script: String)
  #endif

  // MARK: variables

  case startsEnvWithItsOwnVariables
  case startsEnvWithItsOwnVariablesAfterAChange(ChangeOfItsVariables)
  case changesAVariableNamedByOneLetter

  /// The signals that the place raises or has its program send, and that the library is to take. The test program refuses to begin
  /// where one of them was ignored as it began. With no `default`, so that a case that is added says it too; and one that a
  /// place raises, or that comes to it, and that is missing here fails each test of the place. Nothing says it of four places:
  /// `withNoReport`, which gives no report; `ignoredByItself`, whose program sends the signal to itself;
  /// `runsOneThatWritesItsSignals`, whose output goes to /dev/null; and `holdsBackTheEndOfTheProgramOfAnotherPlace`, as the signal
  /// comes to the other place. The test of an ignored signal names that of each of the first two by hand.
  public var signalsItNeeds: [SignalToEnd] {
    switch self {
    case .inAWait, .withNoReport, .inTheWaitOfRun, .attemptsOneThatSendsTheSignal,
      .looksForAProgramAndWaitsWithNoBoundAfterTheSignal, .beforeAWait, .beforeAWaitWithNoBound,
      .ignored, .ignoredInAWaitOfNoTime, .group, .otherGroup, .otherGroupOfOneThatEndsAtOnce,
      .startsInTheEndedOfItsReport, .startsInTheEndedOfItsReportAsCleanup,
      .endsOneAfterWhatItStartedAsASignalComes, .letGoAfterTheSignal, .askedToEndBeforeTheSignal,
      .askedToEndAfterTheSignal, .askedHowItEndedAfterTheSignal, .askedHowItEndedAsTheSignalComes,
      .askedHowOneThatHadEndedDidAfterTheSignal, .asOneLetGoOfEnds, .asOnePastItsTimeEnds,
      .asOneEndsAfterWhatItStarted, .asOneIsAskedAfterWhatItStarted, .endsAsTheSignalComes,
      .twiceAsATextIsPrinted,
      .aSecondSignalComesAsWhatOneLeftIsEnded, .aSignalComesAsWhatAKilledOneLeftIsEnded,
      .aSignalComesAsTheOtherGroupOfOneThatIsEndedEnds,
      .refusedAsTheSignalComes, .letGoInTheCleanup, .cleanupAsTheSignalComes,
      .endsTheCleanupsProgramAfterWhatItStarted,
      .theCleanupsProgramEndsByItselfAndLeavesAnotherGroup,
      .theWorksProgramRunsWhereOneOfTheCleanupsDid, .waitedForElsewhere,
      .waitedForElsewhereAndEndedAfterWhatItStarted, .waitedForElsewhereAndKilledFirst,
      .aSignalComesAfterOneWasWaitedForElsewhere, .twoSignalsComeAfterOneWasWaitedForElsewhere,
      .noFileLeftToOpen, .killedFirstAfterASignalWithNoFileLeftToOpen,
      .refusedAfterASignalWithStillNoFileLeftToOpen, .refusedAsTheSignalComesWithNoFileLeftToOpen,
      .asksAsTheSignalComesWithNoFileLeftToOpen, .printsAfterASignalWithNoFileLeftToOpen:
      return [.int]
    case .betweenPrograms, .runningRefusedAfterASignal, .runRefusedAfterASignal,
      .attemptRefusedAfterASignal, .answerRefusedAfterASignal, .manyWordsRefusedAfterASignal,
      .noSuchProgramAfterASignal, .runningInTheCleanup, .runInTheCleanup, .attemptInTheCleanup,
      .attemptInBytesInTheCleanup, .attemptInOneLogInTheCleanup, .answerInTheCleanup,
      .readmesCleanup,
      .askedHowTheCleanupsProgramEnded,
      .cleanupLeavesAProgram:
      return [.term]
    // by the place that starts it: that sends it the one, and the library the other
    case .runsOneThatWritesItsSignals: return [.int, .term]
    case .givesASecondReport(let signal), .beforeAWaitForOneThatIgnoresTheSignal(_, let signal),
      .beforeAWaitForOneThatWritesItsSignals(_, let signal), .duringAStart(_, let signal),
      .duringAStartOfTheCleanup(_, let signal),
      .oneOfEachKindRunsAsTheSignalComes(_, let signal, _),
      .endsTheCleanupsProgramThatRanAsTheSignalCame(_, let signal, _),
      // it ignores that itself then, so what it does is seen only where nobody did before
      .raisesASignalItIgnoredItself(let signal):
      return [signal]
    case .otherGroupThatWritesItsSignals(_, let signal, _, _): return signal.map { [$0] } ?? []
    case .aSignalComesAsOneThatStartedAGroupIsEnded: return [.hup]
    case .waitedForElsewhereOnceTheCallHasSentASignal(_, let call):
      switch call {
      case .waitAsASignalComes, .killThenEndWhatItStartedAfterASignal: return [.int]
      case .end, .waitPastItsBound, .killThenEndWhatItStarted, .endWhatItStartedThenItself, .letGo:
        return []
      }
    case .waitedForElsewhereOnceItIsKilledForItsTime(_, let isAfterASignal):
      return isAfterASignal ? [.int] : []
    case .beforeAWaitAsTheTerminalIsClosed(_, let first): return [first, .hup]
    case .twice(_, let first, let second), .twiceAsTheCleanupsProgramRuns(_, let first, let second):
      return [first, second]
    case .readerGone, .readerGoneInTheCleanup: return [.term, .pipe]
    case .readerGoneWhereItsSignalWasIgnoredBeforeHandleSignals,
      .readerGoneWhereItsSignalWasIgnoredBeforeTheFirstStart,
      .readerGoneWhereItsSignalWasIgnoredAfterTheFirstStart:
      return [.pipe]
    // its program sends it to itself, and would go on
    case .ignoredByItself(let signal): return signal == .pipe ? [.pipe] : []
    // it is to be ignored
    case .ignoredFromTheStart: return []
    case .startedWithSIGCHLDIgnored, .endedAfterWhatItStartedDuringAnotherStart,
      .askedToEndDuringAnotherStart, .letGoDuringAnotherStart, .printsWithFewFilesLeftToOpen,
      .endsOneAfterAChildThatItDoesNotWaitFor, .anotherThreadHoldsAStream, .itsErrorsAreBuffered,
      .writesIntoTheOutputsOfThisProcess, .writesIntoDevNull,
      .writesIntoFilesAndEndsWithAnotherStatusThan0,
      .namesFilesInItsOwnFolderForAProgramInAnother, .startsOneInTheFolderItRunsInByItsPath,
      .namesAPathThatIsReadInTheFolderItRunsIn,
      .startsAScriptOfNoInterpreterWhoseFirstPipeHasNoOtherEndLeft, .saysWhoLocks,
      .saysItsPeakOfMemory, .answersWithALetterOfManyMarks, .readsAPathOfALetterOfManyMarks,
      .givesWhatOnePrintedPastItsBoundThatHasEnded, .cannotReadBackWhatItsProgramPrinted,
      .startsEnvWithItsOwnVariables, .startsEnvWithItsOwnVariablesAfterAChange,
      .changesAVariableNamedByOneLetter:
      return []
    #if os(Linux)
      case .endsOneThatLeftAnEndedProcessInItsGroup, .waitedForElsewhereAsItIsKilledFirst,
        .noFileLeftToOpenAfterTheSignal:
        return [.int]
      case .endsOneAfterWhatItStartedWithNoFileLeftToOpen(_, let when):
        return when == .afterASignal ? [.int] : []
      case .endsOneOfWhichAProcessCannotBeEnded(_, let which, _):
        return which == .afterASignal ? [.int] : []
      // the second starts the first, which raises it
      case .goesOnPastAKilledProgramThatIsNotOver(_, let call),
        .holdsBackTheEndOfTheProgramOfAnotherPlace(_, let call):
        return call == .waitAfterASignal ? [.int] : []
      case .printsAfterASignalWithNoTemporaryFolder: return [.term]
      case .endsOneWithNoFileLeftToOpen, .endsOneAfterWhatItStartedUntilNoFileIsLeftToOpen,
        .endsOneThatHadEndedWithNoFileLeftToOpen, .asksOneToEndWithNoFileLeftToOpen,
        .asksAndEndsThoseWaitedForElsewhereWithNoFileLeftToOpen,
        .asksOneWithNoFileLeftToOpenAndEndsItOnceThereIs, .asksOneAgainOnceFilesCanBeOpened,
        .attemptsTwoAtOnceWithFewFilesLeftToOpen, .startsOneAsAnotherThreadTakesTheLastFiles,
        .letsGoOfOneThatLeavesWhatNobodyWaitsFor, .endsOneWhoseLaterProcessCannotBeEnded,
        .endsOneWhereProcHoldsNoProcess,
        .looksAtTheProcessesBesideOneThatItMayNotRead, .runsOnAsItsMainThreadHasEnded,
        .givesATextThatIsMadeShorterAsItIsRead,
        .startsOneWhoseErrorsGoToTheOutputAsThatOfThisProcessIsClosed,
        .startsOneWithAScoreOfItsOwn, .startsOneWhoseScoreCannotBeWrittenBack,
        .attemptsOneWhoseScoreCannotBeWrittenBack:
        return []
    #endif
    }
  }

  /// What the test program prints of a signal that came and is missing in `signalsItNeeds`.
  public static let missesASignalItNeeds: StaticString =
    "a signal came that Place.signalsItNeeds does not have for this place: add it there\n"

  /// The word that the test program is started with for this place, behind its own path.
  public var words: [String] {
    get throws {
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
      return [String(decoding: try encoder.encode(self), as: UTF8.self)]
    }
  }

  /// The place of the words that the test program was started with, behind its own path. Refuses any that `words` does not
  /// give, with those it took and what it wanted.
  public init(words: [String]) throws {
    func refused(_ why: String) throws -> Refused {
      Refused(
        "the test program was started with \(words), and wants one word, a case of Place with its values as JSON, as "
          + "\(try Place.duringAStart(file: "/tmp/file", signal: .int).words[0]): \(why). The cases and what each takes stand in "
          + "Tests/SharedByTheTests/Place.swift")
    }
    guard words.count == 1 else { throw try refused("\(words.count) words were given") }
    do {
      self = try JSONDecoder().decode(Place.self, from: Data(words[0].utf8))
    } catch { throw try refused("\(error)") }
  }
}

/// A word that is one of a few, and is refused with all of them where it is none.
public protocol WordOfAFew: RawRepresentable, CaseIterable, Codable, Sendable
where RawValue == String {}

extension WordOfAFew {
  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    let given = try container.decode(String.self)
    guard let word = Self(rawValue: given) else {
      throw DecodingError.dataCorruptedError(
        in: container,
        debugDescription:
          "\(given) is given, and one of \(Self.allCases.map(\.rawValue).joined(separator: ", ")) is wanted"
      )
    }
    self = word
  }
}

/// The signals that the library takes.
public enum SignalToEnd: String, WordOfAFew {
  case int = "INT"
  case term = "TERM"
  case hup = "HUP"
  case pipe = "PIPE"

  public var number: Int32 {
    switch self {
    case .int: SIGINT
    case .term: SIGTERM
    case .hup: SIGHUP
    case .pipe: SIGPIPE
    }
  }
}

/// The one that the library takes, and one that it does not.
public enum SignalWhoseDefaultLeavesNoCore: String, WordOfAFew {
  case pipe = "PIPE"
  case usr1 = "USR1"
}

/// The calls that give what a program printed.
public enum CallThatGivesText: String, WordOfAFew {
  case attempt, attemptInBytes, attemptInOneLog, answer

  /// Bytes that are no UTF-8 have U+FFFD in their place.
  public func texts(
    of words: [String], in folder: String? = nil, outputUpTo bytes: Int = programOutputBound,
    stoppingAfter bound: Duration = timeThatOnlyAFaultTakes, atASignal: AtASignal = .endsAsWork
  ) throws -> [String] {
    try given(
      of: words, in: folder, outputUpTo: bytes, stoppingAfter: bound, atASignal: atASignal,
      text: { $0 },
      bytes: { String(decoding: $0, as: UTF8.self) })
  }

  /// How many bytes each has. Nothing is copied for it, as a test of this process's memory calls it.
  public func countsOfBytes(of words: [String]) throws -> [Int] {
    try given(
      of: words, in: nil, outputUpTo: programOutputBound, stoppingAfter: timeThatOnlyAFaultTakes,
      atASignal: .endsAsWork, text: \.utf8.count, bytes: \.count)
  }

  private func given<Made>(
    of words: [String], in folder: String?, outputUpTo bound: Int, stoppingAfter time: Duration,
    atASignal: AtASignal, text: (String) -> Made, bytes: ([UInt8]) -> Made
  ) throws -> [Made] {
    switch self {
    case .attempt:
      let (_, output, errors) = try ProcessRunner.attempt(
        words, in: folder, outputUpTo: bound, stoppingAfter: time, atASignal: atASignal)
      return [text(output), text(errors)]
    case .attemptInBytes:
      let (_, output, errors) = try ProcessRunner.attemptInBytes(
        words, in: folder, outputUpTo: bound, stoppingAfter: time, atASignal: atASignal)
      return [bytes(output), text(errors)]
    case .attemptInOneLog:
      return [
        text(
          try ProcessRunner.attemptInOneLog(
            words, in: folder, outputUpTo: bound, stoppingAfter: time, atASignal: atASignal
          ).log)
      ]
    case .answer:
      return [
        text(
          try ProcessRunner.answer(
            words, in: folder, outputUpTo: bound, stoppingAfter: time, atASignal: atASignal))
      ]
    }
  }
}

/// Of `endWhatItStartedThenItself`: the signal comes before the call, or as it has looked once.
public enum LookOfAnEnd: String, WordOfAFew { case beforeTheFirstLook, inTheFirstLook }

public enum LookAtTheCleanups: String, WordOfAFew { case wait, howItEnded }

public enum EndOfTheCleanups: String, WordOfAFew {
  case letGo, killThenEndWhatItStarted, askToEnd, askToEndBeforeTheSignal, end
}

/// In the last `askToEnd()` comes before the signal, and `end()` after it.
public enum EndOfOneThatStartedAGroup: String, WordOfAFew {
  case end, endWhatItStartedThenItself, killThenEndWhatItStarted, askToEndBeforeTheSignal
}

/// In `waitAsASignalComes` the wait is past its bound, and the program sends the signal as that has it asked to end.
public enum CallWhoseProgramsEndIsTaken: String, WordOfAFew {
  case end, waitPastItsBound, waitAsASignalComes, killThenEndWhatItStarted,
    killThenEndWhatItStartedAfterASignal, endWhatItStartedThenItself, letGo
}

public enum CallThatThrowsForNoSignal: String, WordOfAFew {
  case killThenEndWhatItStarted, processes, waitForOneOfTheCleanup
}

public enum CallThatEndsPastABoundOrAtOnce: String, WordOfAFew {
  case killThenEndWhatItStarted, wait, run, attempt, attemptInBytes, attemptInOneLog, answer
}

/// No file is left to open from then on.
public enum FirstLookWithNoFile: String, WordOfAFew { case fromTheFirstLook, afterASignal }

public enum CallThatEndsOneThatHadEnded: String, WordOfAFew {
  case end, endWhatItStartedThenItself, killThenEndWhatItStarted
}

/// How the program had ended by the time of the call, for which no file is left to open. That is so already as it is asked, but
/// for the last.
public enum HowItHadEnded: String, WordOfAFew {
  case byItself, byItselfAndWasAskedThen, onceItWasAsked, onceItWasAskedWithFilesLeftToOpenThen
}

/// Which process of the program that is, and when it is ended: as the program is past its bound, but for the last three. `oneOfEachGroup`
/// is two of them, one in the program's own group and one in another.
public enum ProcessThatCannotBeEnded: String, WordOfAFew {
  case ownGroup, anotherGroup, anotherGroupOfAnotherUser, oneOfEachGroup, ofOneThatHadEnded,
    ofOneThatASIGKILLHadEnded,
    afterASignal
}

public enum EndOfOneHeldBack: String, WordOfAFew {
  case letGo, endWithNoFileLeftToOpen, waitAfterASignal
}

/// What the path is of. With / put before it, `bin` and `bin/sh` would name what is there.
public enum PathReadInItsFolder: String, WordOfAFew {
  case program, programOfBin, programOfAPATHThatHoldsNone, emptyPATH, programOnPath,
    programOfThePATH,
    programOfAnEmptyEntry
  case programOnPathThatIsThere, programThatIsALink, emptyInput, input, output
  /// The folder that the link names is not there.
  case inputByALinkThatEndsInASlash, outputByALinkThatEndsInDots
  case outputByALinkToNothing, outputThatIsAFolder, outputInAClosedFolder, closedFolder, folder
  case programOfNoInterpreter, programThatIsATextInAFolder, inItsOwnPath, noProgramInAFolder
  case programInAFolder, errorsOfARefusedEnd, programWithNoRightToRun, programInAClosedFolder
  case folderInAClosedFolder
  #if os(Linux)
    /// Which TMPDIR names. On Linux alone, as Foundation gives a Mac's user one folder whatever TMPDIR says.
    case temporaryFolder, temporaryFolderOfOneThatIsLeft
  #endif
  case closedFolderNamedAsAnOption, programWithNoRightToRunInAFolderNamedAsAnOption
}

/// What the program has the first pipe as.
public enum FirstPipe: String, WordOfAFew { case input, output }

/// The file that a call that gives a text has a program print into, by its name.
public enum FileOfAText: String, WordOfAFew { case output, errors }

/// What the library's descriptor of that file is once the program has printed.
public enum DescriptorThatIsNotRead: String, WordOfAFew { case forWriting, closed }

/// What becomes of the program whose start raises the score: it runs until it is asked to end, ignores that and is killed, has ended by
/// itself with exit status 0 before the start finds that the score cannot be written back, is refused by the system, or ends as it
/// is asked and has its end taken by the system, as this process ignores SIGCHLD from the time that the program is made.
public enum ProgramOfAScore: String, WordOfAFew {
  case starts, ignoresSIGTERM, endsByItself, isRefused, hasItsEndTaken
}

public enum ChangeOfItsVariables: String, WordOfAFew {
  case none, addsTWICE, leavesTWICEOut, leavesLATINOut, leavesTheOneOfNoNameOut
}
