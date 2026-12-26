import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

/// A text of the library's that gives commands, by what it is of.
enum TextWithCommands: String, CaseIterable {
  case ofAFileThatMayNotBeWritten
  case ofAFolderThatMayNotBeEntered
  case ofAScriptWhoseFirstLineEndsAsOnWindows
  case ofAScriptWhoseInterpreterMayNotRun
  case ofAScriptThatBeginsWithAByteOrderMark
  case ofAProgramThatIsNotWhole
  case ofAnOutputInARoundOfLinks
  case ofWhatStillRunsInAGroup
  case ofWhatIsNotKnownToRun
  case ofWhatIsSentNothingAnyMore
  case ofAProgramThatASIGKILLEnded
  #if os(Linux)
    // macOS runs no script by another one, and says of it what it does of a file that names no program
    case ofScriptsThatNameEachOther
    case ofAProgramThatIsHeldOpenForWriting
    case ofAnOutputThatIsAProgramThatRuns
  #else
    case ofAnOutputThatMayOnlyBeAppendedTo
  #endif

  /// Whether the rights that refuse it hold for no root.
  var isOfRights: Bool {
    self == .ofAFileThatMayNotBeWritten || self == .ofAFolderThatMayNotBeEntered
  }

  /// Hands the text to `look`, and what each of its commands is to show, while what they look at is as it was at the refusal.
  func hand(
    in folder: String, to look: (_ text: String, _ shown: [[String]]) throws -> Void
  ) throws {
    // a name that a shell takes apart
    let tool = "\(folder)/it's a tool"
    func refusalOfAScript(holding text: String) throws -> String {
      try makeFileThatRuns(tool, holding: text)
      return try #require(refusal { try run([tool], output: nowhere, errors: nowhere) })
    }
    func whileOneRuns(
      _ words: [String] = sleeping, _ work: (borrowing Running) throws -> Void
    ) throws {
      try work(try Running(words, output: nowhere, errors: nowhere))
    }
    switch self {
    case .ofAFileThatMayNotBeWritten:
      try Data().write(to: URL(fileURLWithPath: tool))
      let status = unsafe chmod(tool, 0)
      try #require(status == 0)
      let text = try #require(
        refusal { try run(["true"], output: .file(tool), errors: .ofThisProcess) })
      try look(text, [["drwx", folder, "----------", tool]])
    case .ofAFolderThatMayNotBeEntered:
      try FileManager.default.createDirectory(atPath: tool, withIntermediateDirectories: false)
      let status = unsafe chmod(tool, 0)
      try #require(status == 0)
      // so that it can be removed with the folder it is in
      defer { unsafe chmod(tool, 0o700) }
      let text = try #require(
        refusal { try run(["true"], in: tool, output: nowhere, errors: nowhere) })
      try look(text, [["d---------", tool]])
    case .ofAScriptWhoseFirstLineEndsAsOnWindows:
      try look(try refusalOfAScript(holding: "#!/bin/sh\r\necho ran\r\n"), [["#!/bin/sh^M"]])
    case .ofAScriptWhoseInterpreterMayNotRun:
      try look(try refusalOfAScript(holding: "#!/\n"), [["#!/"]])
    case .ofAScriptThatBeginsWithAByteOrderMark:
      try look(
        try refusalOfAScript(holding: "\u{FEFF}#!/bin/sh\necho ran\n"),
        [["M-oM-;M-?#!/bin/sh"], [tool, "text"]])
    case .ofAProgramThatIsNotWhole:
      try look(try refusalOfAScript(holding: "\u{7F}ELF"), [["^?ELF"], [tool, "ELF"]])
    case .ofAnOutputInARoundOfLinks:
      try FileManager.default.createSymbolicLink(atPath: tool, withDestinationPath: tool)
      let text = try #require(
        refusal { try run(["true"], output: .file(tool), errors: nowhere) })
      try look(text, [["\(tool) -> \(tool)"]])
    case .ofWhatStillRunsInAGroup:
      // no start is refused so: the library says it of a program that it has killed and that is not over
      try whileOneRuns { program in
        let pid = program.pid
        try look(
          MayStillRun(program: pid, groups: [.init(number: pid)]).description,
          [["\(pid)", sleeping.joined(separator: " ")]])
      }
    case .ofWhatIsNotKnownToRun:
      try whileOneRuns { program in
        let pid = program.pid
        try look(
          MayStillRun(program: pid, notKnown: .init(why: "no file was left to open")).description,
          [["pgid", "\(pid)", sleeping.joined(separator: " ")]])
      }
    case .ofWhatIsSentNothingAnyMore:
      try whileOneRuns { program in
        let pid = program.pid
        try look(
          MayStillRun(program: pid, isEndTakenElsewhere: true).description,
          [["pgid", "\(pid)", sleeping.joined(separator: " ")]])
      }
    case .ofAProgramThatASIGKILLEnded:
      #if os(Linux)
        let shown = ["oom_kill "]
      #else
        // each folder has its name above what it holds
        let shown = ["/Library/Logs/DiagnosticReports:"]
      #endif
      // not by the words of an sh -c, which the refusal names, and which would be taken for a command of it
      try look(try refusalOfAScript(holding: "#!/bin/sh\nkill -KILL $$\n"), [shown])
    #if os(Linux)
      case .ofScriptsThatNameEachOther:
        try makeFileThatRuns("\(folder)/other", holding: "#!\(folder)/one\n")
        try makeFileThatRuns("\(folder)/one", holding: "#!\(folder)/other\n")
        let text = try #require(
          refusal { try run(["\(folder)/one"], output: nowhere, errors: nowhere) })
        try look(text, [["-rwx", "\(folder)/one"], ["\(folder)/one", "script"], ["execve(2)"]])
      case .ofAProgramThatIsHeldOpenForWriting:
        try makeFileThatRuns(tool, holding: "#!/bin/sh\n")
        let held = unsafe open(tool, O_WRONLY | O_CLOEXEC)
        try #require(held != -1)
        defer { close(held) }
        let text = try #require(refusal { try run([tool], output: nowhere, errors: nowhere) })
        try look(text, [["\(getpid())"]])
      case .ofAnOutputThatIsAProgramThatRuns:
        let program = try programOnPath("sleep")
        try run(["cp", program, tool], output: nowhere, errors: .ofThisProcess)
        try whileOneRuns([tool, "\(secondsThatAProgramRuns)"]) { program in
          let pid = program.pid
          let text = try #require(
            refusal { try run(["true"], output: .file(tool), errors: nowhere) })
          try look(text, [["\(pid)"]])
        }
    #else
      case .ofAnOutputThatMayOnlyBeAppendedTo:
        try Data("text".utf8).write(to: URL(fileURLWithPath: tool))
        try run(["chflags", "uappnd", tool], output: nowhere, errors: .ofThisProcess)
        defer {
          try? run(["chflags", "nouappnd", tool], output: nowhere, errors: .ofThisProcess)
        }
        let held = unsafe open(tool, O_WRONLY | O_APPEND | O_CLOEXEC)
        try #require(held != -1)
        defer { close(held) }
        let text = try #require(refusal { try run(["true"], output: .file(tool), errors: nowhere) })
        let program = try programOnPath("true")
        try look(
          text, [["uappnd"], [program], [program], ["execve(2)"], ["\(getpid())"]])
    #endif
    }
  }
}

#if canImport(Darwin)
  /// The first of the two folders of the system's reports that this process cannot read, with why, or nil. The command that shows both ends
  /// with 1 then, with the library right: a user has none in the home folder before the first report, and the other is open to root and to
  /// administrators alone. `~` is $HOME to a shell.
  private func whyAFolderOfReportsCannotBeRead() -> String? {
    let home = ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
    for folder in [home, ""].map({ "\($0)/Library/Logs/DiagnosticReports" })
    where unsafe access(folder, R_OK | X_OK) != 0 {
      return unsafe "this process cannot read \(folder): \(String(cString: strerror(errno)))"
    }
    return nil
  }
#endif

/// What a reader does with a refusal is to copy its commands: one that a shell or the program refuses, or that shows another thing,
/// sends the reader away from the cause.
@Test(arguments: TextWithCommands.allCases)
func eachCommandToLookThatARefusalGivesShowsWhatItIsGivenFor(of text: TextWithCommands) throws {
  let itsCase = "\(#function), \(text)"
  if text.isOfRights, !isNotRoot {
    try sayAndCancel("the rights of files and folders hold for no root", inTheCase: itsCase) {
      try Test.cancel("\($0)")
    }
  }
  #if canImport(Darwin)
    if text == .ofAProgramThatASIGKILLEnded, let why = whyAFolderOfReportsCannotBeRead() {
      try sayAndCancel(why, inTheCase: itsCase) { try Test.cancel("\($0)") }
    }
  #endif
  try inFolder { folder in
    try text.hand(in: folder) { text, shown in
      let looked = try LookByCommands(of: text, toShow: shown)
      #expect(looked.wrong == [])
      try looked.cancelWhereOneWasNotRun(inTheCase: itsCase) { try Test.cancel("\($0)") }
    }
  }
}

/// The path is one word of the command, whatever stands in it: neither the "|" is a pipe nor the word behind it a program that the
/// machine lacks, for which the command would not be run.
@Test func aCommandIsRunWhosePathHasAQuoteAndThenABarInIt() throws {
  try inFolder { folder in
    let path = "\(folder)/it's a | no-such-program-of-the-tests"
    try Data().write(to: URL(fileURLWithPath: path))
    let looked = try LookByCommands(of: "look at it: ls -ld \(quoted(path))", toShow: [[path]])
    #expect(looked.wrong + looked.notRun == [])
  }
}

/// In a process of its own, as the limits and the umask are those of the process, and are as before again for the commands.
@Test(
  .enabled(if: isNotRoot, "neither a limit of processes nor the rights of a folder hold for root"))
func eachCommandThatShowsALimitOrTheTemporaryFolderShowsIt() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        for (limit, tooFew) in [(LimitOfThisProcess.ofProcesses, 1), (.ofOpenFiles, 3)] {
          let refused = try limit.whileLowered(to: tooFew) {
            refusal { try run(["true"], output: .ofThisProcess, errors: .ofThisProcess) }
          }
          let looked = try LookByCommands(
            of: refused ?? "no refusal", toShow: [[try limit.asAShellPrintsIt()]])
          #expect(looked.wrong + looked.notRun == [])
        }
        let before = umask(0o300)
        let refused = refusal { _ = try attempt(["true"]) }
        umask(before)
        let folder = FileManager.default.temporaryDirectory.path
        // the room that is left, and how many files more, each as a part of a hundred too
        let looked = try LookByCommands(
          of: refused ?? "no refusal", toShow: [["d", folder], ["%"], ["%"]])
        #expect(looked.wrong + looked.notRun == [])
      })
  }
}
