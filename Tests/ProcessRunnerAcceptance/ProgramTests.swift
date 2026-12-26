import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

private func end(of waited: consuming Waited) -> End? {
  switch consume waited {
  case .ended(let end): end
  case .running: nil
  }
}

@Test func aProgramThatDoesNotEndWithZeroIsRefused() throws {
  #expect(throws: Refused.self) {
    try run(["false"], output: .ofThisProcess, errors: .ofThisProcess)
  }
  #expect(throws: Refused.self) {
    try run(["no-such-program-of-the-tests"], output: .ofThisProcess, errors: .ofThisProcess)
  }
  #expect(throws: Refused.self) { _ = try answer(["sh", "-c", "echo half; exit 3"]) }
  try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
  let answered = try answer(
    ["sh", "-c", "echo a; echo \"$B\""], environment: .ofThisProcess(adding: ["B": "b"]))
  #expect(answered == "a\nb")
}

/// A program that succeeds may write a warning to its errors, which whoever reads its output is not to read as a part of that.
@Test func anAttemptGivesTheOutputAndTheErrorsApartWhateverTheEnd() throws {
  for status: Int32 in [0, 3] {
    let words = ["sh", "-c", "echo out; echo err >&2; echo more; exit \(status)"]
    let (end, output, errors) = try attempt(words)
    #expect(end == .exited(status))
    #expect(output == "out\nmore")
    #expect(errors == "err")
    let inOneLog = try attemptInOneLog(words)
    #expect(inOneLog.end == .exited(status))
    #expect(inOneLog.log == "out\nerr\nmore")
    if status == 0 {
      let answered = try answer(words)
      #expect(answered == "out\nmore")
    }
  }
  let endByAKill = try attempt(["sh", "-c", "kill -9 $$"]).end
  #expect(endByAKill == .signaled(9))
}

@Test func aProgramStillRunningAfterItsTimeHasNoEnd() throws {
  let endWithin100Milliseconds = end(
    of: try Running(sleeping, output: nowhere, errors: nowhere).wait(
      upTo: .milliseconds(100)))
  #expect(endWithin100Milliseconds == nil)
  let endOfOneThatExits = end(
    of: try Running(["sh", "-c", "exit 4"], output: .ofThisProcess, errors: .ofThisProcess).wait(
      upTo: timeThatOnlyAFaultTakes))
  #expect(endOfOneThatExits == .exited(4))
}

@Test func aProgramGivenNoWordsIsRefused() {
  #expect {
    try run([], output: .ofThisProcess, errors: .ofThisProcess)
  } throws: {
    "\($0)"
      == "no program to start: the words given are empty: give the program's name, or its path, as the first word"
  }
}

/// None of the three is a file in a folder, so to install it mends nothing: a caller that tells how a program is installed goes by
/// `notOnThePath`, which is nil. With a PATH and with none.
@Test(arguments: ["", ".", ".."], [["PATH": "/usr/bin:/bin"], [:]])
func aProgramWhoseNameIsThatOfNoFileIsRefusedWithWhatWasGivenAndNotAsOneToInstall(
  name: String, variables: [String: String]
) throws {
  let environment = ProgramEnvironment.only(variables)
  let calls: [(name: String, start: String, call: () throws -> Void)] = [
    (
      "Running", "cannot start \(name): ",
      { _ = try Running([name], environment: environment, output: nowhere, errors: nowhere) }
    ),
    (
      "run", "cannot start \(name): ",
      { try run([name], environment: environment, output: nowhere, errors: nowhere) }
    ),
    ("attempt", "cannot start \(name): ", { _ = try attempt([name], environment: environment) }),
    (
      "attemptInBytes", "cannot start \(name): ",
      { _ = try attemptInBytes([name], environment: environment) }
    ),
    (
      "attemptInOneLog", "cannot start \(name): ",
      { _ = try attemptInOneLog([name], environment: environment) }
    ),
    ("answer", "cannot start \(name): ", { _ = try answer([name], environment: environment) }),
    ("programOnPath", "", { _ = try programOnPath(name, environment: environment) }),
  ]
  for (called, start, call) in calls {
    let refused = #expect(throws: Refused.self, "\(called)") { try call() }
    #expect(
      refused?.description
        == "\(start)the program is given as \"\(name)\", which is the name of no file in a folder: give the program's name, which is "
        + "looked for on the PATH, or the path of its file", "\(called)")
    #expect(refused?.notOnThePath == nil, "\(called)")
  }
}

@Test func aProgramRunsInTheFolderNamed() throws {
  try inFolder { folder in
    // Foundation's resolving takes /private off a path on macOS, and pwd -P does not
    guard let resolved = unsafe realpath(folder, nil) else {
      throw Refused("cannot resolve \(folder)")
    }
    defer { unsafe free(resolved) }
    let real = unsafe String(cString: resolved)
    let printed = try answer(["pwd", "-P"], in: folder)
    #expect(printed == real)
  }
}

@Test func aProgramInAFolderThatIsNotThereIsRefusedNamingTheFolder() throws {
  #expect {
    try run(
      ["true"], in: "/no-such-folder-of-the-tests", output: .ofThisProcess, errors: .ofThisProcess)
  } throws: {
    "\($0)"
      == "cannot start true: the folder /no-such-folder-of-the-tests it is to start in is not there or is no folder: "
      + "make it before this start, or, in the code of this call, give in: another folder"
  }
}

private let refusalOfAnEmptyFolder =
  "cannot start true: the path of the folder it is to start in is empty. FileManager.default.currentDirectoryPath is empty "
  + "where the system gives no path of the folder that this process runs in, as it was removed, its path is too long or, on "
  + "macOS, it or a folder above it may not be entered, and most often such a path comes from there. Where it was removed, start "
  + "this process in a folder that is there. Where it is still there, in the code of this call, leave in: out, "
  + "and the program starts in it. Or, in the code of this call, give in: the path of a folder"

@Test func aProgramInAFolderWhosePathIsEmptyIsRefusedWithThatCauseBeforeItsFilesAreEmptied() throws
{
  try inFolder { folder in
    let file = "\(folder)/file"
    try Data("kept".utf8).write(to: URL(fileURLWithPath: file))
    #expect {
      try run(["true"], in: "", output: .file(file), errors: .file(file))
    } throws: {
      "\($0)" == refusalOfAnEmptyFolder
    }
    let textOfFile = try String(contentsOfFile: file, encoding: .utf8)
    #expect(textOfFile == "kept")
  }
}

/// Where such a path comes from, as the refusal says.
@Test func aProgramStartedInTheFolderOfThisProcessThatWasRemovedIsRefusedAsOneWithAnEmptyPath()
  throws
{
  try inFolder { folder in
    let removed = "\(folder)/removed"
    let text = try textInOneLog(
      of: [
        "sh", "-c", #"mkdir "$1" && cd "$1" && rmdir "$1" && shift && exec "$@""#, "sh", removed,
      ] + (try testProgram(in: .startsOneInTheFolderItRunsInByItsPath)))
    #expect(text == "refused: \(refusalOfAnEmptyFolder)\ncleaned up")
  }
}

/// What a refusal says of a path that is not there and is read in the folder this process runs in where that has none itself.
private func isReadInAFolderWithNoPath(whereThatIsThere mend: String, givenAs argument: String = "")
  -> String
{
  "is read in the folder that this process runs in, and the system gives no path of that folder, as it was removed, its "
    + "path is too long or, on macOS, a folder above it may not be entered. Where it was removed, start this process in a "
    + "folder that is there. Where it is still there, \(mend). Or, in the code of this call, give \(argument)a path "
    + "from the root"
}

private func isNotThere(_ path: String) -> String {
  "\(path) is not there: give the path of a file that this process may run. Its path "
    + isReadInAFolderWithNoPath(
      whereThatIsThere: "\(path) has to name a file that this process may run")
}

/// What one says there after the commands that mend another cause.
private let runTheseThere =
  "is read in the folder that this process runs in, of which the system gives no path: run these commands in that folder, "
  + "once each folder above it may be entered"

private let endingAtOnce = "cannot start sh -c exit 0"

private func notOnThePath(_ path: String) -> String {
  "no folder of the PATH holds sh (\(path)): install it, or add its folder to the PATH"
}

private func notOpened(_ path: String, as use: String) -> String {
  "\(endingAtOnce) or open \(path): No such file or directory: it is the file of its \(use) that cannot be opened: its path "
    + isReadInAFolderWithNoPath(
      whereThatIsThere: "make what is missing of \(path), or of the path it links to",
      givenAs: "\(use): ")
}

private let refusalsInARemovedFolder: [(use: PathReadInItsFolder, refusal: String)] = [
  (
    .program,
    "cannot start ./tool: \(isNotThere("./tool"))"
  ),
  (
    .programOfBin,
    "cannot start bin/sh -c exit 0: \(isNotThere("bin/sh"))"
  ),
  (.programOfAPATHThatHoldsNone, "\(endingAtOnce): \(notOnThePath("bin"))"),
  (.emptyPATH, "\(endingAtOnce): \(notOnThePath(""))"),
  (.programOnPath, notOnThePath("bin")),
  (.input, notOpened("input", as: "input")),
  (.output, notOpened("output", as: "output")),
  (
    .folder,
    "\(endingAtOnce): the folder folder it is to start in is not there or is no folder: its path "
      + isReadInAFolderWithNoPath(whereThatIsThere: "folder has to name a folder", givenAs: "in: ")
  ),
]

/// Were / put before each, /bin/sh would be started for "bin", and named for bin/sh.
@Test(arguments: refusalsInARemovedFolder)
func aPathNotFromTheRootIsRefusedInARemovedFolderWithThatCauseAndNothingIsStartedFromTheRoot(
  use: PathReadInItsFolder, refusal: String
) throws {
  try inFolder { folder in
    let text = try textInOneLog(
      of: [
        "sh", "-c", #"mkdir "$1" && cd "$1" && rmdir "$1" && shift && exec "$@""#, "sh",
        "\(folder)/removed",
      ] + (try testProgram(in: .namesAPathThatIsReadInTheFolderItRunsIn(of: use))))
    #expect(text == "refused: \(refusal)\ncleaned up")
  }
}

/// Run by sh in a folder, with the words of `testProgram(in:)`: it makes the programs that the place starts,
/// each of which says which one it is.
private let withProgramsOfItsOwn = """
  mkdir folder && : > input && printf '#!/bin/sh\\necho the one here\\n' > true && chmod +x true && ln -s true link && \
  printf '#!/bin/sh\\necho the one in folder\\n' > folder/true && chmod +x folder/true && \
  printf '#!/bin/sh\\n' > tool && chmod +x tool && cp tool folder && ln -s none/deeper/output dangling && \
  ln -s missing/ ending-in-a-slash && ln -s missing/.. ending-in-dots && \
  echo text > folder/text && chmod +x folder/text && printf '#!/bin/sh\\necho the text here\\n' > text && exec "$@"
  """

private let startedByAPathNotFromTheRoot: [(use: PathReadInItsFolder, said: String)] = [
  (.program, ""), (.programInAFolder, ""),
  (.programThatIsALink, "it says the one here\n"),
  (.programOfThePATH, "it says the one in folder\n"),
  (.programOfAnEmptyEntry, "it says the one here\nand in folder the one in folder\n"),
  (.input, "it ended with exit status 0\n"), (.output, ""), (.folder, ""),
]

/// The path from the root names nothing that this process finds where a folder above may not be entered, though each file is
/// there and the system reads it: a start that names one is not refused for that.
@Test(
  .enabled(if: isNotRoot, "root may enter every folder"), arguments: startedByAPathNotFromTheRoot)
func aPathNotFromTheRootIsReadInAFolderThatIsThereThoughOneAboveItMayNotBeEntered(
  use: PathReadInItsFolder, said: String
) throws {
  try inFolder { folder in
    let above = "\(folder)/above"
    defer { unsafe chmod(above, 0o700) }
    let text = try textInOneLog(
      of: [
        "sh", "-c",
        #"mkdir -p "$1/own" && cd "$1/own" && chmod 0 "$1" && shift && "# + withProgramsOfItsOwn,
        "sh", above,
      ] + (try testProgram(in: .namesAPathThatIsReadInTheFolderItRunsIn(of: use))))
    // a shell may say before it that it cannot find where it is
    #expect(text.hasSuffix("\(said)the work went on\ncleaned up"), "\(text)")
  }
}

private let saidInAFolderWithNoPath: [(use: PathReadInItsFolder, said: String)] = [
  (
    .programOnPathThatIsThere,
    "it is folder/true\nit is ./true\nit is folder/true\nthe work went on"
  ),
  (
    .emptyInput,
    "refused: \(endingAtOnce) or open : No such file or directory: it is the file of its input that cannot be opened: the "
      + "path is empty: give input: another file"
  ),
  (
    .errorsOfARefusedEnd,
    "refused: false ended with exit status 1; its errors went to errors, which holds nothing, and its "
      + "output to /dev/null"
  ),
  (.programOfAPATHThatHoldsNone, "refused: \(endingAtOnce): \(notOnThePath("bin"))"),
  (
    .programOfBin,
    "refused: cannot start bin/sh -c exit 0: \(isNotThere("bin/sh"))"
  ),
  (
    .noProgramInAFolder,
    "refused: cannot start ./none: \(isNotThere("folder/./none"))"
  ),
  (
    .programOfNoInterpreter,
    "refused: cannot start ./of-none: No such file or directory: the program is there, but not what the system runs it by. "
      + "Of a script that is the interpreter that its first line names, which head -n 1 ./of-none | LC_ALL=C cat -v shows (a ^M after "
      + "the name is of a line end of Windows, and makes it another name): install that one, or mend the line. Of any other "
      + "program it is the loader it was built for: get the program that was built for this system. The path ./of-none "
      + runTheseThere
  ),
  (
    .programThatIsATextInAFolder,
    "refused: cannot start ./text in folder: Exec format error: the system can run neither the file nor what its first line "
      + "names, which head -n 1 folder/./text | LC_ALL=C cat -v shows. Where it is a script, #! has to be the first two bytes of that "
      + "line (M-oM-;M-? before them is a byte order mark, to be taken out), and after them the path of a program of this "
      + "system, as in #!/bin/sh, on a line no longer than the system reads (255 bytes on Linux); or give the interpreter as "
      + "the first word and ./text as the second. Where it is a program, it was built for another system or is not whole, "
      + "which file folder/./text shows: get the one for this system. The path folder/./text \(runTheseThere)"
  ),
  (
    .programWithNoRightToRun,
    "refused: cannot start ./text: ./text is a file that this process may not run: chmod a+x ./text, run as its owner or as root, "
      + "lets this process run it, unless its disk is mounted to run nothing (noexec) or another rule of the system's refuses it, as "
      + "an access list or one of SELinux; or give the path of a file that this process may run. The path ./text \(runTheseThere)\n"
      + "once that was run it says the text here\nthe work went on"
  ),
  (
    .programWithNoRightToRunInAFolderNamedAsAnOption,
    "refused: cannot start -folder/text: -folder/text is a file that this process may not run: chmod a+x ./-folder/text, run as its "
      + "owner or as root, lets this process run it, unless its disk is mounted to run nothing (noexec) or another rule of the system's "
      + "refuses it, as an access list or one of SELinux; or give the path of a file that this process may run. The path -folder/text "
      + "\(runTheseThere)\nonce that was run it says the text here\nthe work went on"
  ),
  (.inItsOwnPath, "refused: \(refusalOfAnEmptyFolder)"),
  (.outputByALinkToNothing, "refused: \(notOpened("dangling", as: "output"))"),
  (
    .inputByALinkThatEndsInASlash,
    "refused: \(endingAtOnce) or open ending-in-a-slash: No such file or directory: it is the file of its input that cannot be "
      + "opened: that path is one of a folder, not of a file: give input: another file"
  ),
  (
    .outputByALinkThatEndsInDots,
    "refused: \(endingAtOnce) or open ending-in-dots: No such file or directory: it is the file of its output that cannot be "
      + "opened: that path is one of a folder, not of a file: give output: another file"
  ),
  (
    .outputThatIsAFolder,
    "refused: \(endingAtOnce) or open folder: Is a directory: it is the file of its output that cannot be opened: that "
      + "path is one of a folder, not of a file: give output: another file"
  ),
]

private let saidOfAClosedFolder: [(use: PathReadInItsFolder, said: String)] = [
  (
    .programInAClosedFolder,
    "refused: cannot start ./closed/tool: ./closed/tool cannot be looked at, as this process may not enter ./closed: give it the "
      + "right to (ls -ld ./closed shows who has it), or give the path of a file that this process may run. The path ./closed/tool "
      + "\(runTheseThere)\nls -ld ./closed shows d---------\nthe work went on"
  ),
  (
    .outputInAClosedFolder,
    "refused: \(endingAtOnce) or open closed/output: Permission denied: it is the file of its output that cannot be "
      + "opened: this process may not enter closed: give it the right to (ls -ld closed shows who has it), or, in the code of this call, give output: another "
      + "file. The path closed/output \(runTheseThere)"
  ),
  (
    .closedFolder,
    "refused: \(endingAtOnce) in closed: Permission denied: it is the folder it is to start in that this process cannot "
      + "enter: give it the right to (ls -ld closed shows who has it), or, in the code of this call, give in: another folder. The path closed \(runTheseThere)"
  ),
  (
    .closedFolderNamedAsAnOption,
    "refused: \(endingAtOnce) in -closed: Permission denied: it is the folder it is to start in that this process cannot "
      + "enter: give it the right to (ls -ld ./-closed shows who has it), or, in the code of this call, give in: another folder. The path -closed \(runTheseThere)"
  ),
  (
    .folderInAClosedFolder,
    "refused: \(endingAtOnce): the folder closed/folder it is to start in cannot be looked at, as this process may not enter closed: "
      + "give it the right to (ls -ld closed shows who has it), or, in the code of this call, give in: another folder. The path closed/folder \(runTheseThere)"
  ),
]

/// What a refusal says where this process may not enter the folder that it runs in and that one has no path, before what to give.
private let mayNotEnterItsOwnFolder =
  "this process may not enter the folder that it runs in, of which the system gives no path: "
private let givingTheRightOrStartingInAnother =
  "give this process the right to enter that folder, or start this process in another folder, "

private func mayNotBeLookedAtInItsOwnFolder(_ path: String) -> String {
  "refused: cannot start \(path): \(path.prefix { $0 != " " }) cannot be looked at, as \(mayNotEnterItsOwnFolder)"
    + "\(givingTheRightOrStartingInAnother)or give the path from the root of a file that this process may run"
}

private let saidOfAProgramInAClosedFolderWithNoPath: [(use: PathReadInItsFolder, said: String)] = [
  (.program, mayNotBeLookedAtInItsOwnFolder("./tool")),
  (.programOfBin, mayNotBeLookedAtInItsOwnFolder("bin/sh -c exit 0")),
  (
    .programOfAPATHThatHoldsNone,
    "refused: \(endingAtOnce): no folder of the PATH holds sh as a file that this process may run (bin). Whether the program is at "
      + "bin/sh is not known, as \(mayNotEnterItsOwnFolder)where it is there, give this process the right to enter that folder. "
      + "Or start this process in another folder, or give in the PATH the path from the root of a folder that holds the program. "
      + "Or install sh in a folder of the PATH, or add its folder to the PATH"
  ),
]

private let saidOfAFileOrAFolderInAClosedFolderWithNoPath:
  [(use: PathReadInItsFolder, said: String)] = [
    (
      .output,
      "refused: \(endingAtOnce) or open output: Permission denied: it is the file of its output that cannot be opened: "
        + "\(mayNotEnterItsOwnFolder)\(givingTheRightOrStartingInAnother)or, in the code of this call, give output: a path from the root"
    ),
    (
      .folder,
      "refused: \(endingAtOnce): the folder folder it is to start in cannot be looked at, as \(mayNotEnterItsOwnFolder)"
        + "\(givingTheRightOrStartingInAnother)or, in the code of this call, give in: a path from the root"
    ),
  ]

private let deepName = String(repeating: "a", count: 200)

/// Whether `saidByThePlace` can make its folder: on macOS it closes the one above it, which hinders no root.
#if os(Linux)
  private let aFolderWithNoPathCanBeMade = true
#else
  private let aFolderWithNoPathCanBeMade = isNotRoot
#endif

@Test(
  .enabled(if: aFolderWithNoPathCanBeMade, "root may enter every folder"),
  arguments: startedByAPathNotFromTheRoot.map { ($0.use, "\($0.said)the work went on") }
    + saidInAFolderWithNoPath)
func aPathNotFromTheRootIsReadInAFolderThatIsThereAndWhosePathIsNotToBeHad(
  use: PathReadInItsFolder, said: String
) throws {
  let text = try saidByThePlace(of: use)
  #expect(text == "\(said)\ncleaned up")
}

#if os(Linux)
  /// The program starts in another folder, and has its files opened in this process's.
  @Test func aTemporaryFolderByAPathNotFromTheRootIsMadeUsedAndEmptiedWhereThatPathIsNotToBeHad()
    throws
  {
    let text = try saidByThePlace(of: .temporaryFolder)
    #expect(
      text
        == "attempt gives text\nattemptInBytes gives text\nattemptInOneLog gives text\nanswer gives text\nit holds []\n"
        + "the work went on\ncleaned up")
  }

  @Test(.enabled(if: isNotRoot, "root may remove what is in every folder"))
  func aFolderThatIsLeftBelowOneByAPathNotFromTheRootIsGivenAsThisProcessReadsIt() throws {
    let text = try saidByThePlace(of: .temporaryFolderOfOneThatIsLeft)
    #expect(
      text
        == "it is there: true\nsh -c SCRIPT ended with exit status 0; and LEFT cannot be removed: Permission denied (LEFT/in): what the "
        + "program printed may still be in it: chmod -R u+rwx LEFT lets it be read there, and rm -rf LEFT after that removes it; where that is "
        + "refused too, rm -rf LEFT run as root does. The path LEFT \(runTheseThere)\nLEFT is below: true\nit holds []\n"
        + "the work went on\ncleaned up")
  }
#endif

@Test(.enabled(if: isNotRoot, "root may enter every folder"), arguments: saidOfAClosedFolder)
func aClosedFolderNamedInOneWhosePathIsNotToBeHadIsRefusedWithWhereItsCommandIsRun(
  use: PathReadInItsFolder, said: String
) throws {
  let text = try saidByThePlace(of: use)
  #expect(text == "\(said)\ncleaned up")
}

/// The tool and the folder are there, and bin/sh and the output are not, which this process cannot tell.
@Test(
  .enabled(if: isNotRoot, "root may enter every folder"),
  arguments: saidOfAProgramInAClosedFolderWithNoPath
    + saidOfAFileOrAFolderInAClosedFolderWithNoPath)
func aPathReadInAClosedFolderWhosePathIsNotToBeHadIsRefusedWithThatCause(
  use: PathReadInItsFolder, said: String
) throws {
  // by perl, as a shell that starts there may say that it cannot find where it is
  let closingIt = ["perl", "-e", #"chmod 0, "." or die "$!"; exec @ARGV or die "$!""#]
  let text = try saidByThePlace(of: use, startedBy: closingIt)
  #expect(text == "\(said)\ncleaned up")
}

/// In a folder that is there and that Foundation gives no path of. On Linux it is one whose path is too long, as Linux gives
/// the path of one under a folder that may not be entered. On macOS it is one under such a folder, as macOS takes no path
/// that is too long from anyone. `starter` is run there with the words of the place's program behind its own.
private func saidByThePlace(of use: PathReadInItsFolder, startedBy starter: [String] = []) throws
  -> String
{
  #if os(Linux)
    let andIntoIt =
      #"for i in 1 2 3 4 5 6; do mkdir "$2" && cd "$2" || exit 5; done"#
  #else
    let andIntoIt = #"mkdir "$2" && cd "$2" && chmod 0 "$1""#
  #endif
  return try inFolder { folder in
    defer {
      unsafe chmod(folder, 0o700)
      // the closed one in it keeps Foundation from removing it, and an rm that cannot read it may leave it too
      _ = try? attempt([
        "sh", "-c", #"chmod -R 700 "$1"; rm -rf "$1""#, "sh", "\(folder)/\(deepName)",
      ])
    }
    return try textInOneLog(
      of: [
        "sh", "-c",
        #"cd "$1" && "# + andIntoIt
          + #" && mkdir -m 0 closed ./-closed && mkdir ./-folder && printf '#!/bin/sh\necho the text here\n' > ./-folder/text && "#
          + #"printf '#!/no-such-folder-of-the-tests/sh\n' > of-none && chmod +x of-none && "#
          + "shift 2 && " + withProgramsOfItsOwn,
        "sh", folder, deepName,
      ] + starter + (try testProgram(in: .namesAPathThatIsReadInTheFolderItRunsIn(of: use))))
  }
}

@Test func aProgramStartsWithNoSignalBlockedNorOneThisProcessIgnored() throws {
  // blocked on this thread alone, which starts the program
  var interrupt = sigset_t()
  var before = sigset_t()
  unsafe sigemptyset(&interrupt)
  unsafe sigaddset(&interrupt, SIGINT)
  unsafe pthread_sigmask(SIG_BLOCK, &interrupt, &before)
  defer { unsafe pthread_sigmask(SIG_SETMASK, &before, nil) }
  let endByAnInterrupt = try attempt(["sh", "-c", "kill -INT $$; echo survived"]).end
  #expect(endByAnInterrupt == .signaled(SIGINT))
  // ignored by the whole test process: writing to a closed pipe is a refusal, not an end, in Swift anyway
  signal(SIGPIPE, SIG_IGN)
  let endByAPipe = try attempt(["sh", "-c", "kill -PIPE $$; echo survived"]).end
  #expect(endByAPipe == .signaled(SIGPIPE))
}

@Test func aProgramStartsWithNoDescriptorOfThisProcessButItsInputAndOutputs() throws {
  let held = unsafe open("/dev/null", O_RDONLY)
  try #require(held > 2)
  defer { close(held) }
  let itsEnd = try Running(
    ["sh", "-c", "test -e /dev/fd/1 && test -e /dev/fd/2"], output: .ofThisProcess,
    errors: .ofThisProcess
  ).wait(stoppingAfter: programTimeBound)
  #expect(itsEnd == .exited(0))
  let endOfTheTest = try attempt(["test", "-e", "/dev/fd/\(held)"]).end
  #expect(endOfTheTest == .exited(1))
}

@Test func aProgramGivenTheOutputsOfThisProcessWritesIntoEachItsOwn() throws {
  try inFolder { folder in
    let (output, errors) = ("\(folder)/output", "\(folder)/errors")
    let end = try Running(
      testProgram(in: .writesIntoTheOutputsOfThisProcess),
      output: .file(output), errors: .file(errors)
    ).wait(stoppingAfter: programTimeBound)
    #expect(end == .exited(0))
    let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
    #expect(textOfOutput == "the program's output\nthe work went on\ncleaned up\n")
    let textOfErrors = try String(contentsOfFile: errors, encoding: .utf8)
    #expect(textOfErrors == "the program's error\n")
  }
}

/// The process that calls `run` prints two lines, the refusal and its cleanup's `cleaned up`, and none is of the program
/// given files.
@Test func runGivenFilesWritesThereAloneAndRefusesAnotherEndThanExitStatusZero() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let text = try textInOneLog(
      of: try testProgram(in: .writesIntoFilesAndEndsWithAnotherStatusThan0(file: file)))
    #expect(text.hasPrefix("refused: sh -c "), "\(text)")
    #expect(
      text.hasSuffix(" ended with exit status 3; its errors went to \(file).errors\ncleaned up"),
      "\(text)")
    #expect(text.split(separator: "\n").count == 2, "\(text)")
    let textOfOutput = try String(contentsOfFile: "\(file).output", encoding: .utf8)
    #expect(textOfOutput == "the program's output\n")
    let textOfErrors = try String(contentsOfFile: "\(file).errors", encoding: .utf8)
    #expect(textOfErrors == "the program's error\n")
  }
}

/// The umask is that of a process of its own, which a shell gives it.
@Test(arguments: [(umask: "000", rights: 0o644), (umask: "027", rights: 0o640)])
func aFileThatAStartMakesHasTheRights0644LessTheUmask(umask: String, rights: Int) throws {
  try inFolder { folder in
    _ = try attempt(
      ["sh", "-c", #"umask "$1"; shift; exec "$@""#, "sh", umask]
        + testProgram(in: .writesIntoFilesAndEndsWithAnotherStatusThan0(file: "\(folder)/file")))
    for file in ["file.output", "file.errors"] {
      let attributes = try FileManager.default.attributesOfItem(atPath: "\(folder)/\(file)")
      #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == rights, "\(file)")
    }
  }
}

@Test func aStartDoesNotWaitForAStreamThatAnotherThreadHolds() throws {
  let text = try textInOneLog(of: try testProgram(in: .anotherThreadHoldsAStream))
  #expect(text == "the work went on\ncleaned up")
}

@Test func whatThisProcessWroteToItsErrorsStaysBeforeWhatTheProgramWritesThere() throws {
  let text = try textInOneLog(of: try testProgram(in: .itsErrorsAreBuffered))
  #expect(
    text == "this process's error\nthe program's error\nthe work went on\ncleaned up")
}

@Test func aWaitOfATimeThatEndsWithNoEndGivesBackTheProgramToWaitForAgain() throws {
  try inFolder { folder in
    // it goes on until the file is there, however long the first wait takes
    let mayEnd = "\(folder)/may-end"
    switch try Running(
      runningUntilThere(mayEnd, then: "exit 4"), output: nowhere, errors: nowhere
    ).wait(upTo: .milliseconds(100)) {
    case .ended(let end):
      Issue.record(
        "wait(upTo: .milliseconds(100)) gave the end \(end) of a program that runs until \(mayEnd) is there, and is to give the program back, as that file is not written yet"
      )
    case .running(let program):
      try Data().write(to: URL(fileURLWithPath: mayEnd))
      let itsEnd = end(of: try program.wait(upTo: timeThatOnlyAFaultTakes))
      #expect(itsEnd == .exited(4))
    }
  }
}

@Test(arguments: [("exit 4", End.exited(4)), ("kill -KILL $$", .signaled(SIGKILL))])
func aWaitWithNoBoundGivesTheEndOfAProgramThatEndsByItself(script: String, wanted: End) throws {
  let itsEnd = try Running(["sh", "-c", script], output: .ofThisProcess, errors: .ofThisProcess)
    .waitWithNoBound()
  #expect(itsEnd == wanted)
}

/// A caller that does not want to wait asks so whether the program has ended by now.
@Test func aWaitOfNoTimeGivesBackAProgramThatStillRuns() throws {
  let itsEnd = end(
    of: try Running(sleeping, output: nowhere, errors: nowhere).wait(upTo: .zero))
  #expect(itsEnd == nil)
}

@Test func aProgramLetGoOfUnwaitedFreesItsSlot() throws {
  for _ in 0..<300 {
    let began = ContinuousClock.now
    let ended = end(
      of: try Running(
        sleeping, output: nowhere, errors: nowhere,
        endingWithin: timeThatOnlyAFaultTakes
      ).wait(upTo: .zero))
    // one that had ended would give its slot back by the wait
    try #require(ended == nil)
    // one that is not asked to end takes those seconds, and the test ends at the first
    try #require(ContinuousClock.now - began < timeThatOnlyAFaultTakes)
  }
  try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
}

@Test func aProgramLetGoOfIsEndedWithEveryProcessOfItsGroup() throws {
  try inFolder { folder in
    let pids = "\(folder)/pids"
    do {
      let running = try Running(
        [
          "sh", "-c",
          #"sleep \#(secondsThatAProgramRuns) & echo "$$ $!" > "$1.part"; mv "$1.part" "$1"; wait"#,
          "sh", pids,
        ], output: nowhere, errors: nowhere,
        endingWithin: timeThatOnlyAFaultTakes)
      try waitForFile(pids)
      _ = consume running
    }
    for pid in try String(contentsOfFile: pids, encoding: .utf8).split(separator: " ") {
      let number = try #require(pid_t(pid.trimmingCharacters(in: .whitespacesAndNewlines)))
      #expect(try !wasRunningAndIsKilled(number))
    }
  }
}

/// `swift test` starts the process that holds the tests in a group of its own, which no signal to the program's reaches.
@Test func aProgramLetGoOfIsEndedWithWhatItStartedInAnotherGroup() throws {
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    do {
      let child =
        #"setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F $$; close F; "#
        + #"rename("$ARGV[0].part", $ARGV[0]); exec("sleep", "\#(secondsThatAProgramRuns)")"#
      let running = try Running(
        ["sh", "-c", #"perl -e "$1" "$2" & wait"#, "sh", child, pidFile],
        output: nowhere, errors: nowhere,
        endingWithin: timeThatOnlyAFaultTakes)
      try waitForFile(pidFile)
      _ = consume running
    }
    let child = try #require(pid_t(String(contentsOfFile: pidFile, encoding: .utf8)))
    #expect(try !wasRunningAndIsKilled(child))
  }
}

/// One that has ended is a process of its parent's until that waits for it, and alone names the group it led.
@Test func aProgramLetGoOfIsEndedWithAGroupWhoseLeaderHasEnded() throws {
  try inFolder { folder in
    let (leaderFile, leftFile) = ("\(folder)/leader", "\(folder)/left")
    do {
      let program = #"""
        if (!fork) {
          setpgrp(0, 0);
          my $left = fork;
          if (!$left) { exec("sleep", "\#(secondsThatAProgramRuns)") }
          open(F, ">$ARGV[1]"); print F $left; close F;
          open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]);
          exit 0;
        }
        sleep 1 for 1..\#(secondsThatAProgramRuns);
        """#
      let running = try Running(
        ["perl", "-e", program, leaderFile, leftFile], output: nowhere,
        errors: nowhere, endingWithin: timeThatOnlyAFaultTakes)
      try waitForFile(leaderFile)
      try #require(try hasEndedOnceThere(processNamed(in: leaderFile)))
      _ = consume running
    }
    let left = try #require(pid_t(String(contentsOfFile: leftFile, encoding: .utf8)))
    #expect(try !wasRunningAndIsKilled(left))
  }
}

@Test func aProgramIsFoundOnThePathItIsGiven() throws {
  try inFolder { folder in
    // written by a program: a file this process writes is held open too by the process of an exit test that is made
    // meanwhile, and is busy to run until that ends
    try run(
      [
        "sh", "-c", #"printf '#!/bin/sh\necho found\n' > "$1"; chmod +x "$1""#, "sh",
        "\(folder)/only-here",
      ], output: .ofThisProcess, errors: .ofThisProcess)
    let path = "\(folder):\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")"
    let printed = try answer(["only-here"], environment: .ofThisProcess(adding: ["PATH": path]))
    #expect(printed == "found")
    #expect {
      try run(
        ["only-here"], environment: .ofThisProcess(adding: ["PATH": "/usr/bin:/bin"]),
        output: .ofThisProcess,
        errors: .ofThisProcess)
    } throws: {
      "\($0)".hasPrefix(
        "cannot start only-here: no folder of the PATH holds only-here (/usr/bin:/bin): install it, or add its "
          + "folder to the PATH")
    }
    let answered = try answer(["only-here"], environment: .only(["PATH": folder]))
    #expect(answered == "found")
    let answeredInItsFolder = try answer(
      ["only-here"], in: folder, environment: .ofThisProcess(adding: ["PATH": ".:/usr/bin:/bin"]))
    #expect(answeredInItsFolder == "found")
  }
}

@Test func aProgramPathNotFromTheRootIsReadInTheFolderItStartsIn() throws {
  try inFolder { folder in
    try run(
      [
        "sh", "-c",
        #"mkdir -p "$1/sub/bin"; printf '#!/bin/sh\necho here\n' > "$1/sub/bin/tool"; chmod +x "$1/sub/bin/tool""#,
        "sh", folder,
      ], output: .ofThisProcess, errors: .ofThisProcess)
    let answered = try answer(["./bin/tool"], in: "\(folder)/sub")
    #expect(answered == "here")
    let answeredWithNoDot = try answer(["bin/tool"], in: "\(folder)/sub")
    #expect(answeredWithNoDot == "here")
    #expect {
      try run(["./bin/none"], in: "\(folder)/sub", output: .ofThisProcess, errors: .ofThisProcess)
    } throws: {
      "\($0)"
        == "cannot start ./bin/none: \(folder)/sub/./bin/none, ./bin/none read in the folder it starts in, is not "
        + "there: give its path from that folder, or from the root"
    }
  }
}

@Test func aProgramIsFoundOnThePathGiven() throws {
  try inFolder { folder in
    try run(
      [
        "sh", "-c", #"printf '#!/bin/sh\n' > "$1"; chmod +x "$1""#, "sh", "\(folder)/only-here",
      ], output: .ofThisProcess, errors: .ofThisProcess)
    func path(_ path: String) -> ProgramEnvironment { .ofThisProcess(adding: ["PATH": path]) }
    let found = try programOnPath("only-here", environment: path("/usr/bin:\(folder)"))
    #expect(found == "\(folder)/only-here")
    #expect {
      try programOnPath("only-here", environment: path("/usr/bin:/bin"))
    } throws: {
      "\($0)"
        == "no folder of the PATH holds only-here (/usr/bin:/bin): install it, or add its folder to the PATH"
    }
  }
}

/// What a start finds at the path of a program that is no file which runs, and what its refusal says of it.
enum FoundAtThePathOfAProgram: String, CaseIterable {
  case nothing, aFileInThePlaceOfItsFolder, aLinkToNothing, aLinkThroughAFile, aFolder, aPipe,
    aFileWithNoRightToRun,
    aFileInAFolderThatMayNotBeEntered, aLinkIntoAFolderThatMayNotBeEntered

  func make(at path: String) throws {
    let words: [String] =
      switch self {
      case .nothing: ["true"]
      case .aFileInThePlaceOfItsFolder:
        ["sh", "-c", #"rmdir "$(dirname "$1")" && touch "$(dirname "$1")""#, "sh", path]
      // by two links, of which the second alone names what is missing
      case .aLinkToNothing:
        [
          "sh", "-c", #"cd "$(dirname "$1")" && ln -s linked "$1" && ln -s none/deeper linked"#,
          "sh", path,
        ]
      case .aLinkThroughAFile:
        ["sh", "-c", #"cd "$(dirname "$1")" && : > file && ln -s file/tool "$1""#, "sh", path]
      case .aFolder: ["mkdir", path]
      case .aPipe: ["mkfifo", path]
      case .aFileWithNoRightToRun: ["touch", path]
      case .aFileInAFolderThatMayNotBeEntered:
        ["sh", "-c", #"touch "$1" && chmod 0 "$(dirname "$1")""#, "sh", path]
      // by two links: ls -ld would show the first alone, whose own rights say nothing
      case .aLinkIntoAFolderThatMayNotBeEntered:
        [
          "sh", "-c",
          #"cd "$(dirname "$1")" && mkdir -p closed/in && ln -s closed/in linked && ln -s linked/tool "$1" && chmod 0 closed"#,
          "sh", path,
        ]
      }
    try run(words, output: nowhere, errors: .ofThisProcess)
  }

  func said(at path: String, orGive another: String) -> String {
    switch self {
    case .nothing: "is not there: \(another)"
    case .aFileInThePlaceOfItsFolder:
      "cannot be there, as a file stands where that path has a folder: \(another)"
    case .aLinkToNothing:
      "is a link that leads to \(path.dropLast("a tool".count))none/deeper, which is not there: make that, or \(another)"
    case .aLinkThroughAFile:
      "is a link that leads to \(path.dropLast("a tool".count))file/tool, which cannot be there, as a file stands where that path has "
        + "a folder: have the link name another file, or \(another)"
    case .aFolder: "is a folder, not a file: \(another)"
    case .aPipe: "is a device, a pipe or a socket, not a file that runs: \(another)"
    case .aFileWithNoRightToRun:
      "is a file that this process may not run: chmod a+x \(quoted(path)), run as its owner or as root, lets this process run it, "
        + "unless its disk is mounted to run nothing (noexec) or another rule of the system's refuses it, as an access list or one of "
        + "SELinux; or \(another)"
    case .aFileInAFolderThatMayNotBeEntered:
      isBehind(URL(fileURLWithPath: path).deletingLastPathComponent().path, orGive: another)
    case .aLinkIntoAFolderThatMayNotBeEntered:
      isBehind("\(path.dropLast("/a tool".count))/closed", orGive: another)
    }
  }

  private func isBehind(_ closed: String, orGive another: String) -> String {
    "cannot be looked at, as this process may not enter \(closed): give it the right to (ls -ld \(quoted(closed)) shows who has it), or \(another)"
  }

  var isOfAClosedFolder: Bool {
    self == .aFileInAFolderThatMayNotBeEntered || self == .aLinkIntoAFolderThatMayNotBeEntered
  }
}

@Test(arguments: FoundAtThePathOfAProgram.allCases)
func aProgramNamedByItsPathIsRefusedWithWhatIsFoundThere(found: FoundAtThePathOfAProgram) throws {
  if found.isOfAClosedFolder, !isNotRoot {
    try sayAndCancel("root may enter every folder", inTheCase: "\(#function), \(found)") {
      try Test.cancel("\($0)")
    }
  }
  try inFolder { folder in
    try run(["mkdir", "\(folder)/its"], output: nowhere, errors: .ofThisProcess)
    defer { for closed in ["its", "its/closed"] { unsafe chmod("\(folder)/\(closed)", 0o700) } }
    let path = "\(folder)/its/a tool"
    try found.make(at: path)
    #expect(
      refusal { try run([path], output: nowhere, errors: nowhere) }
        == "cannot start \(path): \(path) "
        + found.said(at: path, orGive: "give the path of a file that this process may run"))
    let byItsFolder = "\(folder)/./its/a tool"
    #expect(
      refusal { try run(["./its/a tool"], in: folder, output: nowhere, errors: nowhere) }
        == "cannot start ./its/a tool: \(byItsFolder), ./its/a tool read in the folder it starts in, "
        + found.said(at: byItsFolder, orGive: "give its path from that folder, or from the root"))
  }
}

/// Such a file is most often one whose right to run was forgotten, and "install it" sends its reader away from that. A folder of the
/// name is not told of: nobody meant it as the program.
@Test func aProgramThatIsOnThePathWithNoRightToRunIsRefusedWithItsFile() throws {
  try inFolder { folder in
    for name in ["one", "two", "three/tool"] {
      try run(["mkdir", "-p", "\(folder)/\(name)"], output: nowhere, errors: .ofThisProcess)
    }
    let one = "\(folder)/one/tool"
    let two = "\(folder)/two/tool"
    // by a program, as another thread's start would hold it open where this process wrote it, and Linux starts no such file
    try run(["touch", one], output: nowhere, errors: .ofThisProcess)
    func refused(on path: String) -> Refused? {
      #expect(throws: Refused.self) {
        try run(["tool"], environment: .only(["PATH": path]), output: nowhere, errors: nowhere)
      }
    }
    func start(_ path: String) -> String {
      "cannot start tool: no folder of the PATH holds tool as a file that this process may run (\(path)). "
    }
    let end = ". Or install tool in a folder of the PATH, or add its folder to the PATH"
    let path = "\(folder)/one:\(folder)/three:\(folder)/two:\(folder)/one"
    let ofOne = refused(on: path)
    #expect(
      ofOne?.description
        == start(path)
        + "\(one) is there and was passed over, as this process may not run it: chmod a+x \(quoted(one)), run as "
        + "its owner or as root, lets this process run it, unless its disk is mounted to run nothing (noexec) or another rule of the "
        + "system's refuses it, as an access list or one of SELinux\(end)"
    )
    // a caller that reads it as "not found" would say how the program is installed, and drop the chmod
    #expect(ofOne?.notOnThePath == nil)
    let ofALook = #expect(throws: Refused.self) {
      try programOnPath("tool", environment: .only(["PATH": path]))
    }
    #expect(ofALook?.notOnThePath == nil)
    try Data().write(to: URL(fileURLWithPath: two))
    #expect(
      refused(on: path)?.description
        == start(path)
        + "\(one) and \(two) are there and were passed over, as this process may not run them: chmod a+x "
        + "\(quoted(one)) \(quoted(two)), run as their owner or as root, lets this process run them, unless their disk is "
        + "mounted to run nothing (noexec) or another rule of the system's refuses them, as an access list or one of SELinux\(end)"
    )
    // what the refusal gives to write mends it, also in a shell whose umask leaves nobody else a right, of which +x would take the
    // right to run from all but the owner
    try makeFileThatRuns(one, holding: "#!/bin/sh\necho one\n")
    let status = unsafe chmod(one, 0o644)
    try #require(status == 0)
    let toBeMended = refused(on: path)?.description ?? "none"
    let command = try #require(
      toBeMended.firstMatch(of: #/: (chmod .+?), run as /#)?.output.1, "\(toBeMended)")
    try run(
      ["sh", "-c", "umask 077; \(command)"], output: nowhere, errors: .ofThisProcess)
    let rights = try FileManager.default.attributesOfItem(atPath: one)[.posixPermissions]
    #expect((rights as? NSNumber)?.intValue == 0o755)
    let answered = try answer(["tool"], environment: .only(["PATH": path]))
    #expect(answered == "one")
  }
}

/// "Install it" is wrong where the program may be in a folder that this process may not enter, or where a link to it is left.
@Test(.enabled(if: isNotRoot, "root may enter every folder"))
func aProgramThatIsOnNoPathThatCanBeLookedAtIsRefusedWithWhatHinderedTheLook() throws {
  try inFolder { folder in
    let closed = "\(folder)/closed one"
    defer { unsafe chmod(closed, 0o700) }
    try run(
      [
        "sh", "-c",
        #"cd "$1" && mkdir "closed one" linked through looped noright && : > file && "#
          + #"ln -s ../file/tool through/tool && ln -s gone linked/tool && ln -s tool looped/tool && "#
          + #": > noright/tool && chmod 0 "closed one""#,
        "sh", folder,
      ], output: nowhere, errors: .ofThisProcess)
    let ofClosed =
      "Whether the program is at \(closed)/tool is not known, as this process may not enter \(closed) "
      + "(ls -ld \(quoted(closed)) shows who may): where it is there, give this process the right to enter that folder"
    let ofLinked =
      "\(folder)/linked/tool is a link that leads to \(folder)/linked/gone, which is not there: make that"
    let ofThrough =
      "\(folder)/through/tool is a link that leads to \(folder)/through/../file/tool, which cannot be there, as a file stands where that path "
      + "has a folder: have the link name another file"
    let ofLooped =
      "\(folder)/looped/tool cannot be looked at: Too many levels of symbolic links: see what stands there "
      + "(ls -ld \(folder)/looped/tool shows it)"
    for (path, told) in [
      ("\(closed):/usr/bin", ofClosed), ("\(folder)/linked", ofLinked),
      ("\(folder)/through", ofThrough),
      ("\(folder)/looped", ofLooped),
      ("\(closed):\(folder)/linked:\(closed)", "\(ofClosed). \(ofLinked)"),
    ] {
      let refused = #expect(throws: Refused.self) {
        try programOnPath("tool", environment: .only(["PATH": path]))
      }
      #expect(
        refused?.description
          == "no folder of the PATH holds tool as a file that this process may run (\(path)). \(told). "
          + "Or install tool in a folder of the PATH, or add its folder to the PATH")
      #expect(refused?.notOnThePath?.path == path)
    }
    let beside = #expect(throws: Refused.self) {
      try programOnPath(
        "tool", environment: .only(["PATH": "\(folder)/linked:\(folder)/noright"]))
    }
    let saidOfBoth = beside?.description ?? "none"
    #expect(saidOfBoth.contains(". \(folder)/noright/tool is there and was"), "\(saidOfBoth)")
    #expect(saidOfBoth.contains(". \(ofLinked). Or install"), "\(saidOfBoth)")
    #expect(beside?.notOnThePath == nil)
    // a name that no folder can hold is told of as one that none holds
    let long = String(repeating: "a", count: 300)
    let ofALongName =
      refusal { _ = try programOnPath(long, environment: .only(["PATH": "/usr/bin"])) } ?? "none"
    #expect(
      ofALongName.hasSuffix(" (/usr/bin): install it, or add its folder to the PATH"),
      "\(ofALongName)")
  }
}

/// Its answer is of use only where it is the file that a start with the same words runs, and its refusal that of the start.
@Test func aProgramLookedForIsTheOneThatAStartWithTheSameFolderAndVariablesRuns() throws {
  try inFolder { folder in
    for name in ["sub/bin", "bin"] {
      try run(["mkdir", "-p", "\(folder)/\(name)"], output: nowhere, errors: .ofThisProcess)
      try makeFileThatRuns("\(folder)/\(name)/tool", holding: "#!/bin/sh\necho \"$0\"\n")
    }
    let sub = "\(folder)/sub"
    for (name, its, path) in [
      ("tool", sub, "bin"), ("tool", folder, "bin:/usr/bin"), ("bin/tool", sub, "/usr/bin"),
      ("tool", folder, "\(sub)/bin"),
    ] {
      let environment = ProgramEnvironment.only(["PATH": path])
      let found = try programOnPath(name, in: its, environment: environment)
      let started = try answer([name], in: its, environment: environment)
      let fromTheRoot = started.hasPrefix("/") ? started : "\(its)/\(started)"
      #expect(found == fromTheRoot)
    }
    let ofAStart: [(name: String, folder: String?, environment: ProgramEnvironment)] = [
      ("tool", "\(folder)/none", .ofThisProcess()), ("tool", "", .ofThisProcess()),
      ("tool", sub, .only(["PATH": "/usr/bin"])), ("tool", sub, .only([:])),
      ("./none", sub, .ofThisProcess()),
    ]
    for (name, its, environment) in ofAStart {
      let refused = #expect(throws: Refused.self) {
        try programOnPath(name, in: its, environment: environment)
      }
      let start = #expect(throws: Refused.self) {
        try run([name], in: its, environment: environment, output: nowhere, errors: nowhere)
      }
      #expect(start?.description == "cannot start \(name): \(refused?.description ?? "none")")
      #expect(start?.notOnThePath == refused?.notOnThePath)
    }
    // the system would end the name there, and start another program
    #expect(
      refusal { _ = try programOnPath("tool\0x", in: sub) }
        == refusal { try run(["tool\0x"], in: sub, output: nowhere, errors: nowhere) })
  }
}

/// As one that another user is given in a shell of root's: the first name of the path cannot be looked at there, so none on the way to it
/// is the closed one. Linux gives the path of such a folder, and macOS none.
@Test(
  .enabled(if: isNotRoot, "root may enter every folder"),
  arguments: saidOfAProgramInAClosedFolderWithNoPath
    + saidOfAFileOrAFolderInAClosedFolderWithNoPath)
func aPathReadInAFolderThatMayItselfNotBeEnteredIsRefusedWithThatFolder(
  use: PathReadInItsFolder, saidWithNoPath: String
) throws {
  try inFolder { folder in
    let closed = "\(folder)/closed"
    defer { unsafe chmod(closed, 0o700) }
    let text = try textInOneLog(
      of: [
        "sh", "-c", #"mkdir "$1" && cd "$1" && pwd -P && chmod 0 "$1" && shift && exec "$@""#, "sh",
        closed,
      ] + (try testProgram(in: .namesAPathThatIsReadInTheFolderItRunsIn(of: use))))
    let its = String(text.prefix { $0 != "\n" })
    #if os(Linux)
      let mayNotEnterIt =
        "this process may not enter \(its): give it the right to (ls -ld \(its) shows who has it), or"
      func ofAPath(_ path: String) -> String {
        "\(its)/\(path), \(path) read in the folder it starts in, cannot be looked at, as \(mayNotEnterIt) give its path from that folder, "
          + "or from the root"
      }
      let said =
        switch use {
        case .program: "refused: cannot start ./tool: \(ofAPath("./tool"))"
        case .programOfBin: "refused: cannot start bin/sh -c exit 0: \(ofAPath("bin/sh"))"
        case .output:
          "refused: \(endingAtOnce) or open output: Permission denied: it is the file of its output that cannot be opened: "
            + "\(mayNotEnterIt), in the code of this call, give output: another file"
        case .folder:
          "refused: \(endingAtOnce): the folder folder it is to start in cannot be looked at, as \(mayNotEnterIt), in the code of this call, give in: another folder"
        default:
          "refused: \(endingAtOnce): no folder of the PATH holds sh as a file that this process may run (bin). Whether the program is "
            + "at \(its)/bin/sh is not known, as this process may not enter \(its) (ls -ld \(its) shows who may): where it is there, "
            + "give this process the right to enter that folder. Or install sh in a folder of the PATH, or add its folder to the PATH"
        }
    #else
      let said = saidWithNoPath
    #endif
    #expect(text == "\(its)\n\(said)\ncleaned up")
  }
}

/// By two links, the first of which names the second.
@Test(.enabled(if: isNotRoot, "root may enter every folder"))
func anOutputThatLinksToNothingIsNamedWithTheFolderToMakeThoughOneAboveMayNotBeEntered() throws {
  try inFolder { folder in
    let above = "\(folder)/above"
    defer { unsafe chmod(above, 0o700) }
    let text = try textInOneLog(
      of: [
        "sh", "-c",
        #"mkdir -p "$1/own" && cd "$1/own" && pwd -P && ln -s second dangling && ln -s none/deeper/output second && "#
          + #"chmod 0 "$1" && shift && exec "$@""#,
        "sh", above,
      ]
        + (try testProgram(
          in: .namesAPathThatIsReadInTheFolderItRunsIn(of: .outputByALinkToNothing))))
    let its = String(text.prefix { $0 != "\n" })
    #if os(Linux)
      #expect(
        text.contains(
          ", as by mkdir -p \(its)/none/deeper, or, in the code of this call, give output: another file"
        ),
        "\(text)")
    #else
      // which gives no path of that folder
      #expect(text == "\(its)\nrefused: \(notOpened("dangling", as: "output"))\ncleaned up")
    #endif
  }
}

/// By an entry of the PATH, by an empty one and by its own path.
@Test func aProgramOfThisProcesssFolderIsNamedByItsPathFromTheRoot() throws {
  try inFolder { folder in
    let text = try textInOneLog(
      of: ["sh", "-c", #"cd "$1" && pwd -P && shift && "# + withProgramsOfItsOwn, "sh", folder]
        + (try testProgram(
          in: .namesAPathThatIsReadInTheFolderItRunsIn(of: .programOnPathThatIsThere))))
    let its = String(text.prefix { $0 != "\n" })
    #expect(
      text
        == "\(its)\nit is \(its)/folder/true\nit is \(its)/./true\nit is \(its)/folder/true\nthe work went on\ncleaned up"
    )
  }
}

#if os(Linux)
  /// The system runs the file that such a link stands for, which has no path any more.
  @Test func aProgramWhoseFileWasRemovedStartsByTheLinkThatAProcessOfItHasInProc() throws {
    try inFolder { folder in
      let itsFile = "\(folder)/sleep"
      try run(["cp", try programOnPath("sleep"), itsFile], output: nowhere, errors: nowhere)
      let program = try Running(
        [itsFile, "\(secondsThatAProgramRuns)"], output: nowhere, errors: nowhere)
      let pid = program.pid
      try FileManager.default.removeItem(atPath: itsFile)
      let itsEnd = try attempt(["/proc/\(pid)/exe", "0"]).end
      #expect(itsEnd == .exited(0))
      let endByNow = try program.howItEnded()
      #expect(endByNow == nil)
    }
  }
#endif

/// By an entry of the PATH and by an empty one. The interpreter would take the last, given its name alone, for an option.
@Test func aScriptIsStartedByThePathThatItIsFoundByWhichIsNotMadeOneFromTheRoot() throws {
  try inFolder { folder in
    try run(["mkdir", "\(folder)/bin"], output: nowhere, errors: nowhere)
    for tool in ["bin/tool", "tool", "-tool"] {
      try makeFileThatRuns("\(folder)/\(tool)", holding: "#!/bin/sh\necho \"$0\"\n")
    }
    for (path, name, itsPath) in [
      ("bin:", "tool", "bin/tool"), (":bin", "tool", "./tool"), ("", "-tool", "./-tool"),
    ] {
      let answered = try answer([name], in: folder, environment: .only(["PATH": path]))
      #expect(answered == itsPath)
    }
  }
}

@Test func aFolderOfTheProgramsNameOnThePathIsPassedOver() throws {
  try inFolder { folder in
    try FileManager.default.createDirectory(
      atPath: "\(folder)/first/true", withIntermediateDirectories: true)
    let path = "\(folder)/first:\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")"
    try run(
      ["true"], environment: .ofThisProcess(adding: ["PATH": path]), output: .ofThisProcess,
      errors: .ofThisProcess)
  }
}

/// What each of the five gives of a program in both of its forms, the one that says whose the program is behind the other. `run` has it
/// print into `output`.
private func givenByEachOfTheFive(
  of words: [String], reading input: String, into output: String
) throws -> [String] {
  func written() throws -> String { try String(contentsOfFile: output, encoding: .utf8) }
  let bound = timeThatOnlyAFaultTakes
  try run(words, input: input, output: .file(output), errors: .ofThisProcess)
  let byRun = try written()
  try run(
    words, input: input, output: .file(output), errors: .ofThisProcess, stoppingAfter: bound,
    atASignal: .runsAsCleanup)
  let byRunMarked = try written()
  return [
    byRun, byRunMarked,
    try attempt(words, input: input).output,
    try attempt(words, input: input, stoppingAfter: bound, atASignal: .runsAsCleanup).output,
    String(decoding: try attemptInBytes(words, input: input).output, as: UTF8.self),
    String(
      decoding: try attemptInBytes(
        words, input: input, stoppingAfter: bound, atASignal: .runsAsCleanup
      ).output, as: UTF8.self),
    try attemptInOneLog(words, input: input).log,
    try attemptInOneLog(words, input: input, stoppingAfter: bound, atASignal: .runsAsCleanup).log,
    try answer(words, input: input),
    try answer(words, input: input, stoppingAfter: bound, atASignal: .runsAsCleanup),
  ]
}

@Test func eachCallThatRunsAProgramToItsEndHasItReadTheFileOfItsInput() throws {
  try inFolder { folder in
    let names = "\(folder)/names"
    try Data("a name\0another".utf8).write(to: URL(fileURLWithPath: names))
    let given = try givenByEachOfTheFive(of: ["cat"], reading: names, into: "\(folder)/output")
    #expect(given == Array(repeating: "a name\0another", count: 10))
  }
}

/// This process's own input is a file that holds a text, which the program is not given.
@Test func eachCallThatNamesNoInputHasItsProgramReadNothing() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        try inFolder { folder in
          let (own, output) = ("\(folder)/own", "\(folder)/output")
          try Data("of this process".utf8).write(to: URL(fileURLWithPath: own))
          dup2(unsafe open(own, O_RDONLY), 0)
          try run(["cat"], output: .file(output), errors: .ofThisProcess)
          let byRun = try String(contentsOfFile: output, encoding: .utf8)
          #expect(byRun == "")
          for call in CallThatGivesText.allCases {
            let given = try call.texts(of: ["cat"])
            #expect(given.joined() == "", "\(call)")
          }
          let ofItsOwn = try answer(["cat"], input: own)
          #expect(ofItsOwn == "of this process")
        }
      })
  }
}

/// In the words of the start of `Running`, which is given it, and before anything is started.
@Test func anInputThatIsNotThereIsRefusedByEachCallAsByTheStartOfRunning() throws {
  try inFolder { folder in
    let (none, started) = ("\(folder)/none", "\(folder)/started")
    let words = ["touch", started]
    let byRunning = try #require(
      refusal { _ = try Running(words, input: none, output: nowhere, errors: nowhere) })
    #expect(byRunning.contains("it is the file of its input that cannot be opened"), "\(byRunning)")
    let byTheFive = [
      refusal { try run(words, input: none, output: nowhere, errors: nowhere) },
      refusal { _ = try attempt(words, input: none) },
      refusal { _ = try attemptInBytes(words, input: none) },
      refusal { _ = try attemptInOneLog(words, input: none) },
      refusal { _ = try answer(words, input: none) },
    ]
    #expect(byTheFive == Array(repeating: byRunning, count: 5))
    #expect(!FileManager.default.fileExists(atPath: started))
  }
}

@Test func aProgramReadsTheFileGivenAsItsInput() throws {
  try inFolder { folder in
    let input = "\(folder)/input"
    let output = "\(folder)/output"
    try Data("given\n".utf8).write(to: URL(fileURLWithPath: input))
    // bounded: a program that read this process's input instead could wait on it
    let ended = end(
      of: try Running(["cat"], input: input, output: .file(output), errors: .ofThisProcess).wait(
        upTo: timeThatOnlyAFaultTakes))
    #expect(ended == .exited(0))
    let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
    #expect(textOfOutput == "given\n")
  }
}

@Test(arguments: [(9, ""), (10, " and 1 more word"), (11, " and 2 more words")])
func aRefusalNamesAProgramsFirstTwelveWordsAndCountsTheRest(last: Int, rest: String) {
  let words = ["sh", "-c", "exit 1"] + (1...last).map(String.init)
  let refused = #expect(throws: Refused.self) {
    try run(words, output: .ofThisProcess, errors: .ofThisProcess)
  }
  #expect(
    refused?.description == "sh -c exit 1 1 2 3 4 5 6 7 8 9\(rest) ended with exit status 1")
}

/// A script given to a shell may be of any length, and so may the refusal of its end be then. The letter is of two bytes, and the
/// word's first byte has the 400 end inside one.
@Test func aRefusalShowsTheBeginningOfALongWordAndItsLength() {
  let long = "#" + String(repeating: "\u{e9}", count: 50_000)
  let beginning = "#" + String(repeating: "\u{e9}", count: 199)
  let refused = #expect(throws: Refused.self) {
    try run(["sh", "-c", "exit 1", long, "last"], output: nowhere, errors: .ofThisProcess)
  }
  #expect(
    refused?.description
      == "sh -c exit 1 \(beginning)… (100001 bytes) last ended with exit status 1")
  // so is the program's own name, as where a whole script was given in its place
  let name = String(repeating: "x", count: 5_000)
  func shown(_ beginning: String) -> String {
    "\(beginning)\(String(repeating: "x", count: 400 - beginning.count))… (\(5_000 + beginning.count) bytes)"
  }
  #expect(
    refusal { _ = try programOnPath(name, environment: .only(["PATH": "/bin"])) }
      == "no folder of the PATH holds \(shown("")) (/bin): install it, or add its folder to the PATH"
  )
  let withNoPATH = refusal { _ = try programOnPath(name, environment: .only([:])) } ?? "none"
  #expect(withNoPATH.contains("no PATH to look for \(shown("")) on: "), "\(withNoPATH)")
  #expect(
    refusal { _ = try programOnPath("/\(name)") }
      == "\(shown("/")) cannot be looked at: File name too long: give the path of a file that this process may run"
  )
  #expect(
    refusal { _ = try programOnPath("./\(name)", in: "/usr") }
      == "\(shown("/usr/./")), \(shown("./")) read in the folder it starts in, cannot be looked at: File name too long: give its path from that folder, or "
      + "from the root")
  // one that is shown whole says no length
  let whole = String(repeating: "\u{e9}", count: 200)
  #expect(Running.firstWords(of: ["echo", whole]) == "echo \(whole)")
}

@Test func aFileOfTheProgramsNameThatCannotRunIsPassedOver() throws {
  try inFolder { folder in
    try run(
      ["sh", "-c", #"mkdir "$1"; echo 'exit 3' > "$1/true""#, "sh", "\(folder)/first"],
      output: .ofThisProcess, errors: .ofThisProcess)
    let path = "\(folder)/first:\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")"
    try run(
      ["true"], environment: .ofThisProcess(adding: ["PATH": path]), output: .ofThisProcess,
      errors: .ofThisProcess)
  }
}

@Test func aProgramLetGoOfIsEndedAtOnce() throws {
  let began = ContinuousClock.now
  _ = try Running(
    sleeping, output: nowhere, errors: nowhere, endingWithin: timeThatOnlyAFaultTakes
  ).wait(upTo: .milliseconds(100))
  // one that is not asked to end is killed after those seconds, or runs to its own end, and both take longer
  #expect(ContinuousClock.now - began < timeThatOnlyAFaultTakes)
}

/// Another process of the group ignores it too, and would run on where the program alone were killed.
@Test func aProgramLetGoOfThatIgnoresTheSignalIsKilledWithItsGroup() throws {
  try inFolder { folder in
    let (pid, beside) = ("\(folder)/pid", "\(folder)/beside")
    do {
      let script = #"""
        trap '' TERM; (\#(runningInAShell)) &
        echo $! > "$2"; echo $$ > "$1.part"; mv "$1.part" "$1"
        \#(runningInAShell)
        """#
      let running = try Running(
        ["sh", "-c", script, "sh", pid, beside], output: nowhere, errors: nowhere)
      try waitForFile(pid)
      _ = consume running
    }
    for process in [try processNamed(in: pid), try processNamed(in: beside)] {
      #expect(try hasEndedOrIsKilled(process))
    }
  }
}

@Test func aWaitOfNoTimeAnswersTheEndOfAProgramThatEnded() throws {
  let ended = try Running(["sh", "-c", "exit 4"], output: .ofThisProcess, errors: .ofThisProcess)
  // looked at until it has ended, which leaves its end to the wait
  let endThere = try endOnceThere(of: ended)
  try #require(endThere == .exited(4))
  let itsEnd = end(of: try ended.wait(upTo: .zero))
  #expect(itsEnd == .exited(4))
}

/// What an earlier run left in a log of a fixed name was read as the later one's.
@Test func anOutputFileHoldsWhatTheLastProgramPrintedAlone() throws {
  try inFolder { folder in
    let log = "\(folder)/log"
    for word in ["first run", "last"] {
      let script = "echo \(word); echo its error >&2"
      let end = try Running(["sh", "-c", script], output: .file(log), errors: .file(log)).wait(
        stoppingAfter: programTimeBound)
      #expect(end == .exited(0))
    }
    let textOfLog = try String(contentsOfFile: log, encoding: .utf8)
    #expect(textOfLog == "last\nits error\n")
  }
}

/// The start is another process's, which has a folder of its own: this one's is the package's.
@Test func aFileNotNamedFromTheRootIsReadInTheFolderOfTheProcessThatStartsNotInTheProgramsOwn()
  throws
{
  try inFolder { folder in
    try Data("given\n".utf8).write(to: URL(fileURLWithPath: "\(folder)/input"))
    let text = try textInOneLog(
      of: try testProgram(in: .namesFilesInItsOwnFolderForAProgramInAnother), in: folder)
    #expect(text == "the program ended with exit status 0\nthe work went on\ncleaned up")
    let textOfOutput = try String(contentsOfFile: "\(folder)/output", encoding: .utf8)
    #expect(textOfOutput == "given\n")
    let textOfErrors = try String(contentsOfFile: "\(folder)/errors", encoding: .utf8)
    #expect(textOfErrors == "error\n")
    let filesOfAnother = try FileManager.default.contentsOfDirectory(atPath: "\(folder)/another")
    #expect(filesOfAnother == ["own"])
  }
}

#if os(Linux)
  /// What a refusal says after the system's words, of the program's file, `path` as a shell reads it.
  private func causesOfABusyFile(at path: String) -> String {
    "Linux starts no program while a process holds its file open for writing, or that of the interpreter which a "
      + "script's first line names. fuser -v \(path) (of the package psmisc on Debian and Ubuntu) "
      + "shows the process as long as it holds the file; where it shows none, run it as root, as another user's is "
      + "shown to root alone; where it shows root none either and the program is a script, give it the "
      + "interpreter's path; where it shows none for that either, no process holds it now: start again, and where "
      + "that is refused too, the holder is the process that starts it, or a program that one started, and ends "
      + "with it. This library does not know which process it is. The most "
      + "frequent first: the program that writes the file, or what that left running, has not ended: wait for its end "
      + "before this start. Or this process has the file open: close it before this start. Or a process that was made, by "
      + "another way than a start of this library, while this process had the file open for writing has it open too: in the "
      + "code of this process, have a program write the file, as in try run([\"cp\", from, to], output: …, errors: …), to a path where no file is, as "
      + "one that is there stays held as long as that process has it open"
  }

  /// Written by a program, so that the test's process holds it only where the test opens it.
  private func scriptWrittenByAProgram(in folder: String) throws -> String {
    let script = "\(folder)/tool"
    try run(
      ["sh", "-c", #"printf '#!/bin/sh\n' > "$1"; chmod +x "$1""#, "sh", script],
      output: .ofThisProcess, errors: .ofThisProcess)
    return script
  }

  /// In a process of its own, as one that another test makes meanwhile would have the file open too.
  @Test func aProgramWhoseFileThisProcessHoldsOpenForWritingIsRefusedWithTheCauseAndTheFix() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          try inFolder { folder in
            let tool = try scriptWrittenByAProgram(in: folder)
            let held = unsafe open(tool, O_WRONLY)
            try #require(held != -1)
            let onThePath = ProgramEnvironment.ofThisProcess(adding: ["PATH": folder])
            let found = #expect(throws: Refused.self) {
              try run(
                ["tool"], environment: onThePath, output: .ofThisProcess, errors: .ofThisProcess)
            }
            #expect(
              found?.description
                == "cannot start tool: Text file busy: \(causesOfABusyFile(at: quoted(tool)))")
            // the system reads the path in the folder the program starts in, and who runs fuser is in another
            let inItsFolder = #expect(throws: Refused.self) {
              try run(["./tool"], in: folder, output: .ofThisProcess, errors: .ofThisProcess)
            }
            #expect(
              inItsFolder?.description
                == "cannot start ./tool in \(folder): Text file busy: \(causesOfABusyFile(at: quoted("\(folder)/./tool")))"
            )
            // its output goes into a file of the library's own, of which its caller knows nothing
            let attempted = #expect(throws: Refused.self) {
              try attempt(["tool"], environment: onThePath)
            }
            #expect(attempted?.description == found?.description)
            close(held)
            try run(
              ["tool"], environment: onThePath, output: .ofThisProcess, errors: .ofThisProcess)
          }
        })
    }
  }

  /// The start opens the file for the program that writes it, so this process never has it open.
  @Test func aProgramThatAnotherStillWritesIsRefusedWithThatCauseUntilTheOtherHasEnded() throws {
    try inFolder { folder in
      let tool = "\(folder)/tool"
      let writing = try Running(
        [
          "sh", "-c",
          #"echo '#!/bin/sh'; chmod +x "$1"; : > "$2.ready"; "#
            + holdingInAShell(untilThereIs: #""$2.may-end""#),
          "sh", tool, "\(folder)/file",
        ], output: .file(tool), errors: nowhere)
      try waitForFile("\(folder)/file.ready")
      let refused = #expect(throws: Refused.self) {
        try run([tool], output: .ofThisProcess, errors: .ofThisProcess)
      }
      #expect(
        refused?.description
          == "cannot start \(tool): Text file busy: \(causesOfABusyFile(at: quoted(tool)))")
      try Data().write(to: URL(fileURLWithPath: "\(folder)/file.may-end"))
      let itsEnd = try writing.wait(stoppingAfter: timeThatOnlyAFaultTakes)
      #expect(itsEnd == .exited(0))
      try run([tool], output: .ofThisProcess, errors: .ofThisProcess)
    }
  }

  /// As the process of an exit test holds what the tests write while it is made. In a process of its own, as the one
  /// above.
  @Test func aProgramWhoseFileAProcessMadeMeanwhileHoldsOpenIsRefusedUntilThatHasEnded() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          try inFolder { folder in
            let tool = try scriptWrittenByAProgram(in: folder)
            let held = unsafe open(tool, O_WRONLY)
            try #require(held != -1)
            let argv = unsafe [strdup("sleep"), strdup("\(secondsThatAProgramRuns)"), nil]
            defer { for unsafe word in unsafe argv { unsafe free(word) } }
            var holder = pid_t()
            let status = unsafe posix_spawn(
              &holder, try programOnPath("sleep"), nil, nil, argv, nil)
            close(held)
            try #require(status == 0)
            let refused = #expect(throws: Refused.self) {
              try run([tool], output: .ofThisProcess, errors: .ofThisProcess)
            }
            #expect(
              refused?.description
                == "cannot start \(tool): Text file busy: \(causesOfABusyFile(at: quoted(tool)))")
            kill(holder, SIGKILL)
            #expect(waitpid(holder, nil, 0) == holder)
            try run([tool], output: .ofThisProcess, errors: .ofThisProcess)
          }
        })
    }
  }

  @Test(arguments: [true, false])
  func aProgramGivenAProgramThatRunsAsItsOutputOrItsErrorsIsRefusedWithThatCause(
    isItsOutput: Bool
  ) throws {
    try inFolder { folder in
      // of its own name, as one program may be many by the name it is started by
      let running = "\(folder)/sleep"
      try run(
        ["cp", try programOnPath("sleep"), running], output: .ofThisProcess, errors: .ofThisProcess)
      let program = try Running(
        [running, "\(secondsThatAProgramRuns)"], output: nowhere, errors: nowhere)
      let refused = #expect(throws: Refused.self) {
        try run(
          ["true"], output: isItsOutput ? .file(running) : .ofThisProcess,
          errors: isItsOutput ? .ofThisProcess : .file(running))
      }
      #expect(
        refused?.description
          == "cannot start true or open \(running): Text file busy: "
          + programThatRuns(
            asIts: isItsOutput ? "output" : "errors", asAShellReadsIt: quoted(running)))
      let endByNow = try program.howItEnded()
      #expect(endByNow == nil)
    }
  }

  /// The errors go to a file that cannot be run, which gives no such status. In a process of its own, whose folder is the
  /// one that the path is read in.
  @Test func thePathInACommandOfARefusalIsReadAsOneWordByAShell() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          try inFolder { folder in
            let apart = "\(folder)/it's here"
            try FileManager.default.createDirectory(
              atPath: apart, withIntermediateDirectories: false)
            for name in ["sleep", "true"] {
              try run(
                ["cp", try programOnPath(name), "\(apart)/\(name)"], output: .ofThisProcess,
                errors: .ofThisProcess)
            }
            let program = try Running(
              ["\(apart)/sleep", "\(secondsThatAProgramRuns)"], output: nowhere, errors: nowhere)
            try #require(FileManager.default.changeCurrentDirectoryPath(apart))
            let here = FileManager.default.currentDirectoryPath
            let refused = #expect(throws: Refused.self) {
              try run(["./true"], output: .file("sleep"), errors: .file("log"))
            }
            #expect(
              refused?.description
                == "cannot start ./true or open sleep: Text file busy: "
                + programThatRuns(asIts: "output", asAShellReadsIt: quoted("\(here)/sleep")))
            let answered = try answer(["sh", "-c", "echo \(quoted("\(here)/sleep"))"])
            #expect(answered == "\(here)/sleep")
            let endByNow = try program.howItEnded()
            #expect(endByNow == nil)
            let held = unsafe open("true", O_WRONLY)
            try #require(held != -1)
            let ofTheProgram = #expect(throws: Refused.self) {
              try run(["./true"], output: .file("log"), errors: .file("log"))
            }
            #expect(
              ofTheProgram?.description
                == "cannot start ./true: Text file busy: \(causesOfABusyFile(at: quoted("\(here)/./true")))"
            )
          }
        })
    }
  }

  private func programThatRuns(asIts use: String, asAShellReadsIt path: String) -> String {
    "it is the file of its \(use) that cannot be opened: that is a program that runs, which fuser -v \(path) (of the package psmisc on Debian and Ubuntu) shows: end that "
      + "program first, or, in the code of this call, give \(use): another file"
  }
#endif

/// The seconds of a wait before it are not taken off its bound, nor told in the end. A machine that is held only makes the
/// time longer.
@Test func theBoundOfAWaitCountsFromThatCallAlsoWhereTheProgramWasWaitedForBefore() throws {
  let program = try Running(
    sleeping, output: nowhere, errors: nowhere, endingWithin: timeThatOnlyAFaultTakes)
  switch try program.wait(upTo: .seconds(1)) {
  case .ended(let end):
    Issue.record(
      "wait(upTo: .seconds(1)) gave the end \(end) of \(Running.firstWords(of: sleeping)), and is to give the program back, as that runs on"
    )
  case .running(let still):
    let began = ContinuousClock.now
    let itsEnd = try still.wait(stoppingAfter: .seconds(1))
    #expect(itsEnd == stopAfter1Second)
    #expect(ContinuousClock.now - began >= .seconds(1))
  }
}

/// Whoever writes the end and nothing else has said by it what may still run. The words are whole here, as the version's message
/// gives them.
@Test func theWordsOfAStopSayTheBoundWhetherItWasKilledWhatMayStillRunAndWhatToDo() {
  func said(_ stop: Stop) -> String {
    let said = "\(End.stoppedByThisProcess(stop))"
    recordWhereANameWithAColonEndsASentence(of: said)
    return said
  }
  let (past, byTheCaller) = ("its stop past its bound of 0.5 s", "its stop by its caller")
  let asked = ": \(isAskedAlone)"
  let half = Duration.milliseconds(500)
  #expect(said(Stop(after: half, isKilled: false)) == past + asked + saidOfItsBound)
  #expect(said(Stop(after: half, isKilled: true)) == "\(past): \(isKilled)\(saidOfItsBound)")
  #expect(said(Stop(after: nil, isKilled: false)) == byTheCaller + asked)
  // its mend is the call's to say, which knows what the program wrote into
  #expect(
    said(Stop(after: nil, isKilled: false, outputBoundPassed: 64))
      == "its stop past its bound of 64 bytes: \(isAskedAlone)")
  #expect(said(Stop(after: nil, isKilled: true)) == "\(byTheCaller): \(isKilled)")
  let known = MayStillRun(
    program: 12,
    groups: [.init(number: 12), .init(number: 34), .init(number: 56, isOfAnotherUser: true)])
  let isThere =
    "The process groups 12, 34 were still there 10 s after the SIGKILL: look at them with ps -eo pgid,pid,ppid,stat,user,args | awk "
    + "'$1 == 12 || $1 == 34', where one whose stat begins with D (U on macOS) waits for the system, as for a disk or a folder of the "
    + "network, and is over once that answers; and the process group 56 runs as another user, so that this process may not end it: run "
    + "kill -s TERM -- -56 as that user or as root"
  #expect("\(known)" == isThere)
  #expect(
    said(Stop(after: nil, isKilled: true, mayStillRun: known))
      == "\(byTheCaller): \(isKilled). \(isThere)")
  // all that is left of its own group: it was sent nothing, or what it was sent did not reach that
  let ofAnotherUser = MayStillRun(program: 12, groups: [.init(number: 12, isOfAnotherUser: true)])
  #expect(
    said(Stop(after: nil, isKilled: false, mayStillRun: ofAnotherUser))
      == "\(byTheCaller): it was to end, and was not killed, as what is left of it runs as another user. \(ofAnotherUser)"
  )
  let notKnown = MayStillRun(
    program: 12,
    notKnown: .init(
      why: "no file was left to open", mend: "Close files that this process holds open"))
  // what mends the cause stands behind the one sentence, for whoever prints the value beside a failure of their own
  #expect(
    "\(notKnown)" == whatItStartedIsNotKnown(of: "12")
      + ". Close files that this process holds open")
  #expect(
    said(Stop(after: half, isKilled: false, mayStillRun: notKnown))
      == "\(past)\(asked)\(saidOfItsBound). \(whatItStartedIsNotKnown(of: "12")). Close files that this process holds open"
  )
  let both = MayStillRun(program: 12, groups: [.init(number: 34)], notKnown: notKnown.notKnown)
  let itsGroup =
    "The process group 34 was still there 10 s after the SIGKILL: look at it with ps -eo pgid,pid,ppid,stat,user,args | awk "
    + "'$1 == 34', where one whose stat begins with D (U on macOS) waits for the system, as for a disk or a folder of the network, and "
    + "is over once that answers"
  let theRest = "\(notKnown)".dropFirst("What".count)
  #expect("\(both)" == "\(itsGroup); and what\(theRest)")
  // a caller may make one that says nothing
  #expect("\(MayStillRun(program: 12))" == "Nothing of the program 12 is known to run still")
  #expect("\(MayStillRun(program: nil))" == "Nothing of the program is known to run still")
}

/// For the callers of a library that starts programs for them: they have none of these arguments to give. The description is made of
/// the same words, and still has the advice.
@Test(arguments: [
  Stop(after: .seconds(60), isKilled: false),
  Stop(after: nil, isKilled: false, outputBoundPassed: 64),
  Stop(after: .seconds(60), isKilled: true),
  Stop(after: nil, isKilled: true),
  Stop(
    after: .seconds(60), isKilled: true,
    mayStillRun: MayStillRun(
      program: 12, groups: [.init(number: 12), .init(number: 56, isOfAnotherUser: true)],
      notKnown: .init(
        why: "no file was left to open", mend: "Close files that this process holds open"))),
  Stop(
    after: nil, isKilled: false, mayStillRun: MayStillRun(program: 12, isEndTakenElsewhere: true)),
])
func whatHappenedToAStoppedProgramNamesNoArgumentAndHoldsWhatMayStillRun(stop: Stop) throws {
  let (said, whole) = (stop.whatHappened, "\(stop)")
  let nameOfAnArgument =
    /\b(?:atASignal|endingWithin|environment|in|outputUpTo|stoppingAfter|upTo):/
  #expect(said.firstMatch(of: nameOfAnArgument) == nil, "\(said)")
  let still = stop.mayStillRun.map { ". \($0)" } ?? ""
  #expect(said.hasSuffix(still), "\(said)")
  // the advice stands before what may still run, and nothing else differs
  let happened = said.dropLast(still.count)
  let advice =
    (stop.isKilled
      ? ". What gives a program longer to clean up once it is asked to end is endingWithin: at its start by Running"
      : "") + (stop.after == nil ? "" : saidOfItsBound)
  #expect(whole == "\(happened)\(advice)\(still)")
  let (its, killed) = (
    stop.after.map { _ in "its stop past its bound of 60 s: " }
      ?? stop.outputBoundPassed.map { "its stop past its bound of \($0) bytes: " }
      ?? "its stop by its caller: ",
    "it, or a process of its group, was killed with its cleanup undone, so what that was to remove or to end may be left"
  )
  #expect(happened == its + (stop.isKilled ? killed : isAskedAlone))
  #expect(End.stoppedByThisProcess(stop).whatHappened == said)
}

/// Nothing of the words of such an end advises. The first is had of what `run` throws, as README.md says.
@Test func whatHappenedToAProgramThatEndedByItselfIsItsEndsDescription() throws {
  let refused = #expect(throws: Refused.self) {
    try run(["sh", "-c", "exit 3"], output: nowhere, errors: nowhere)
  }
  #expect(refused?.end?.whatHappened == "exit status 3")
  #expect(End.exited(0).whatHappened == "exit status 0")
  #expect(End.signaled(SIGKILL).whatHappened == "signal 9 (SIGKILL)")
}

/// For a caller that throws one of its own, whose reader looks at `mayStillRun` alone: nothing that the stop says of it is lost.
@Test func aRefusalThatACallerMakesHasWhatMayStillRunByTheStopUnlessItIsGivenAnother() {
  let (ofTheStop, another) = (
    MayStillRun(program: 12, groups: [.init(number: 12)]),
    MayStillRun(program: 34, groups: [.init(number: 34)])
  )
  let stop = End.stoppedByThisProcess(Stop(after: nil, isKilled: true, mayStillRun: ofTheStop))
  #expect(Refused("no build", end: stop).mayStillRun == ofTheStop)
  #expect(Refused("no build", end: stop, mayStillRun: another).mayStillRun == another)
  #expect(Refused("no build", end: .exited(1), mayStillRun: another).mayStillRun == another)
  let plain = Refused("no build")
  #expect("\(plain)" == "no build")
  #expect(plain.end == nil)
  #expect(plain.mayStillRun == nil)
}

/// The sh of Debian takes no "kill -TERM -- -56", as bash does.
@Test(arguments: ["sh", "bash"])
func theCommandThatEndsAGroupOfAnotherUserIsOneThatEachShellTakes(shell: String) throws {
  // it leads its group, and stands for one that runs as the user who gives the command
  let program = try Running(
    sleeping, output: nowhere, errors: nowhere, endingWithin: timeThatOnlyAFaultTakes)
  let left = MayStillRun(
    program: nil, groups: [.init(number: program.pid, isOfAnotherUser: true)])
  let command = try #require(
    "\(left)".firstMatch(of: /run (kill .+) as that user/)?.output.1, "\(left)")
  try run([shell, "-c", String(command)], output: nowhere, errors: .ofThisProcess)
  let itsEnd = try program.wait(stoppingAfter: timeThatOnlyAFaultTakes)
  #expect(itsEnd == .signaled(SIGTERM))
}

/// Each is refused with the call to write. A wait consumes the program, so it is ended by the refusal.
@Test func aBoundOf0AndATimeBelow0AreRefusedWithWhatToWrite() throws {
  func started() throws -> Running { try Running(sleeping, output: nowhere, errors: nowhere) }
  let ended = "The program is ended by this refusal, as one that is let go of is"
  for (bound, said) in [(Duration.zero, "0 s"), (.seconds(-1), "-1 s")] {
    var pid: Int32 = 0
    let refused = refusal {
      let program = try started()
      pid = program.pid
      _ = try program.wait(stoppingAfter: bound)
    }
    #expect(
      refused
        == "wait(stoppingAfter:) was given \(said) for sleep \(secondsThatAProgramRuns): write end() in its place, which asks the program to end now and gives "
        + "its end, and ends what one that has ended left in its group; or wait(upTo: .zero), which gives up one that has ended and "
        + "leaves running what it started; or give a bound above 0. \(ended)")
    #expect(try !isRunning(pid))
    let notStarted =
      "cannot start sleep \(secondsThatAProgramRuns): stoppingAfter: is \(said), and a bound is above 0: give the time that the program may run for, or start "
      + "it by Running and end it now by end()"
    #expect(
      refusal { try run(sleeping, output: nowhere, errors: nowhere, stoppingAfter: bound) }
        == notStarted)
    #expect(refusal { _ = try attempt(sleeping, stoppingAfter: bound) } == notStarted)
    #expect(refusal { _ = try attemptInBytes(sleeping, stoppingAfter: bound) } == notStarted)
    #expect(refusal { _ = try attemptInOneLog(sleeping, stoppingAfter: bound) } == notStarted)
    #expect(refusal { _ = try answer(sleeping, stoppingAfter: bound) } == notStarted)
  }
  #expect(
    refusal { _ = try started().wait(upTo: .milliseconds(-500)) }
      == "wait(upTo:) was given -0.5 s for sleep \(secondsThatAProgramRuns), and a time is 0 or more: write .zero for a look that holds for nothing, as by "
      + "max(.zero, …) of what is left of a time. \(ended)")
  #expect(
    refusal {
      _ = try Running(sleeping, output: nowhere, errors: nowhere, endingWithin: .seconds(-1))
    }
      == "cannot start sleep \(secondsThatAProgramRuns): endingWithin: is -1 s, and a time is 0 or more: write .zero for a program that is killed as soon as it "
      + "was asked to end")
}

/// For a caller that ends a server it is done with, and asks whether that had ended by itself.
@Test func theEndOfAProgramThatHadEndedByItselfIsItsOwnAndElseItsStop() throws {
  let hadEnded = try Running(["sh", "-c", "exit 4"], output: nowhere, errors: nowhere)
  let endThere = try endOnceThere(of: hadEnded)
  #expect(endThere == .exited(4))
  let itsEnd = try hadEnded.end()
  #expect(itsEnd == .exited(4))
  let runs = try Running(
    sleeping, output: nowhere, errors: nowhere, endingWithin: timeThatOnlyAFaultTakes)
  let endOfOneThatRuns = try runs.end()
  #expect(endOfOneThatRuns == .stoppedByThisProcess(Stop(after: nil, isKilled: false)))
}

/// What ends a program says whether it was killed. One that ignores what asks it is killed once its time is over.
@Test(arguments: ["wait", "end", "endWhatItStartedThenItself", "killThenEndWhatItStarted"])
func whetherAProgramWasKilledIsToldByEachCallThatEndsIt(call: String) throws {
  try inFolder { folder in
    let ready = "\(folder)/ready"
    let running = try Running(
      ["sh", "-c", #"trap '' TERM; : > "$1"; "# + runningInAShell, "sh", ready],
      output: nowhere,
      errors: nowhere, endingWithin: .milliseconds(200))
    try waitForFile(ready)
    let end =
      switch call {
      case "wait": try running.wait(stoppingAfter: .milliseconds(100))
      case "end": try running.end()
      case "endWhatItStartedThenItself": try running.endWhatItStartedThenItself()
      default: try running.killThenEndWhatItStarted()
      }
    #expect(
      end
        == .stoppedByThisProcess(
          Stop(after: call == "wait" ? .milliseconds(100) : nil, isKilled: true)))
  }
}

/// `end()` gives the program's own end, and ends what it left in its group as letting go of it does, where a wait that gives the end
/// leaves that.
@Test func anEndTakesWhatAProgramThatHadEndedLeftInItsGroupWithIt() throws {
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    let program = try Running(
      ["sh", "-c", #"sleep \#(secondsThatAProgramRuns) & echo $! > "$1"; exit 4"#, "sh", pidFile],
      output: nowhere,
      errors: nowhere)
    let endThere = try endOnceThere(of: program)
    #expect(endThere == .exited(4))
    let itsEnd = try program.end()
    #expect(itsEnd == .exited(4))
    #expect(try !wasRunningAndIsKilled(processNamed(in: pidFile)))
  }
}

@Test func aProgramPastItsBoundIsStoppedWithItsGroupAndWhatItPrintedIsKept() throws {
  try inFolder { folder in
    let (pids, output) = ("\(folder)/pids", "\(folder)/output")
    let script =
      #"sleep \#(secondsThatAProgramRuns) & echo before; echo "$$ $!" > "$1.part"; mv "$1.part" "$1"; wait"#
    let running = try Running(
      ["sh", "-c", script, "sh", pids], output: .file(output), errors: .file(output),
      endingWithin: timeThatOnlyAFaultTakes)
    // the bound is that of the wait, which begins once the program has printed
    try waitForFile(pids)
    let began = ContinuousClock.now
    let itsEnd = try running.wait(stoppingAfter: .seconds(1))
    #expect(itsEnd == stopAfter1Second)
    let taken = ContinuousClock.now - began
    #expect(taken >= .seconds(1))
    #expect(taken < timeThatOnlyAFaultTakes)
    let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
    #expect(textOfOutput == "before\n")
    for pid in try String(contentsOfFile: pids, encoding: .utf8).split(separator: " ") {
      let number = try #require(pid_t(pid.trimmingCharacters(in: .whitespacesAndNewlines)))
      #expect(try !wasRunningAndIsKilled(number))
    }
  }
}

/// The texts that an attempt gives of a program that it stopped past its bound, with the first bound by which the
/// program had made the file `ready`. Of one that was killed too, as on a machine that is held, a longer bound is tried.
private func givenOfAProgramStopped(
  by call: CallThatGivesText, _ words: [String], onceThereIs ready: String
) throws -> [String] {
  try withTheFirstBound(byWhichTheProgram: "had made \(ready), and ended as it was asked,") {
    bound -> [String]? in
    let began = ContinuousClock.now
    let end: End
    let texts: [String]
    switch call {
    case .attemptInOneLog:
      let attempted = try attemptInOneLog(words, stoppingAfter: bound)
      (end, texts) = (attempted.end, [attempted.log])
    case .attemptInBytes:
      let attempted = try attemptInBytes(words, stoppingAfter: bound)
      (end, texts) = (
        attempted.end, [String(decoding: attempted.output, as: UTF8.self), attempted.errors]
      )
    case .attempt, .answer:
      let attempted = try attempt(words, stoppingAfter: bound)
      (end, texts) = (attempted.end, [attempted.output, attempted.errors])
    }
    let taken = ContinuousClock.now - began
    try #require(taken >= bound)
    try #require(boundThatStopped(end) == bound)
    if case .stoppedByThisProcess(let stop) = end, stop.isKilled { return nil }
    return FileManager.default.fileExists(atPath: ready) ? texts : nil
  }
}

/// The file says that it had printed by the time it was stopped.
@Test(arguments: [CallThatGivesText.attempt, .attemptInBytes, .attemptInOneLog])
func anAttemptGivesWhatAProgramStoppedPastItsBoundPrinted(call: CallThatGivesText) throws {
  try inFolder { folder in
    let printed = "\(folder)/printed"
    let words = [
      "sh", "-c",
      #"echo before; echo warning >&2; : > "$1"; exec sleep \#(secondsThatAProgramRuns)"#, "sh",
      printed,
    ]
    let texts = try givenOfAProgramStopped(by: call, words, onceThereIs: printed)
    let wanted =
      switch call {
      case .attemptInOneLog: ["before\nwarning"]
      case .attemptInBytes: ["before\n", "warning"]
      case .attempt, .answer: ["before", "warning"]
      }
    #expect(texts == wanted)
  }
}

/// As a test run does that says at the SIGTERM where it was. The file says that it had printed the first of its lines, and that it
/// had set what it does at the signal, by the time it was stopped. In perl, as some shells say of a program they wait for that it was ended.
@Test(arguments: [CallThatGivesText.attempt, .attemptInBytes, .attemptInOneLog])
func anAttemptGivesWhatAProgramPrintsInItsTimeToEnd(call: CallThatGivesText) throws {
  try inFolder { folder in
    let printed = "\(folder)/printed"
    let words = [
      "perl", "-e",
      #"$SIG{TERM} = sub { syswrite STDOUT, "asked\n"; syswrite STDERR, "cleaned\n"; exit 0 }; "#
        + #"syswrite STDOUT, "before\n"; syswrite STDERR, "warning\n"; "#
        + #"open(F, ">$ARGV[0]") or die "$!"; close F; sleep 1 for 1 .. \#(secondsThatAProgramRuns)"#,
      printed,
    ]
    let texts = try givenOfAProgramStopped(by: call, words, onceThereIs: printed)
    let wanted =
      switch call {
      case .attemptInOneLog: ["before\nwarning\nasked\ncleaned"]
      case .attemptInBytes: ["before\nasked\n", "warning\ncleaned"]
      case .attempt, .answer: ["before\nasked", "warning\ncleaned"]
      }
    #expect(texts == wanted)
  }
}

@Test func aRefusalOfAProgramStoppedPastItsBoundSaysTheBoundAndWhatToDo() {
  let refused = #expect(throws: Refused.self) {
    try run(sleeping, output: nowhere, errors: nowhere, stoppingAfter: .seconds(1))
  }
  #expect(boundThatStopped(refused?.end) == .seconds(1))
  #expect(
    refused.map { asWhereItWasNotKilled($0.description) }
      == "sleep \(secondsThatAProgramRuns) ended with \(stoppedAfter1Second)")
}

@Test func anAnswerKeepsTheErrorsApartAndARefusalSaysThemBeforeTheEnd() throws {
  let answered = try answer(["sh", "-c", "echo '{}'; echo warning >&2"])
  #expect(answered == "{}")
  let refused = #expect(throws: Refused.self) {
    try answer(["sh", "-c", "echo out; echo 'error: no manifest' >&2; exit 3"])
  }
  #expect(
    refused?.description
      == "error: no manifest\nsh -c echo out; echo 'error: no manifest' >&2; exit 3 ended with exit status 3"
  )
}

private enum CallThatIsGivenABound: CaseIterable {
  case wait, run, answer
}

/// Side by side, as arguments: where the library ignores the bound each program runs for its `secondsThatAProgramRuns`, and one after
/// another they would outlast what one-gate.json gives all these tests. `attempt` has a test of its own above.
@Test(arguments: CallThatIsGivenABound.allCases)
private func eachWayOfRunningAProgramStopsItPastTheBoundGiven(call: CallThatIsGivenABound) throws {
  let words = sleeping
  let end: End?
  switch call {
  case .wait:
    end = try Running(words, output: nowhere, errors: nowhere).wait(stoppingAfter: .seconds(1))
  case .run:
    let refused = #expect(throws: Refused.self) {
      try run(words, output: nowhere, errors: nowhere, stoppingAfter: .seconds(1))
    }
    end = refused?.end
  case .answer:
    let refused = #expect(throws: Refused.self) { try answer(words, stoppingAfter: .seconds(1)) }
    end = refused?.end
  }
  #expect(boundThatStopped(end) == .seconds(1))
}

/// A program that fails with pages of errors is told of by its last lines, and by how many stand before them.
@Test func anAnswersRefusalHoldsTheLastLinesOfLongErrors() throws {
  let refused = #expect(throws: Refused.self) {
    try answer([
      "sh", "-c", "i=0; while [ $i -lt 100 ]; do i=$((i + 1)); echo line $i >&2; done; exit 1",
    ])
  }
  let lines = try #require(refused).description.split(separator: "\n")
  #expect(
    lines.first
      == "(the first 471 of the 792 bytes of its errors are left out, which are the first 60 of 100 lines)"
  )
  #expect(lines.dropFirst().first == "line 61")
  #expect(lines.dropLast().last == "line 100")
  #expect(refused?.end == .exited(1))
}

/// Such an end of a line is one character of Swift's, and is none of "\n" to it.
@Test func anAnswersRefusalHoldsTheLastLinesOfErrorsWhoseLinesEndByACarriageReturnToo() throws {
  let refused = #expect(throws: Refused.self) {
    try answer([
      "sh", "-c",
      #"i=0; while [ $i -lt 100 ]; do i=$((i + 1)); printf 'line %s\r\n' $i >&2; done; exit 1"#,
    ])
  }
  let shown = (61...100).map { "line \($0)" }.joined(separator: "\r\n")
  let text = try #require(refused).description
  #expect(
    text.hasPrefix(
      "(the first 531 of the 892 bytes of its errors are left out, which are the first 60 of 100 lines)\n\(shown)\nsh -c i=0; while"
    ), "\(text)")
}

/// It is cut where a character begins. The "a" at its end has the last 16 KiB begin in the midst of one.
@Test(arguments: [("é", 23_618), ("😀", 23_620)])
func anAnswersRefusalHoldsTheEndOfALineWithNoEndFromAWholeCharacterOn(
  character: String, leftOut: Int
) throws {
  let line = String(repeating: character, count: 40_000 / character.utf8.count) + "a"
  let words = [
    "perl", "-e", "print STDERR $ARGV[0] x (40000 / length $ARGV[0]), 'a'; exit 3", character,
  ]
  let shown = String(decoding: line.utf8.dropFirst(leftOut), as: UTF8.self)
  #expect(
    refusal { _ = try answer(words) }
      == "(the first \(leftOut) of the 40001 bytes of its errors are left out, whose lines were not counted)\n\(shown)\n"
      + "\(Running.firstWords(of: words)) ended with exit status 3")
}

/// Its last 40 lines are of 1000 bytes and a line end each. It printed nothing to its errors.
@Test func anAnswersRefusalHoldsNoMoreThanTheLast16KiBOfLongLines() throws {
  let words = ["perl", "-e", #"print "x" x 1000, "\n" for 1 .. 100; exit 3"#]
  let line = String(repeating: "x", count: 1000)
  let shown = ([String(line.prefix(368))] + Array(repeating: line, count: 16)).joined(
    separator: "\n")
  #expect(
    refusal { _ = try answer(words) }
      == "(the first 83715 of the 100100 bytes of its output are left out, whose lines were not counted)\n\(shown)\n"
      + "\(Running.firstWords(of: words)) ended with exit status 3")
}

/// More than are looked at in one part. By their odd number a part begins between the two bytes of "\r\n".
@Test func lineEndsWithoutNumberBehindTheErrorsLeaveTheLastLineInTheRefusal() throws {
  let words = ["perl", "-e", #"print STDERR "word", "\r\n" x 50000, "\n"; exit 3"#]
  #expect(
    refusal { _ = try answer(words) }
      == "word\n\(Running.firstWords(of: words)) ended with exit status 3")
}

/// As a refusal names it: `run` compiles with neither of the two left out.
private let theCallOfRun = "call run with output: .file(…) and errors: .file(…)"

/// The calls that give what a program prints, as a text for each file it prints into.
extension CallThatGivesText {
  /// What a refusal for more than `bound` says behind the end.
  func saidOfMore(_ stream: String, held: Int, than bound: Int) -> String {
    let (its, files) =
      switch self {
      case .attemptInOneLog:
        (
          "its output and its errors held \(held) bytes together",
          "\(theCallOfRun) of one path, which throws unless the program ends with exit status 0, and leaves the file as it was "
        )
      case .attempt, .attemptInBytes, .answer:
        (
          "its \(stream) held \(held) bytes",
          "\(theCallOfRun), which throws unless the program ends with exit status 0, and leaves the files as they were "
        )
      }
    return
      "\(its), more than the \(bound) of outputUpTo:, and a part of it is not given as the whole: have it print less, or, in the code of this call, give a larger "
      + "outputUpTo:, or \(files)written also then, to be read in parts"
  }
}

/// It stops itself, as one is that reads the terminal from a group in the background. What it started has it go on, once it has been
/// stopped for longer than many looks of the call take. That one looks for the stop for `timeThatOnlyAFaultTakes`, and the call has
/// more: where it saw none, what is printed says so.
@Test func aCallGivesTheWholeTextAndTheEndOfAProgramThatWasStoppedForAWhile() throws {
  func words(endingWith status: Int) -> [String] {
    [
      "perl", "-e",
      #"""
      $| = 1;
      my $program = $$;
      defined(my $child = fork) or die "$!";
      if (!$child) {
        my $end = time + $ARGV[1];
        my $isStopped;
        until ($isStopped = `ps -o stat= -p $program` =~ /^T/) {
          last if time > $end;
          select undef, undef, undef, 0.01;
        }
        print "in $ARGV[1] seconds it was not seen to be stopped\n" if !$isStopped;
        select undef, undef, undef, 0.3;
        kill "CONT", $program;
        exit 0;
      }
      print "before\n";
      kill "STOP", $$;
      print "after\n";
      waitpid $child, 0;
      exit $ARGV[0];
      """#, "\(status)", "\(timeThatOnlyAFaultTakes.components.seconds)",
    ]
  }
  let apart = try attempt(words(endingWith: 3), stoppingAfter: boundOfAPlace)
  #expect(apart == (.exited(3), "before\nafter", ""))
  let inOneLog = try attemptInOneLog(words(endingWith: 3), stoppingAfter: boundOfAPlace)
  #expect(inOneLog == (.exited(3), "before\nafter"))
  let answered = try answer(words(endingWith: 0), stoppingAfter: boundOfAPlace)
  #expect(answered == "before\nafter")
}

/// The stop of a program that a call ended for printing more than `bound`, as the refusal that the call threw has it. Where that has
/// another end, or none, the test fails at its line.
private func stop(
  from refused: Refused, thrownBy call: CallThatGivesText, of words: [String],
  outputUpTo bound: Int, sourceLocation: SourceLocation = #_sourceLocation
) -> Stop? {
  if case .stoppedByThisProcess(let stop) = refused.end { return stop }
  Issue.record(
    "\(call) with outputUpTo: \(bound) threw a refusal whose end is \(refused.end.map { "\($0)" } ?? "none"), and that is to be the stop of its program by this process, as that printed more: \(Running.firstWords(of: words)). The refusal: \(refused)",
    sourceLocation: sourceLocation)
  return nil
}

/// It writes 6 bytes to the one and 69530 to the other, and would run for `secondsThatAProgramRuns` then. The system may show the size in the
/// midst of a write, between two of its pages, and a program that is ended writes no more of it: so what passes the bound is
/// written into one page.
@Test(arguments: CallThatGivesText.allCases, ["output", "errors"])
func aProgramThatPrintsMoreThanItsBoundIsEndedAndTheCallSaysWhatHeldMoreAndWhereItCanGo(
  call: CallThatGivesText, stream: String
) throws {
  let words = [
    "perl", "-e",
    #"($more, $few) = $ARGV[0] eq "output" ? (*STDOUT, *STDERR) : (*STDERR, *STDOUT); "#
      + #"syswrite $few, "a few\n"; syswrite $more, "x" x 65530; syswrite $more, "x" x 4000; sleep \#(secondsThatAProgramRuns)"#,
    stream,
  ]
  let began = ContinuousClock.now
  let refused = #expect(throws: Refused.self) { try call.texts(of: words, outputUpTo: 65_536) }
  #expect(ContinuousClock.now - began < timeThatOnlyAFaultTakes)
  let error = try #require(refused)
  guard let stop = stop(from: error, thrownBy: call, of: words, outputUpTo: 65_536) else { return }
  #expect(stop.outputBoundPassed == 65_536)
  #expect(stop.after == nil)
  #expect(stop.mayStillRun == nil)
  #expect(error.endThatIsNotTheCause == nil)
  let held = call.saidOfMore(
    stream, held: call == .attemptInOneLog ? 69_536 : 69_530, than: 65_536)
  let shown =
    switch (call, stream) {
    case (.answer, "output"): "a few\n"
    case (.answer, _):
      "(the first 53146 of the 69530 bytes of its errors are left out, whose lines were not counted)\n"
        + String(repeating: "x", count: 16_384) + "\n"
    default: ""
    }
  #expect(
    error.description
      == "\(shown)\(Running.firstWords(of: words)) ended with its stop past its bound of 65536 bytes: "
      + "\(stop.isKilled ? isKilled : isAskedAlone). I\(held.dropFirst())")
}

/// It empties the file as it is asked to end, so that the size after its end is none, and no part of its output is shown. What it
/// prints is less than a page, which no look finds a part of.
@Test(arguments: CallThatGivesText.allCases)
func aProgramEndedForWhatItPrintedIsRefusedForItAlsoWhereItTakesThatBack(call: CallThatGivesText)
  throws
{
  let words = [
    "perl", "-e",
    #"$SIG{TERM} = sub { truncate STDOUT, 0; exit 0 }; syswrite STDOUT, "x" x 3000; sleep 1 while 1"#,
  ]
  let refused = #expect(throws: Refused.self) { try call.texts(of: words, outputUpTo: 2000) }
  let error = try #require(refused)
  guard let stop = stop(from: error, thrownBy: call, of: words, outputUpTo: 2000) else { return }
  #expect(stop.outputBoundPassed == 2000)
  #expect(stop.after == nil)
  let held = call.saidOfMore("output", held: 3000, than: 2000)
  #expect(error.description.hasSuffix(". I\(held.dropFirst())"), "\(error)")
}

/// It wrote nothing to its errors: what a flood says of itself is not why the program failed.
@Test func anAnswersRefusalForItsOutputShowsNoneOfThatOutput() throws {
  let words = ["perl", "-e", #"syswrite STDOUT, "x" x 70000; sleep \#(secondsThatAProgramRuns)"#]
  let refused = #expect(throws: Refused.self) { try answer(words, outputUpTo: 65_536) }
  let text = try #require(refused).description
  #expect(text.hasPrefix("\(Running.firstWords(of: words)) ended with its stop"), "\(text)")
}

/// What it prints on is held to the bound as before, though no name leads to it. It ends by itself after 100 MB, so that a fault
/// fills no disk.
@Test(arguments: CallThatGivesText.allCases)
func aProgramThatRemovesItsOutputIsHeldToItsBound(call: CallThatGivesText) throws {
  let words = [
    "perl", "-e",
    findingTheFileOfItsErrors
      + #"unlink "$folder/output" or die "$!"; syswrite STDOUT, "x" x 1000 for 1 .. 100000; sleep \#(secondsThatAProgramRuns)"#,
  ]
  let refused = #expect(throws: Refused.self) { try call.texts(of: words, outputUpTo: 65_536) }
  let error = try #require(refused)
  guard let stop = stop(from: error, thrownBy: call, of: words, outputUpTo: 65_536) else { return }
  #expect(stop.outputBoundPassed == 65_536)
}

private func saidWithFewFilesLeft(_ left: Int, to call: CallThatGivesText, file: String) throws
  -> String
{
  try textInOneLog(
    of: try testProgram(in: .printsWithFewFilesLeftToOpen(file: file, call: call, left: left)))
}

/// So that nothing of what a program printed is lost for it. With one file left all but `attemptInOneLog` have none for the
/// errors.
@Test(arguments: [
  (CallThatGivesText.attempt, 0), (.attempt, 1), (.attemptInBytes, 0), (.attemptInBytes, 1),
  (.attemptInOneLog, 0), (.answer, 0), (.answer, 1),
])
func aCallWithNoFileLeftForWhatItsProgramPrintsIsRefusedBeforeTheStart(
  call: CallThatGivesText, left: Int
)
  throws
{
  try inFolder { folder in
    let file = "\(folder)/file"
    let text = try saidWithFewFilesLeft(left, to: call, file: file)
    #expect(
      text
        == "the end of its refusal: none\n\(noCauseGiven)\nrefused: cannot start sh -c touch \"$1\"; echo printed sh \(file): Too many open files: no file is left to "
        + "open. Close files that this process holds open, or raise its limit of open files (ulimit -n), before this start\ncleaned up"
    )
    #expect(!FileManager.default.fileExists(atPath: file))
  }
}

/// What is wrong is not that the program ended so, and a caller that reads the `end` alone would take it for a success. The place
/// has the program end before the first look at what it has printed.
@Test(arguments: CallThatGivesText.allCases)
func noRefusalOfACallThatGivesATextHasExitStatus0AsItsEnd(call: CallThatGivesText) throws {
  let text = try textInOneLog(
    of: try testProgram(in: .givesWhatOnePrintedPastItsBoundThatHasEnded(call: call, status: 0)))
  #expect(
    text.hasPrefix(
      "the end of its refusal: none\nthe end that is not its cause: exit status 0\nrefused: perl -e "
    ),
    "\(text)")
  #expect(
    text.hasSuffix(
      " 0 ended with exit status 0, but \(call.saidOfMore("output", held: 3000, than: 2000))\ncleaned up"
    ),
    "\(text)")
  let noUTF8 = Result { try call.texts(of: ["perl", "-e", #"print "\xff""#]) }
  if call == .attempt || call == .answer {
    let refused = #expect(throws: Refused.self) { try noUTF8.get() }
    #expect(refused?.end == nil)
    #expect(refused?.endThatIsNotTheCause == .exited(0))
  }
}

/// An `answer` is refused for that end in any case, and an attempt for what was printed alone.
@Test(arguments: CallThatGivesText.allCases)
func aProgramThatFailedPastItsBoundIsTheEndOfTheRefusalOfAnAnswerAlone(call: CallThatGivesText)
  throws
{
  let text = try textInOneLog(
    of: try testProgram(in: .givesWhatOnePrintedPastItsBoundThatHasEnded(call: call, status: 3)))
  let ends =
    call == .answer ? "exit status 3" : "none\nthe end that is not its cause: exit status 3"
  #expect(text.hasPrefix("the end of its refusal: \(ends)\nrefused: perl -e "), "\(text)")
  #expect(
    text.hasSuffix(
      " 3 ended with exit status 3, but \(call.saidOfMore("output", held: 3000, than: 2000))\ncleaned up"
    ),
    "\(text)")
}

/// It may have ended by itself before its size was looked at: which of the two hangs on the machine, and the call is refused for
/// either.
@Test(arguments: CallThatGivesText.allCases)
func whatFillsTheBoundIsGivenWholeAndOneByteMoreIsRefused(call: CallThatGivesText) throws {
  let bound = 100_000
  func words(_ bytes: Int) -> [String] { ["perl", "-e", #"print "x" x $ARGV[0]"#, "\(bytes)"] }
  let given = try call.texts(of: words(bound), outputUpTo: bound)
  #expect(given.first == String(repeating: "x", count: bound))
  let refused = #expect(throws: Refused.self) {
    try call.texts(of: words(bound + 1), outputUpTo: bound)
  }
  let error = try #require(refused)
  let held = call.saidOfMore("output", held: bound + 1, than: bound)
  if error.end == nil {
    #expect(
      error.description
        == "\(Running.firstWords(of: words(bound + 1))) ended with exit status 0, but \(held)")
  } else {
    #expect(error.description.hasSuffix(". I\(held.dropFirst())"), "\(error)")
  }
}

/// A MiB to the one, which is all that its bound allows, by turns with a line to the other.
@Test(arguments: ["output", "errors"])
func aFloodOfTheOneOfOutputAndErrorsWithinItsBoundTakesNothingFromTheOther(flooded: String) throws {
  let mebibyte = 1 << 20
  let (end, output, errors) = try attempt(
    [
      "perl", "-e",
      #"($flood, $lines) = $ARGV[0] eq "output" ? (*STDOUT, *STDERR) : (*STDERR, *STDOUT); "#
        + #"for (1 .. 1024) { syswrite $flood, "x" x 1024; syswrite $lines, "line $_\n" }"#,
      flooded,
    ], outputUpTo: mebibyte, stoppingAfter: timeThatOnlyAFaultTakes)
  let (flood, lines) = flooded == "output" ? (output, errors) : (errors, output)
  #expect(end == .exited(0))
  #expect(flood == String(repeating: "x", count: mebibyte))
  #expect(lines == (1...1024).map { "line \($0)" }.joined(separator: "\n"))
}

/// The first is within one part of the file as it is read, the next behind several; the third has the first byte of a character
/// and no other.
@Test(
  arguments: [CallThatGivesText.attempt, .answer],
  [
    (#""before", "\xff\xfe""#, 7, 8, "ff"),
    (#""\xc3\xa9" x 100000, "a\x80b""#, 200_002, 200_003, "80"),
    (#""a\xe2\x82""#, 2, 3, "e2"),
  ])
func anOutputThatIsNoUTF8IsRefusedWithThePlaceOfItsFirstSuchByte(
  call: CallThatGivesText, printed: (bytes: String, place: Int, count: Int, byte: String)
) throws {
  let words = ["perl", "-e", "print \(printed.bytes)"]
  let refused = #expect(throws: Refused.self) { try call.texts(of: words) }
  #expect(
    refused?.description
      == "\(Running.firstWords(of: words)) ended with exit status 0, but its output is no UTF-8: the first byte that is of no "
      + "character is byte \(printed.place) of \(printed.count), 0x\(printed.byte): have it print UTF-8, or, in the code of this call, call attemptInBytes, which gives the output as the bytes "
      + "that the program wrote, with its end and its errors, and throws for no end: look at the end that it gives"
  )
  // it is not the cause
  #expect(refused?.end == nil)
}

/// It was stopped, which nothing else tells the caller then. The file says that it had printed by then.
@Test func anOutputThatIsNoUTF8OfAProgramStoppedForItsTimeIsRefusedWithTheStop() throws {
  try inFolder { folder in
    let printed = "\(folder)/printed"
    let words = [
      "perl", "-e",
      #"syswrite STDOUT, "\xff"; open(F, ">$ARGV[0]"); sleep \#(secondsThatAProgramRuns)"#, printed,
    ]
    let (given, bound) = try withTheFirstBound(byWhichTheProgram: "had printed") { bound in
      let given = Result { try attempt(words, stoppingAfter: bound) }
      return FileManager.default.fileExists(atPath: printed) ? (given, bound) : nil
    }
    let refused = #expect(throws: Refused.self) { try given.get() }
    let error = try #require(refused)
    #expect(boundThatStopped(error.end) == bound)
    #expect(error.endThatIsNotTheCause == nil)
    #expect(
      error.description.contains(
        ". Its output is no UTF-8: the first byte that is of no character is byte 1 of 1, 0xff: "),
      "\(error)")
  }
}

/// It failed, and its end and its errors are given beside them: these are for a reader, with no line end at their end.
@Test func theBytesOfAnOutputAreGivenAsTheProgramWroteThemWhateverItsEnd() throws {
  let (end, output, errors) = try attemptInBytes([
    "perl", "-e", #"print "\xff\x00a\r\n\n"; print STDERR "b\xffc\n"; exit 3"#,
  ])
  #expect(end == .exited(3))
  #expect(output == [0xFF, 0x00, 0x61, 0x0D, 0x0A, 0x0A])
  #expect(errors == "b\u{FFFD}c")
  let ofNone = try attemptInBytes(["true"])
  #expect(ofNone == (.exited(0), [], ""))
}

@Test func whatIsShownToAReaderHasTheSignOfWhatIsNoUTF8InItsPlace() throws {
  let words = ["perl", "-e", #"print STDERR "a\xffb"; exit 3"#]
  let (end, output, errors) = try attempt(words)
  #expect(end == .exited(3))
  #expect(output == "")
  #expect(errors == "a\u{FFFD}b")
  let log = try attemptInOneLog(words).log
  #expect(log == "a\u{FFFD}b")
  let refused = refusal { _ = try answer(words) } ?? "none"
  #expect(refused.hasPrefix("a\u{FFFD}b\nperl "), "\(refused)")
}

/// By bytes, as "\r\n" is one character to Swift.
@Test(arguments: CallThatGivesText.allCases)
func theLineEndsAtTheEndOfATextAloneAreLeftOut(call: CallThatGivesText) throws {
  let given = try call.texts(of: ["perl", "-e", #"print "a\n\x0c\r\r\n\n\r\n""#])
  let text = "a\n\u{c}\r"
  // bytes are no text: nothing of them is left out
  let wanted = call == .attemptInBytes ? "\(text)\r\n\n\r\n" : text
  #expect(given.first.map { Array($0.utf8) } == Array(wanted.utf8))
}

@Test(arguments: CallThatGivesText.allCases, [0, -1])
func aBoundOfNoBytesIsRefusedBeforeTheStart(call: CallThatGivesText, bytes: Int) throws {
  try inFolder { folder in
    let words = ["touch", "\(folder)/started"]
    #expect(
      refusal { _ = try call.texts(of: words, outputUpTo: bytes) }
        == "cannot start \(Running.firstWords(of: words)): outputUpTo: is \(bytes), and a bound is above 0: give the bytes that "
        + "the program may print, or, where nothing of them is to be read, call run with output: .file(\"/dev/null\") and "
        + "errors: .file(\"/dev/null\"), which throws unless the program ends with exit status 0"
    )
    #expect(!FileManager.default.fileExists(atPath: "\(folder)/started"))
  }
}

/// The peak of a process of its own, in KiB, whose `call` is made of a program that prints so many MiB, in lines of `byte`, and
/// ends with `status`; and what that process says before it.
private func peakOfMemory(
  of call: CallThatGivesText, mebibytesOfOutput: Int, mebibytesOfErrors: Int, status: Int,
  byte: UInt8 = 0x78
) throws -> (peak: Int, said: String) {
  let log = try textInOneLog(
    of: try testProgram(
      in: .saysItsPeakOfMemory(
        call: call, mebibytesOfOutput: mebibytesOfOutput, mebibytesOfErrors: mebibytesOfErrors,
        status: status, byte: byte)))
  let found = try #require(
    log.firstMatch(of: /(?s)^(.+)\nthe peak of its memory was ([0-9]+) KiB\n/)?.output, "\(log)")
  let peak = try #require(Int(found.2))
  print("\(#function): \(call) had \(peak) KiB at its peak")
  return (peak, String(found.1))
}

/// It prints 400 MiB to its output and as many to its errors: a process that held the bound of one would have 64 MiB.
@Test(arguments: CallThatGivesText.allCases)
func theMemoryOfACallDoesNotFollowWhatTheProgramPrints(call: CallThatGivesText) throws {
  let (peak, said) = try peakOfMemory(
    of: call, mebibytesOfOutput: 400, mebibytesOfErrors: 400, status: 0)
  #expect(said.contains("more than the 67108864 of outputUpTo:"), "\(said.suffix(600))")
  #expect(peak < 48 * 1024)
}

/// It is of 60 MiB: a process that held it twice would have more than 120.
@Test(arguments: [(CallThatGivesText.answer, "[62914559]"), (.attemptInBytes, "[62914560, 0]")])
func whatIsWithinTheBoundIsHeldInMemoryOnce(call: CallThatGivesText, given: String) throws {
  let (peak, said) = try peakOfMemory(
    of: call, mebibytesOfOutput: 60, mebibytesOfErrors: 0, status: 0)
  #expect(said == "it gave \(given) bytes")
  #expect(peak < 110 * 1024)
}

/// The call that the refusals for more than `outputUpTo:` name, for one that failed too: its bytes are in the files.
@Test func theCallOfRunThatARefusalNamesLeavesWhatWasWrittenAlsoOfAProgramThatFailed() throws {
  try inFolder { (folder) throws in
    let (output, errors) = ("\(folder)/output", "\(folder)/errors")
    let words = ["perl", "-e", #"print "\xff\n"; print STDERR "a\n"; exit 3"#]
    func written(_ file: String) throws -> [UInt8] {
      Array(try Data(contentsOf: URL(fileURLWithPath: file)))
    }
    let refused = #expect(throws: Refused.self) {
      try run(words, output: .file(output), errors: .file(errors))
    }
    #expect(refused?.end == .exited(3))
    let bytesOfOutput = try written(output)
    #expect(bytesOfOutput == [0xFF, 0x0A])
    let bytesOfErrors = try written(errors)
    #expect(bytesOfErrors == [0x61, 0x0A])
    // and of one path
    #expect(throws: Refused.self) { try run(words, output: .file(output), errors: .file(output)) }
    let bytesOfBoth = try written(output).sorted()
    #expect(bytesOfBoth == [0x0A, 0x0A, 0x61, 0xFF])
  }
}

/// Each byte that is no UTF-8 is given as the three of U+FFFD, and nothing is held beside those: a process that held the text
/// twice as it grows would have more than 200 MiB of these 40.
@Test(arguments: [CallThatGivesText.attempt, .attemptInOneLog])
func aTextOfWhatIsNoUTF8TakesThreeTimesItsBytesInMemoryAndNoMore(call: CallThatGivesText) throws {
  let (peak, said) = try peakOfMemory(
    of: call, mebibytesOfOutput: 0, mebibytesOfErrors: 40, status: 0, byte: 0xFF)
  let bytes = 40 * 1024 * (3 * 1023 + 1) - 1
  #expect(said == "it gave [\(call == .attempt ? "0, " : "")\(bytes)] bytes")
  #expect(peak < 150 * 1024)
}

/// It is refused for its first byte: a process that read on would have its 60 MiB, or three times that.
@Test(arguments: [CallThatGivesText.attempt, .answer])
func anOutputThatIsNoUTF8IsReadToItsFirstSuchByteAlone(call: CallThatGivesText) throws {
  let (peak, said) = try peakOfMemory(
    of: call, mebibytesOfOutput: 60, mebibytesOfErrors: 0, status: 0, byte: 0xFF)
  #expect(
    said.contains(
      " but its output is no UTF-8: the first byte that is of no character is byte 1 of "),
    "\(said.suffix(600))")
  #expect(peak < 48 * 1024)
}

/// Its errors are 60 MiB. A process that held them once would have more than those.
@Test func theMemoryOfARefusedAnswerDoesNotFollowWhatTheProgramPrinted() throws {
  let (peak, said) = try peakOfMemory(
    of: .answer, mebibytesOfOutput: 0, mebibytesOfErrors: 60, status: 3)
  #expect(
    said.hasPrefix(
      "refused: (the first 62898175 of the 62914560 bytes of its errors are left out, whose lines were not counted)\n\nx"
    ), "\(said.prefix(300))")
  #expect(said.hasSuffix(" ended with exit status 3"), "\(said.suffix(300))")
  #expect(peak < 48 * 1024)
}

/// It is of one character of 8 MB, of which the refusal shows the last 16 KiB. To compare one Swift puts its marks in their
/// order, which takes the square of their number where marks above the letter and below it take turns: 128 kB took half a
/// second, and this would take half an hour. In a process of its own, which is ended where it takes so long.
@Test func aLetterWithAnyNumberOfMarksBehindItIsPrintedAndGivenInNoTimeToSpeakOf() throws {
  let text = try textInOneLog(of: try testProgram(in: .answersWithALetterOfManyMarks))
  #expect(
    text
      == "the letter and its 4000000 marks are in the errors: true\nits last marks are in the refusal: true\nthe work went on\ncleaned up"
  )
}

/// The system refuses the path for its length, and the library looks at it before that and quotes it after.
@Test func aPathOfALetterWithAnyNumberOfMarksIsRefusedInNoTimeToSpeakOf() throws {
  let text = try textInOneLog(of: try testProgram(in: .readsAPathOfALetterOfManyMarks))
  #expect(
    text
      == "the path and its 4000000 marks are in the refusal: true\nthe work went on\ncleaned up")
}

/// Its variables are this process's, with those given over them.
@Test func aProgramHasThisProcessesEnvironmentAndWhatIsGivenOverIt() throws {
  let words = ["sh", "-c", #"echo "$HOME $A""#]
  let home = ProcessInfo.processInfo.environment["HOME"] ?? ""
  let answered = try answer(["sh", "-c", #"echo "$HOME""#])
  #expect(answered == home)
  let answeredWithOneAdded = try answer(words, environment: .ofThisProcess(adding: ["A": "1"]))
  #expect(answeredWithOneAdded == "\(home) 1")
  let answeredWithAnotherHome = try answer(
    words, environment: .ofThisProcess(adding: ["A": "1", "HOME": "/none"]))
  #expect(answeredWithAnotherHome == "/none 1")
}

/// In a process of its own, as its variables are those of each start of the tests beside it.
@Test func aVariableThatThisProcessSetsOrUnsetsBetweenTwoStartsIsSoInTheSecond() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        let words = ["sh", "-c", #"echo "${OF_THE_TESTS-not set}""#]
        let before = try answer(words)
        unsafe setenv("OF_THE_TESTS", "set", 1)
        let onceSet = try answer(words)
        unsafe unsetenv("OF_THE_TESTS")
        let onceUnset = try answer(words)
        #expect([before, onceSet, onceUnset] == ["not set", "set", "not set"])
      })
  }
}

#if os(Linux)
  /// Out of memory, what this process started dies before it, as that is work which can run again.
  @Test func aProgramAndWhatItStartsDieFirstOutOfMemory() throws {
    let printed = try answer([
      "sh", "-c", "cat /proc/self/oom_score_adj; sh -c 'cat /proc/self/oom_score_adj'",
    ])
    #expect(printed == "900\n900")
  }

  /// In a process of its own, as every test that starts a program changes this one's score meanwhile.
  @Test func aProcessKeepsItsOwnScore() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          let file = URL(fileURLWithPath: "/proc/self/oom_score_adj")
          try Data("500".utf8).write(to: file)
          _ = try attempt(["true"])
          let own = try String(contentsOf: file, encoding: .utf8)
          try #require(own == "500\n")
        })
    }
  }

  /// A program of this library's that starts another by it has 900, and the first of a session that is to die before all others may have
  /// 1000: lowered to 900, that one would die before what it started. At 900 there is nothing to write, and so nothing that has to be
  /// written back, which is refused here.
  @Test(arguments: [(1000, false), (900, true)])
  func aProgramStartsWithTheScoreOfThisProcessWhereThatIsNoLowerThanTheOneItIsRaisedTo(
    score: Int, cannotBeWritten: Bool
  ) throws {
    let lines = try startedInAFolderOfItsOwn {
      .startsOneWithAScoreOfItsOwn(file: $0, score: score, cannotBeWritten: cannotBeWritten)
    }
    #expect(
      lines == [
        "\(score)", "\(score)", "the program ended with exit status 0", "the score is \(score)",
        "the work went on", "cleaned up",
      ])
  }

  private func startedInAFolderOfItsOwn(in place: (_ file: String) -> Place) throws -> [String] {
    try inFolder { folder in
      try textInOneLog(
        of: try testProgram(in: place("\(folder)/file"))
      ).replacing(folder, with: "FOLDER").split(separator: "\n").map(String.init)
    }
  }

  /// The score is written back by the descriptor that it was read by, so a start needs no file to open for that once its program
  /// is made. A process left at 900 is among the first that the kernel kills, and takes that for its own score at its next start.
  @Test func aProcessKeepsItsOwnScoreWhereAnotherThreadTakesTheLastFilesDuringTheStart() throws {
    let lines = try startedInAFolderOfItsOwn(in: Place.startsOneAsAnotherThreadTakesTheLastFiles)
    #expect(
      lines == [
        "the program ended with exit status 0", "the score is 500", "the work went on",
        "cleaned up",
      ])
  }

  /// No system at hand refuses it: the place puts another in the place of the file that it is written by, one that is open for reading
  /// alone, or a pipe that takes nothing until the program has ended, or has said by a file that it ignores SIGTERM, and is without a
  /// reader then. The program ran in all but the one that the system refuses, which the refusal says first and by its end; where that was
  /// taken by another way it has none, and says that by its `mayStillRun`. That it ran is a value of its own in each of these.
  @Test(arguments: ProgramOfAScore.allCases)
  func aScoreThatCannotBeWrittenBackIsToldWithTheEndOfAProgramThatRan(program: ProgramOfAScore)
    throws
  {
    let lines = try startedInAFolderOfItsOwn {
      .startsOneWhoseScoreCannotBeWrittenBack(file: $0, program: program)
    }
    try #require(lines.count == 8, "\(lines)")
    let pid = lines[1].split(separator: " ").last ?? ""
    #expect(
      [lines[0], lines[5]] == ["no child is left: true", "the score is 900"], "\(lines)")
    #expect(lines[3] == "its end is taken elsewhere: \(program == .hasItsEndTaken)")
    let hasRun = program != .isRefused
    #expect(lines[4] == "its program ran: \(hasRun), and with other words: \(hasRun)")
    // between the words on the score and what follows from it
    var saidOfItsEnd = ""
    if program == .ignoresSIGTERM { saidOfItsEnd = "\(saidOfTheKillWithTheAdvice(of: "It")). " }
    if program == .hasItsEndTaken {
      // its number is known to nobody but the library
      let number = try #require(
        lines[6].firstMatch(of: /What the program ([0-9]+) left/)?.output.1, "\(lines)")
      let left = MayStillRun(program: Int32(number), isEndTakenElsewhere: true)
      saidOfItsEnd = "\(left). "
    }
    let (end, start, systemsWords) =
      switch program {
      case .starts:
        (
          stoppedByItsCaller,
          "sleep \(secondsThatAProgramRuns) was started and is ended again, and may have done some of its work by then: ",
          "Bad file descriptor"
        )
      case .ignoresSIGTERM:
        (
          "its stop by its caller: \(isKilled)",
          #"sh -c trap "" TERM; : > "$1"; shift; exec "$@" sh FOLDER/file.ready sleep \#(secondsThatAProgramRuns)"#
            + " was started and is ended again, and may have done some of its work by then: ",
          "Broken pipe"
        )
      case .hasItsEndTaken:
        (
          "nil", "sleep \(secondsThatAProgramRuns) was started and was to be ended again: ",
          "Bad file descriptor"
        )
      case .endsByItself:
        (
          "exit status 0",
          "true was started, and ended by itself with exit status 0 before this start was to end it again: ",
          "Broken pipe"
        )
      case .isRefused:
        (
          "nil",
          "cannot start FOLDER/file: No such file or directory: the program is there, but not what the system runs it by. "
            + "Of a script that is the interpreter that its first line names, which head -n 1 FOLDER/file | LC_ALL=C cat -v shows (a ^M after "
            + "the name is of a line end of Windows, and makes it another name): install that one, or mend the line. Of any other "
            + "program it is the loader it was built for: get the program that was built for this system; and ",
          "Bad file descriptor"
        )
      }
    #expect(lines[2] == "its end is given: \(end)")
    #expect(
      lines[6] == "refused: \(start)"
        + "the score by which the kernel chooses what it kills out of memory was raised to 900 for this start, for this process "
        + "too, and could not be set back to 500: \(systemsWords). \(saidOfItsEnd)"
        + "This process is now among the first that the kernel kills, and what it starts by another way too: write it back by echo "
        + "500 > /proc/\(pid)/oom_score_adj run as root, or start this process again")
    #expect(lines[7] == "cleaned up")
  }

  /// The folder of what the program printed cannot be removed too, but by root, so that the refusal is made of two.
  @Test func anAttemptThatIsRefusedForTheScoreSaysThatItsProgramRanAlsoWhereItsFolderIsLeft()
    throws
  {
    try inFolder { folder in
      let file = "\(folder)/file"
      let text = try textInOneLog(
        of: try testProgram(
          in: .attemptsOneWhoseScoreCannotBeWrittenBack(
            file: file, script: closingAFolderInItsOwn + "exit 0")))
      let itsFolder = try String(contentsOfFile: file, encoding: .utf8)
      defer {
        unsafe chmod("\(itsFolder)/in", 0o700)
        try? FileManager.default.removeItem(atPath: itsFolder)
      }
      #expect(
        text.hasPrefix(
          "its end is given: exit status 0\nits program ran: true, and with other words: true\na folder is left: \(isNotRoot)\nrefused: perl "
        ), "\(text)")
      #expect(
        text.contains(" was started, and ended by itself with exit status 0 before this start"),
        "\(text)")
    }
  }
#endif

/// Each but the first is of a program that was started, one with an `end` and one with a `mayStillRun` that names the program, as the
/// refusal of a start whose program ran may have either.
@Test func noRefusalButThatOfAStartWhoseProgramRanSaysThatItIsOfOne() throws {
  let refusals = [
    #expect(throws: Refused.self) {
      _ = try Running(["no-such-program-of-the-tests"], output: nowhere, errors: nowhere)
    },
    #expect(throws: Refused.self) { try run(["false"], output: nowhere, errors: nowhere) },
    #expect(throws: Refused.self) {
      let program = try Running(["true"], output: nowhere, errors: nowhere)
      let pid = program.pid
      try #require(waitpid(pid, nil, 0) == pid)
      _ = try program.wait(stoppingAfter: timeThatOnlyAFaultTakes)
    },
  ]
  #expect(refusals.map { $0?.end } == [nil, .exited(1), nil])
  #expect(refusals.map { $0?.mayStillRun?.isEndTakenElsewhere } == [nil, nil, true])
  #expect(refusals.map { $0?.isOfAStartWhoseProgramRan } == [false, false, false])
}

/// The program itself ends when it is asked to: what it started, in its group or in one of its own, has to be killed.
@Test(arguments: ["", "setpgrp(0, 0);"])
func aProgramLetGoOfIsEndedWithAProcessThatIgnoresTheSignal(group: String) throws {
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    do {
      let child =
        group + #"$SIG{TERM} = "IGNORE"; open(F, ">$ARGV[0].part"); print F $$; close F; "#
        + #"rename("$ARGV[0].part", $ARGV[0]); exec("sleep", "\#(secondsThatAProgramRuns)")"#
      let running = try Running(
        ["sh", "-c", #"perl -e "$1" "$2" & wait"#, "sh", child, pidFile],
        output: nowhere, errors: nowhere, endingWithin: .seconds(1))
      try waitForFile(pidFile)
      _ = consume running
    }
    let child = try processNamed(in: pidFile)
    #expect(try hasEndedOrIsKilled(child))
  }
}

#if os(Linux)
  /// The system gives a process's name as the bytes it is, between brackets: they need be no UTF-8, and a character (an
  /// Arabic number sign) can be one with the bracket after it.
  @Test(arguments: [#"\xff\xfe"#, #"\xd8\x80"#])
  func aProgramLetGoOfIsEndedWithAProcessOfAnyName(name: String) throws {
    try inFolder { folder in
      let pidFile = "\(folder)/pid"
      do {
        let child =
          #"setpgrp(0, 0); $0 = "\#(name)"; open(F, ">$ARGV[0].part"); print F $$; close F; "#
          + #"rename("$ARGV[0].part", $ARGV[0]); sleep 1 for 1..\#(secondsThatAProgramRuns)"#
        let running = try Running(
          ["sh", "-c", #"perl -e "$1" "$2" & wait"#, "sh", child, pidFile],
          output: nowhere, errors: nowhere,
          endingWithin: timeThatOnlyAFaultTakes)
        try waitForFile(pidFile)
        _ = consume running
      }
      let child = try processNamed(in: pidFile)
      #expect(try !wasRunningAndIsKilled(child))
    }
  }
#endif

/// So that a caller that knows how the program is installed there can say it.
@Test func aRefusalOfAProgramNotOnThePathSaysWhichAndWhereItLooked() throws {
  let path = "/usr/bin:/no-such-folder-of-the-tests"
  let words = ["no-such-program-of-the-tests"]
  for refused in [
    #expect(throws: Refused.self) {
      try run(
        words, environment: .ofThisProcess(adding: ["PATH": path]), output: .ofThisProcess,
        errors: .ofThisProcess)
    },
    #expect(throws: Refused.self) {
      try programOnPath(words[0], environment: .ofThisProcess(adding: ["PATH": path]))
    },
  ] {
    #expect(refused?.notOnThePath?.program == words[0])
    #expect(refused?.notOnThePath?.path == path)
  }
  let failed = #expect(throws: Refused.self) {
    try run(["false"], output: .ofThisProcess, errors: .ofThisProcess)
  }
  #expect(failed?.notOnThePath == nil)
}

/// The program is one that /usr/bin or /bin holds, where a system looks by itself with no PATH.
@Test(arguments: [ProgramEnvironment.ofThisProcess(leavingOut: ["PATH"]), .only([:])])
func aProgramNamedWithoutAPathIsRefusedWhereTheVariablesItStartsWithHoldNoPATH(
  environment: ProgramEnvironment
) throws {
  let refused = #expect(throws: Refused.self) {
    try run(
      ["sh", "-c", "exit 0"], environment: environment, output: .ofThisProcess,
      errors: .ofThisProcess)
  }
  #expect(refused?.notOnThePath == nil)
  #expect(
    refused?.description
      == "cannot start sh -c exit 0: the variables it starts with hold no PATH to look for sh on: add one, as "
      + "\"PATH\": \"/usr/local/bin:/usr/bin:/bin\" in environment: .only([…]) or .ofThisProcess(adding: […]), and do "
      + "not name it in leavingOut:, or name the program by its path from the root")
  // named by its path it needs none
  try run(
    ["/bin/sh", "-c", "exit 0"], environment: environment, output: .ofThisProcess,
    errors: .ofThisProcess)
}

/// Its one entry is the folder the program starts in, as a system reads an empty one.
@Test func aPATHThatIsThereAndEmptyIsLookedOn() {
  let refused = #expect(throws: Refused.self) {
    try run(
      ["sh", "-c", "exit 0"], environment: .only(["PATH": ""]), output: .ofThisProcess,
      errors: .ofThisProcess)
  }
  #expect(refused?.notOnThePath?.path == "")
}

/// In a process of its own, as every test that starts a program looks for it on this one's PATH meanwhile.
@Test func aProgramLookedForInAProcessWithNoPATHIsRefusedUnlessThePATHIsGiven() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        unsafe unsetenv("PATH")
        let itHasNone =
          "this process has no PATH, so there is none to look for sh on: start this process with one, as "
          + "PATH=/usr/local/bin:/usr/bin:/bin; or, in the code of this call, add one by environment: .ofThisProcess(adding: "
          + "[\"PATH\": \"/usr/local/bin:/usr/bin:/bin\"]), or name the program by its path from the root"
        let itIsGivenNone =
          "the variables it starts with hold no PATH to look for sh on: add one, as \"PATH\": \"/usr/local/bin:/usr/bin:/bin\" in "
          + "environment: .only([…]) or .ofThisProcess(adding: […]), and do not name it in leavingOut:, or name the program by its "
          + "path from the root"
        // whose call says that it is to have none is told of the call
        for (environment, wanted) in [
          (ProgramEnvironment.ofThisProcess(), itHasNone),
          (.ofThisProcess(adding: ["A": "1"], leavingOut: ["HOME"]), itHasNone),
          (.ofThisProcess(leavingOut: ["PATH"]), itIsGivenNone),
          (.ofThisProcess(adding: ["PATH": "/bin"], leavingOut: ["PATH"]), itIsGivenNone),
          (.only(["A": "1"]), itIsGivenNone),
        ] {
          let refused = #expect(throws: Refused.self) {
            try programOnPath("sh", environment: environment)
          }
          #expect(refused?.notOnThePath == nil)
          #expect(refused?.description == wanted)
          #expect(
            refusal { try run(["sh"], environment: environment, output: nowhere, errors: nowhere) }
              == "cannot start sh: \(wanted)")
        }
        let onThePathGiven = try programOnPath("sh", environment: .only(["PATH": "/bin"]))
        #expect(onThePathGiven == "/bin/sh")
        let byItsPath = try programOnPath("/bin/sh")
        #expect(byItsPath == "/bin/sh")
      })
  }
}

@Test func aProgramIsNotGivenTheVariablesLeftOut() throws {
  let words = ["sh", "-c", #"echo "${HOME:-none} ${A:-none}""#]
  let answered = try answer(
    words, environment: .ofThisProcess(adding: ["A": "1"], leavingOut: ["HOME", "A"]))
  #expect(answered == "none none")
}

/// `env` is started with no shell between, which would add variables of its own.
@Test(arguments: [[:], ["A": "1", "PATH": "/usr/bin"]])
func aProgramGivenOnlySomeVariablesHasThoseAndNoOther(variables: [String: String]) throws {
  // by its path, as the variables need hold no PATH
  let printed = try answer(["/usr/bin/env"], environment: .only(variables))
  let lines = printed.split(separator: "\n").map(String.init).sorted()
  // told by its count alone, as what this process's own environment holds may be keys
  let isWhatWasGiven = lines == variables.map { "\($0)=\($1)" }.sorted()
  #expect(isWhatWasGiven, "env printed \(lines.count) lines for \(variables.count) variables")
}

/// As a test of a server's own ending at SIGTERM asks for it.
@Test(arguments: [("trap 'exit 3' TERM", End.exited(3)), ("trap - TERM", .signaled(SIGTERM))])
func aProgramAskedToEndGivesTheEndItComesTo(atTheSignal: String, wanted: End) throws {
  try inFolder { folder in
    let ready = "\(folder)/ready"
    var running = try Running(
      ["sh", "-c", atTheSignal + #"; : > "$1"; "# + runningInAShell, "sh", ready],
      output: nowhere, errors: nowhere)
    try waitForFile(ready)
    running.askToEnd()
    let itsEnd = try running.wait(stoppingAfter: timeThatOnlyAFaultTakes)
    #expect(itsEnd == wanted)
  }
}

/// One that handles signals as this library does would end at once at a second, its cleanup undone.
@Test func aProgramAskedToEndTwiceAndThenPastItsTimeIsSentOneSignal() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    var running = try Running(
      [
        "sh", "-c",
        #"trap 'echo asked >> "$1"' TERM; : > "$1.ready"; "# + runningInAShell, "sh", file,
      ], output: nowhere, errors: nowhere, endingWithin: .seconds(1))
    try waitForFile("\(file).ready")
    running.askToEnd()
    // a second sent before the first is taken would be one with it. Bounded, as one never sent writes nothing
    let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
    func written() -> String { (try? String(contentsOfFile: file, encoding: .utf8)) ?? "" }
    while written().isEmpty, ContinuousClock.now < limit { usleep(10_000) }
    try #require(written() == "asked\n")
    running.askToEnd()
    let itsEnd = try running.wait(stoppingAfter: .seconds(1))
    #expect(itsEnd == .stoppedByThisProcess(Stop(after: .seconds(1), isKilled: true)))
    #expect(written() == "asked\n")
  }
}

/// Its time begins with the wait that meets its bound, so an ask alone kills nobody, however long ago it was.
@Test func aProgramAskedToEndRunsOnPastItsTimeUntilACallEndsIt() throws {
  try inFolder { folder in
    let ready = "\(folder)/ready"
    var running = try Running(
      ["sh", "-c", #"trap '' TERM; : > "$1"; "# + runningInAShell, "sh", ready], output: nowhere,
      errors: nowhere, endingWithin: .milliseconds(100))
    try waitForFile(ready)
    running.askToEnd()
    switch try running.wait(upTo: .milliseconds(500)) {
    case .ended(let end):
      Issue.record(
        "wait(upTo: .milliseconds(500)) after askToEnd() gave the end \(end) of a shell that ignores SIGTERM, and is to give the program back, as that runs on until end() kills it"
      )
    case .running(let still):
      let itsEnd = try still.end()
      #expect(itsEnd == .stoppedByThisProcess(Stop(after: nil, isKilled: true)))
    }
  }
}

@Test func aProgramThatHadEndedByItselfBeforeItIsAskedToGivesItsOwnEnd() throws {
  var running = try Running(
    ["sh", "-c", "exit 4"], output: .ofThisProcess, errors: .ofThisProcess)
  let endThere = try endOnceThere(of: running)
  try #require(endThere == .exited(4))
  running.askToEnd()
  let itsEnd = try running.wait(stoppingAfter: timeThatOnlyAFaultTakes)
  #expect(itsEnd == .exited(4))
}

/// The third gives its parent a status of more than 8 bits, of which a wait keeps the last 8.
@Test(arguments: [
  ("exit 3", End.exited(3)), ("kill -KILL $$", .signaled(SIGKILL)),
  ("exec perl -e 'exit 300'", .exited(44)),
])
func howAProgramEndedIsAskedAgainAndAgainAndLeftToTheWait(script: String, wanted: End) throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let program = try Running(
      runningUntilThere(file, then: script), output: nowhere, errors: nowhere)
    let endByNow = try program.howItEnded()
    #expect(endByNow == nil)
    let endByNowOnceMore = try program.howItEnded()
    #expect(endByNowOnceMore == nil)
    try Data().write(to: URL(fileURLWithPath: file))
    let endThere = try endOnceThere(of: program)
    #expect(endThere == wanted)
    let endByNowOnceThere = try program.howItEnded()
    #expect(endByNowOnceThere == wanted)
    let itsEnd = try program.wait(stoppingAfter: timeThatOnlyAFaultTakes)
    #expect(itsEnd == wanted)
  }
}

func refusalOfTheEndTakenElsewhere(_ pid: Int32) -> String {
  causeOfTheEndTakenElsewhere(pid) + ". " + isSentNothingMore(leftBy: pid)
}

/// Of what is left of a program whose end this process took by another way.
func isSentNothingMore(leftBy pid: Int32) -> String {
  "What the program \(pid) left, in its group and in groups of its own, may still run and is sent nothing any more, as this process "
    + "took the end of the program by another way and its number may be another's by now: look for it with ps -eo pid,ppid,pgid,args, by the pgid "
    + "\(pid) where that is not another's and else by its words, and end what you know to be the program's"
}

private func causeOfTheEndTakenElsewhere(_ pid: Int32) -> String {
  "cannot wait for the program \(pid): No child processes: this process took its end by another way, as by a wait of its own "
    + "for any child (waitpid(-1, …)), or has ignored SIGCHLD at some time since the start: leave the wait for the programs "
    + "of this library to the library, and SIGCHLD at its default"
}

/// Neither gives a made-up end, nor nil as of a program that runs.
@Test func theEndOfAProgramThatThisProcessWaitedForByAnotherWayIsRefused() throws {
  let program = try Running(["true"], output: .ofThisProcess, errors: .ofThisProcess)
  let pid = program.pid
  try #require(waitpid(pid, nil, 0) == pid)
  var refusals: [String] = []
  do {
    let end = try program.howItEnded()
    refusals.append("none: \(String(describing: end))")
  } catch { refusals.append("\(error)") }
  do {
    let end = end(of: try program.wait(upTo: .zero))
    refusals.append("none: \(String(describing: end))")
  } catch { refusals.append("\(error)") }
  #expect(refusals == [refusalOfTheEndTakenElsewhere(pid), refusalOfTheEndTakenElsewhere(pid)])
}

/// For a caller that does more about it than to print the words. No way that throws for it leaves the value out.
@Test(arguments: [
  "howItEnded", "wait", "end", "endWhatItStartedThenItself", "killThenEndWhatItStarted",
])
func theRefusalOfAnEndTakenByAnotherWayHasAsAValueThatNothingIsSentAnyMore(call: String) throws {
  let program = try Running(["true"], output: nowhere, errors: nowhere)
  let pid = program.pid
  try #require(waitpid(pid, nil, 0) == pid)
  var refused: Refused?
  do {
    switch call {
    case "howItEnded": _ = try program.howItEnded()
    case "wait": _ = try program.wait(stoppingAfter: timeThatOnlyAFaultTakes)
    case "end": _ = try program.end()
    case "endWhatItStartedThenItself": _ = try program.endWhatItStartedThenItself()
    default: _ = try program.killThenEndWhatItStarted()
    }
  } catch { refused = error as? Refused }
  #expect(refused?.mayStillRun == MayStillRun(program: pid, isEndTakenElsewhere: true))
  #expect(refused?.end == nil)
}

@Test func twoProgramsAreLookedAtInTurnUntilOneHasEnded() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let server = try Running(sleeping, output: nowhere, errors: nowhere)
    let second = try Running(
      runningUntilThere(file, then: "exit 4"), output: nowhere, errors: nowhere)
    let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
    var ends: (server: End?, second: End?) = (nil, nil)
    var looks = 0
    while true {
      ends = (try server.howItEnded(), try second.howItEnded())
      looks += 1
      if ends.server != nil || ends.second != nil || ContinuousClock.now > limit { break }
      // each was looked at while both ran
      if looks == 2 { try Data().write(to: URL(fileURLWithPath: file)) }
      usleep(10_000)
    }
    #expect(looks > 2)
    #expect(ends.second == .exited(4))
    #expect(ends.server == nil)
  }
}

/// A wait leaves both. One in a group of its own is named as the program's no more once that has ended.
@Test(arguments: [(group: "", isLeft: false), (group: "setpgrp(0, 0);", isLeft: true)])
func aProgramThatHasEndedAndIsLetGoOfTakesWhatItLeftInItsGroupWithIt(group: String, isLeft: Bool)
  throws
{
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    let child =
      group + #"open(F, ">$ARGV[0].part"); print F $$; close F; "#
      + #"rename("$ARGV[0].part", $ARGV[0]); exec("sleep", "\#(secondsThatAProgramRuns)")"#
    let program = try Running(
      [
        "sh", "-c",
        #"perl -e "$1" "$2" & "# + holdingInAShell(untilThereIs: #""$2""#),
        "sh", child, pidFile,
      ],
      output: nowhere, errors: nowhere,
      endingWithin: timeThatOnlyAFaultTakes)
    let endThere = try endOnceThere(of: program)
    try #require(endThere == .exited(0))
    let left = try processNamed(in: pidFile)
    // one that is gone here is not looked for again: its number may be another process's by then
    try #require(try isRunning(left))
    _ = consume program
    let isKilled = try wasRunningAndIsKilled(left)
    #expect(isKilled == isLeft)
  }
}

/// As a wait for one that ends by itself does. The one in the program's group ignores the signal, which reaches it there. The one in
/// a group of its own does not, so that it would end if its group were asked too.
@Test(arguments: [#"$SIG{TERM} = "IGNORE";"#, "setpgrp(0, 0);"])
func aProgramThatEndsAsItIsAskedToLeavesWhatItStartedRunning(whyItStays: String) throws {
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    let child =
      whyItStays + #" open(F, ">$ARGV[0].part"); print F $$; close F; "#
      + #"rename("$ARGV[0].part", $ARGV[0]); exec("sleep", "\#(secondsThatAProgramRuns)")"#
    var running = try Running(
      ["sh", "-c", #"perl -e "$1" "$2" & wait"#, "sh", child, pidFile],
      output: nowhere, errors: nowhere)
    try waitForFile(pidFile)
    let left = try processNamed(in: pidFile)
    running.askToEnd()
    let itsEnd = try running.wait(stoppingAfter: timeThatOnlyAFaultTakes)
    #expect(itsEnd == .signaled(SIGTERM))
    #expect(try wasRunningAndIsKilled(left))
  }
}

private enum CallThatGivesTheEnd: CaseIterable {
  case wait, waitUpTo, waitWithNoBound, howItEndedAndThenAWaitOfNoTime, run, attempt,
    attemptInBytes, attemptInOneLog, answer
}

/// With no signal come, and the program asked nothing. What it started writes nowhere, as the files it would write into are
/// those of the calls that give what it printed.
@Test(arguments: CallThatGivesTheEnd.allCases, ["", "setpgrp(0, 0);"])
private func aCallThatGivesTheEndOfAProgramLeavesRunningWhatThatStarted(
  call: CallThatGivesTheEnd, group: String
) throws {
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    let child =
      group + #"open(F, ">$ARGV[0].part"); print F $$; close F; "#
      + #"rename("$ARGV[0].part", $ARGV[0]); exec("sleep", "\#(secondsThatAProgramRuns)")"#
    // it ends once what it started is there
    let script =
      #"perl -e "$1" "$2" > /dev/null 2>&1 & "#
      + holdingInAShell(untilThereIs: #""$2""#)
    let words = ["sh", "-c", script, "sh", child, pidFile]
    let bound = timeThatOnlyAFaultTakes
    func started() throws -> Running { try Running(words, output: nowhere, errors: nowhere) }
    switch call {
    case .wait:
      let itsEnd = try started().wait(stoppingAfter: bound)
      #expect(itsEnd == .exited(0))
    case .waitUpTo:
      let itsEnd = end(of: try started().wait(upTo: bound))
      #expect(itsEnd == .exited(0))
    case .waitWithNoBound:
      let itsEnd = try started().waitWithNoBound()
      #expect(itsEnd == .exited(0))
    case .howItEndedAndThenAWaitOfNoTime:
      let program = try started()
      let endThere = try endOnceThere(of: program)
      try #require(endThere == .exited(0))
      let itsEnd = end(of: try program.wait(upTo: .zero))
      #expect(itsEnd == .exited(0))
    case .run: try run(words, output: nowhere, errors: nowhere, stoppingAfter: bound)
    case .attempt:
      let itsEnd = try attempt(words, stoppingAfter: bound).end
      #expect(itsEnd == .exited(0))
    case .attemptInBytes:
      let itsEnd = try attemptInBytes(words, stoppingAfter: bound).end
      #expect(itsEnd == .exited(0))
    case .attemptInOneLog:
      let itsEnd = try attemptInOneLog(words, stoppingAfter: bound).end
      #expect(itsEnd == .exited(0))
    case .answer:
      let answered = try answer(words, stoppingAfter: bound)
      #expect(answered.isEmpty)
    }
    #expect(try wasRunningAndIsKilled(processNamed(in: pidFile)))
  }
}

/// The child does not ignore the signal, and nothing else ends it: a wait that gives the end leaves what runs.
@Test func whatAProgramStartedInItsGroupIsAskedToEndWithIt() throws {
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    var running = try Running(
      [
        "sh", "-c",
        #"sleep \#(secondsThatAProgramRuns) & echo $! > "$1.part"; mv "$1.part" "$1"; wait"#, "sh",
        pidFile,
      ],
      output: nowhere, errors: nowhere)
    try waitForFile(pidFile)
    let child = try processNamed(in: pidFile)
    running.askToEnd()
    let itsEnd = try running.wait(stoppingAfter: timeThatOnlyAFaultTakes)
    #expect(itsEnd == .signaled(SIGTERM))
    #expect(try hasEndedOrIsKilled(child))
  }
}

/// The words of a program that starts another in a group of its own, which ignores SIGTERM and writes its number to the file.
/// At a SIGTERM the program itself ends, or, where it goes on, the process between the two, whose number is in the file
/// beside, `.between`. Either way nothing links the one in the group of its own to the program after that. One that goes on
/// ends by itself once `.may-end` is there.
private func startingOneInAnotherGroup(goesOn: Bool, writingItsNumberTo file: String) -> [String] {
  let child =
    #"setpgrp(0, 0); $SIG{TERM} = "IGNORE"; open(F, ">$ARGV[0].part"); print F $$; close F; "#
    + #"rename("$ARGV[0].part", $ARGV[0]); exec("sleep", "\#(secondsThatAProgramRuns)")"#
  return goesOn
    ? [
      "sh", "-c",
      #"trap : TERM; sh -c 'echo $$ > "$2.between"; perl -e "$1" "$2" & wait' sh "$1" "$2" & "#
        + holdingInAShell(untilThereIs: #""$2.may-end""#),
      "sh", child, file,
    ] : ["sh", "-c", #"perl -e "$1" "$2" & wait"#, "sh", child, file]
}

/// What ends at the ask, the program itself or the process between it and the child, no longer links the child to the
/// program.
@Test(arguments: [false, true])
func aProgramAskedToEndAndLetGoOfTakesWhatItHadStartedInAnotherGroupWithIt(goesOn: Bool) throws {
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    var running = try Running(
      startingOneInAnotherGroup(goesOn: goesOn, writingItsNumberTo: pidFile),
      output: nowhere, errors: nowhere, endingWithin: .seconds(1))
    try waitForFile(pidFile)
    let started = try processNamed(in: pidFile)
    running.askToEnd()
    if goesOn {
      let between = try processNamed(in: "\(pidFile).between")
      #expect(try hasEndedOnceThere(between))
      let itsEnd = try running.end()
      #expect(itsEnd == .stoppedByThisProcess(Stop(after: nil, isKilled: true)))
    } else {
      let endThere = try endOnceThere(of: running)
      #expect(endThere == .signaled(SIGTERM))
      // one that is gone here is not looked for again: its number may be another process's by then
      try #require(try isRunning(started))
      _ = consume running
    }
    #expect(try hasEndedOrIsKilled(started))
  }
}

/// The second is made once nothing links the child to the program, so that it finds none of what the first did.
@Test func aSecondAskToEndKeepsWhatTheProgramHadStartedAtTheFirst() throws {
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    var running = try Running(
      startingOneInAnotherGroup(goesOn: true, writingItsNumberTo: pidFile),
      output: nowhere, errors: nowhere, endingWithin: .seconds(1))
    try waitForFile(pidFile)
    let started = try processNamed(in: pidFile)
    running.askToEnd()
    #expect(try hasEndedOnceThere(processNamed(in: "\(pidFile).between")))
    running.askToEnd()
    _ = consume running
    #expect(try hasEndedOrIsKilled(started))
  }
}

/// One started in a group of its own is among them, as `swift test` starts the process that holds its tests, and none of
/// another program is.
@Test func theProcessesOfAProgramAreItsOwnAndThoseItStarted() throws {
  try inFolder { folder in
    let pids = "\(folder)/pids"
    // the shell starts perl, which leads a group of its own and starts sleep
    let child =
      #"setpgrp(0, 0); $s = fork() // die; exec("sleep", "\#(secondsThatAProgramRuns)") unless $s; open(F, ">$ARGV[0].part"); "#
      + #"print F getppid(), " $$ $s"; close F; rename("$ARGV[0].part", $ARGV[0]); wait"#
    let other = try Running(sleeping, output: nowhere, errors: nowhere)
    let running = try Running(
      ["sh", "-c", #"perl -e "$1" "$2" & wait"#, "sh", child, pids], output: nowhere,
      errors: nowhere)
    try waitForFile(pids)
    let started = try String(contentsOfFile: pids, encoding: .utf8).split(separator: " ")
      .compactMap { Int32($0) }
    try #require(started.count == 3)
    let found = try running.processes()
    #expect(found == started, "\(found)")
    #expect(found.first == running.pid)
    let numbers = try other.processes()
    #expect(numbers == [other.pid])
  }
}

/// As `swift test` holds what its tests printed until the process of the tests, in a group of its own, has ended. One
/// that ignores the signal is killed, and one the other started, in a further group, is ended with it.
@Test(arguments: ["DEFAULT", "IGNORE"])
func aProgramEndedAfterWhatItStartedWritesWhatItHolds(ofTheSignal: String) throws {
  try inFolder { folder in
    let pids = "\(folder)/pids"
    let output = "\(folder)/output"
    let child =
      #"$SIG{TERM} = $ARGV[1]; setpgrp(0, 0); $| = 1; print "held\n"; $s = fork() // die; "#
      + #"unless ($s) { setpgrp(0, 0); close STDOUT; sleep 1 for 1..\#(secondsThatAProgramRuns); exit } "#
      + #"select(undef, undef, undef, 0.1) while getpgrp($s) != $s; open(F, ">$ARGV[0].part"); "#
      + #"print F "$$ $s"; close F; rename("$ARGV[0].part", $ARGV[0]); sleep 1 for 1..\#(secondsThatAProgramRuns)"#
    func written(endingWithin grace: Duration) throws -> String {
      let running = try Running(
        ["sh", "-c", #"x=$(perl -e "$1" "$2" "$3"); echo "$x""#, "sh", child, pids, ofTheSignal],
        output: .file(output), errors: nowhere, endingWithin: grace)
      try waitForFile(pids)
      let started = try String(contentsOfFile: pids, encoding: .utf8).split(separator: " ")
        .compactMap { Int32($0) }
      try FileManager.default.removeItem(atPath: pids)
      try #require(started.count == 2)
      let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
      #expect(textOfOutput.isEmpty)
      _ = try running.endWhatItStartedThenItself()
      for process in started { #expect(try hasEndedOrIsKilled(process)) }
      return try String(contentsOfFile: output, encoding: .utf8)
    }
    if ofTheSignal == "DEFAULT" {
      let textWritten = try written(endingWithin: timeThatOnlyAFaultTakes)
      #expect(textWritten == "held\n")
      return
    }
    // one that ignores the signal is killed once this time is over, and the program has as much then to write what it holds:
    // a time that only a fault takes would be waited out each time
    let held = try withTheFirstBound(byWhichTheProgram: "had written what it holds") { bound in
      let written = try written(endingWithin: bound)
      return written.isEmpty ? nil : written
    }
    #expect(held == "held\n")
  }
}

/// As where a program between starts `swift test` in a group of its own: it is left to write what it holds.
@Test func aProcessLeftOutOfThoseToEndFirstWritesWhatItHolds() throws {
  try inFolder { folder in
    let output = "\(folder)/output"
    let ownGroup = #"setpgrp(0, 0); exec(@ARGV)"#
    let holder =
      #"x=$(perl -e "$1" sh -c 'echo held; echo $$ > "$1.part"; mv "$1.part" "$1"; exec sleep \#(secondsThatAProgramRuns)' sh "$2"); echo "$x""#
    let running = try Running(
      [
        "sh", "-c", #"perl -e "$1" sh -c "$2" sh "$1" "$3"; echo last"#, "sh", ownGroup, holder,
        "\(folder)/pid",
      ], output: .file(output), errors: nowhere, endingWithin: timeThatOnlyAFaultTakes)
    try waitForFile("\(folder)/pid")
    let innermost = try processNamed(in: "\(folder)/pid")
    _ = try running.endWhatItStartedThenItself { $0 == innermost }
    let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
    #expect(textOfOutput == "held\nlast\n")
    #expect(try !isRunning(innermost))
  }
}

/// As `swift test` starts the tests of the next target once those of one have ended.
@Test func eachThatAProgramStartsAsItIsToEndIsEndedToo() throws {
  try inFolder { folder in
    let output = "\(folder)/output"
    let child =
      #"setpgrp(0, 0); $| = 1; print "held "; open(F, ">$ARGV[0]"); close F; sleep 1 for 1..\#(secondsThatAProgramRuns)"#
    let running = try Running(
      [
        "sh", "-c", #"for n in 1 2 3; do x="$x$(perl -e "$1" "$2")"; done; echo "$x""#, "sh", child,
        "\(folder)/first",
      ], output: .file(output), errors: nowhere, endingWithin: timeThatOnlyAFaultTakes)
    try waitForFile("\(folder)/first")
    _ = try running.endWhatItStartedThenItself()
    let written = try String(contentsOfFile: output, encoding: .utf8)
    // the later ones may be ended before they print
    #expect(written.hasPrefix("held"), "\(written)")
  }
}

@Test func aProgramThatGoesOnAfterWhatItStartedHasEndedIsEndedToo() throws {
  let began = ContinuousClock.now
  let running = try Running(
    sleeping, output: nowhere, errors: nowhere, endingWithin: .seconds(1))
  let pid = running.pid
  _ = try running.endWhatItStartedThenItself()
  // one that is waited for until it ends by itself takes longer
  #expect(ContinuousClock.now - began < timeThatOnlyAFaultTakes)
  #expect(try hasEndedOnceThere(pid))
}

/// For perl, to lead a group of its own, to write its number to the file of its first word, and to run for `secondsThatAProgramRuns`.
private let runningInAGroupOfItsOwn =
  #"setpgrp(0, 0); open(F, ">$ARGV[0].part"); print F $$; close F; rename("$ARGV[0].part", $ARGV[0]); "#
  + #"exec("sleep", "\#(secondsThatAProgramRuns)")"#

/// Whether it ends by itself or past its seconds, nothing of it is left. It ends by itself as soon as the child in the other
/// group has ended, and writes what it holds of that one's.
@Test func whatAProgramThatEndsAfterWhatItStartedLeftInItsGroupIsEndedToo() throws {
  try inFolder { folder in
    let (child, left, output) = ("\(folder)/child", "\(folder)/left", "\(folder)/output")
    let running = try Running(
      [
        "sh", "-c",
        #"sleep \#(secondsThatAProgramRuns) & echo $! > "$3"; x=$(echo held; exec perl -e "$1" "$2"); echo "$x""#,
        "sh",
        runningInAGroupOfItsOwn, child, left,
      ], output: .file(output), errors: nowhere, endingWithin: timeThatOnlyAFaultTakes)
    try waitForFile(child)
    _ = try running.endWhatItStartedThenItself()
    #expect(try !wasRunningAndIsKilled(processNamed(in: left)))
    let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
    #expect(textOfOutput == "held\n")
  }
}

/// It ends by itself as soon as the one that is ended first has.
@Test func whatIsLeftOutOfThoseToEndFirstIsEndedOnceTheProgramHasEndedByItself() throws {
  try inFolder { folder in
    let (first, leftOut) = ("\(folder)/first", "\(folder)/left-out")
    let running = try Running(
      [
        "sh", "-c", #"perl -e "$1" "$3" & perl -e "$1" "$2" & wait $!"#, "sh",
        runningInAGroupOfItsOwn, first, leftOut,
      ], output: nowhere, errors: nowhere, endingWithin: timeThatOnlyAFaultTakes)
    try waitForFile(first)
    try waitForFile(leftOut)
    let endedFirst = try processNamed(in: first)
    _ = try running.endWhatItStartedThenItself { $0 == endedFirst }
    #expect(try !wasRunningAndIsKilled(processNamed(in: leftOut)))
  }
}

/// The process between the program and the one in the other group ends after the first look, so no later look finds that
/// one. The program has that process alone and does not wait for it: the first look asks of the two, and each later one of
/// it alone. The program ends by itself after the third time it is asked, which is in the second look.
@Test func whatTheFirstLookAloneFoundIsEndedOnceTheProgramHasEndedByItself() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let script = #"""
      my ($child, $file) = @ARGV;
      my $end = time + \#(secondsThatAProgramRuns);
      sub hold_until_there { until (-e $_[0]) { exit 5 if time > $end; select(undef, undef, undef, 0.05) } }
      defined(my $between = fork) or exit 5;
      if (!$between) {
        defined(my $started = fork) or exit 5;
        if (!$started) { exec("perl", "-e", $child, $file) or exit 5 }
        hold_until_there("$file.between-may-end");
        exit 0;
      }
      hold_until_there("$file.may-end");
      """#
    let running = try Running(
      ["perl", "-e", script, runningInAGroupOfItsOwn, file], output: nowhere, errors: nowhere,
      endingWithin: timeThatOnlyAFaultTakes)
    try waitForFile(file)
    let found = try running.processes()
    try #require(found.count == 3, "\(found)")
    var asked: [Int32] = []
    var isBetweenEnded = Result<Bool, any Error>.success(false)
    _ = try running.endWhatItStartedThenItself { process in
      asked.append(process)
      if asked.count == 1 {
        isBetweenEnded = Result {
          try Data().write(to: URL(fileURLWithPath: "\(file).between-may-end"))
          return try hasEndedOnceThere(found[1])
        }
      }
      if asked.count == 3 {
        // where it is not written the program is ended past its seconds, and what follows fails the test
        try? Data().write(to: URL(fileURLWithPath: "\(file).may-end"))
      }
      return false
    }
    #expect(try !wasRunningAndIsKilled(found[2]))
    #expect(try isBetweenEnded.get())
    #expect(asked.prefix(3) == [found[1], found[2], found[1]])
  }
}

/// What lost its parent at the ask is found by no look after it.
@Test func aProgramAskedToEndAndThenEndedAfterWhatItStartedTakesWhatItHadStartedAtTheAskWithIt()
  throws
{
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    var running = try Running(
      startingOneInAnotherGroup(goesOn: true, writingItsNumberTo: pidFile), output: nowhere,
      errors: nowhere, endingWithin: .seconds(1))
    try waitForFile(pidFile)
    let started = try processNamed(in: pidFile)
    running.askToEnd()
    #expect(try hasEndedOnceThere(processNamed(in: "\(pidFile).between")))
    try Data().write(to: URL(fileURLWithPath: "\(pidFile).may-end"))
    _ = try running.endWhatItStartedThenItself()
    #expect(try hasEndedOrIsKilled(started))
  }
}

#if os(Linux)
  /// The processes are files there. With none left to open what the program started in a group of its own is not found, so
  /// it runs on, and the program itself is ended all the same. After a signal the refusal is the signal's.
  @Test(arguments: FirstLookWithNoFile.allCases)
  func anEndAfterWhatAProgramStartedSaysWhereThatCouldNotBeLookedFor(when: FirstLookWithNoFile)
    throws
  {
    try inFolder { folder in
      let pids = "\(folder)/pids"
      // the program has as many seconds to end by itself as the place has in all, so that the place is stopped where the
      // library waits for that after a look that failed
      let text = try textInOneLog(
        of: try testProgram(
          in: .endsOneAfterWhatItStartedWithNoFileLeftToOpen(file: pids, when: when)),
        stoppingAfter: timeThatOnlyAFaultTakes,
        endingWith: .exited(when == .afterASignal ? 128 + SIGINT : 0))
      let numbers = try String(contentsOfFile: pids, encoding: .utf8).split(separator: " ")
        .compactMap { Int32($0) }
      try #require(numbers.count == 2)
      #expect(try !wasRunningAndIsKilled(numbers[0]))
      #expect(try wasRunningAndIsKilled(numbers[1]))
      // a refusal after a signal is of nothing that is to be mended
      let said =
        when == .afterASignal
        ? "refused: this process was asked to end by signal 2 (SIGINT). "
          + whatItStartedIsNotKnown(of: "\(numbers[0])")
        : "it ended with \(stoppedByItsCaller). \(whatItStartedIsNotKnown(of: "\(numbers[0])"))\(limitOfOpenFiles)\nthe work went on"
      #expect(text.hasSuffix("\n\(causeGiven)\n\(said)\ncleaned up"), "\(text)")
    }
  }

  /// It is the parent of nothing any more, so a look would name nothing of what it had started: no refusal takes its end away for that.
  /// Nor where it was asked to end once it had ended, nor where the look that is made as it is asked found that it had started
  /// nothing.
  @Test(
    arguments: CallThatEndsOneThatHadEnded.allCases,
    [HowItHadEnded.byItself, .byItselfAndWasAskedThen, .onceItWasAskedWithFilesLeftToOpenThen])
  func theEndOfOneThatHadEndedAndLeftNothingThatIsKnownIsGivenAlsoWhereNoProcessCanBeRead(
    call: CallThatEndsOneThatHadEnded, how: HowItHadEnded
  ) throws {
    let text = try textInOneLog(
      of: try testProgram(in: .endsOneThatHadEndedWithNoFileLeftToOpen(call: call, how: how)))
    let itsEnd =
      how == .onceItWasAskedWithFilesLeftToOpenThen ? "signal 15 (SIGTERM)" : "exit status 0"
    #expect(text == "it ended with \(itsEnd)\nthe work went on\ncleaned up")
  }

  /// What the program had started then was not found, and may run still. Its own end has no place for that, so it is a refusal, which gives
  /// both.
  @Test(arguments: CallThatEndsOneThatHadEnded.allCases)
  func anEndOfOneThatHadEndedOnceItWasAskedSaysWhereWhatItStartedCouldNotBeLookedFor(
    call: CallThatEndsOneThatHadEnded
  ) throws {
    let text = try textInOneLog(
      of: try testProgram(
        in: .endsOneThatHadEndedWithNoFileLeftToOpen(call: call, how: .onceItWasAsked)))
    let pid = try #require(
      text.firstMatch(of: /What the program ([0-9]+) had/)?.output.1, "\(text)")
    #expect(
      text
        == "its end is given: signal 15 (SIGTERM)\n\(causeGiven)\nrefused: sleep \(secondsThatAProgramRuns) had ended with signal 15 (SIGTERM) before this call sent it anything, and what it "
        + "had left was to be ended too. \(whatItStartedIsNotKnown(of: pid))\(limitOfOpenFiles)\ncleaned up"
    )
  }

  /// What a refusal says of the look that could not be made, and what mends it.
  private let notLookedFor =
    ", as the system's processes could not be read (no file was left to open): look for it with ps -eo "
    + "pid,ppid,pgid,args. Close files that this process holds open, or raise its limit of open files (ulimit -n)"

  /// What `processes()` and the stop of the program give with no file left to open: nil where the first throws nothing, or the second throws.
  /// Nothing is printed or recorded before files may be opened again.
  private func withNoFileLeft(
    namesTheProcessesAndEnds program: consuming Running
  ) throws -> (refused: Refused?, end: End?) {
    let putBack = try LimitOfThisProcess.ofOpenFiles.lower(to: 3)
    var refused: Refused?
    do { _ = try program.processes() } catch { refused = error as? Refused }
    let end: End?
    do { end = try program.end() } catch { end = nil }
    try putBack()
    return (refused, end)
  }

  /// A caller that says both compares them, to say the cause once. In a process of its own, whose limit of open files is lowered.
  @Test func theCauseThatProcessesIsRefusedForEqualsThatOfAStopAtTheSameMoment() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          let (thrown, end) = try withNoFileLeft(
            namesTheProcessesAndEnds: Running(
              ["sleep", "\(secondsThatAProgramRuns)"], output: nowhere, errors: nowhere))
          let refused = try #require(thrown, "processes() was to throw with no file left to open")
          guard case .stoppedByThisProcess(let stop)? = end else {
            Issue.record(
              "end() was to give the stop of the program, and gave \(end.map { "\($0)" } ?? "none")"
            )
            return
          }
          let why = try #require(refused.whyItsProcessesCannotBeNamed)
          #expect(why == stop.mayStillRun?.notKnown)
          #expect(why.why == "no file was left to open")
          #expect(why.when == .atThisCall)
          #expect(why.mend != nil)
          #expect(refused.mayStillRun == nil)
          #expect(refused.end == nil)
          let reworded = refused.replacingDescription(with: "its processes are not known")
          #expect(reworded.whyItsProcessesCannotBeNamed == why)
        })
    }
  }

  /// A program is asked by its number, and named by it, with no look at the others. Those it runs as cannot be told.
  @Test func aProgramIsNamedAndAskedToEndWhereTheProcessesCannotBeRead() throws {
    let text = try textInOneLog(of: try testProgram(in: .asksOneToEndWithNoFileLeftToOpen))
    let pid = try #require(text.firstMatch(of: /^its number is ([0-9]+)\n/)?.output.1, "\(text)")
    #expect(
      text
        == "its number is \(pid)\nasked what it runs as: what the program \(pid) had started cannot be named"
        + notLookedFor
        + "\nit ended with signal 15 (SIGTERM)\nthe work went on\ncleaned up")
  }

  /// The program is ended as ever, and what it started in a group of its own runs on, which each says by its end.
  @Test(arguments: [CallThatEndsPastABoundOrAtOnce.killThenEndWhatItStarted, .wait])
  func aCallThatEndsAProgramSaysWhereWhatThatStartedCouldNotBeLookedFor(
    call: CallThatEndsPastABoundOrAtOnce
  ) throws {
    try inFolder { folder in
      let pids = "\(folder)/pids"
      let text = try textInOneLog(
        of: try testProgram(in: .endsOneWithNoFileLeftToOpen(file: pids, call: call)))
      let numbers = try String(contentsOfFile: pids, encoding: .utf8).split(separator: " ")
        .compactMap { Int32($0) }
      try #require(numbers.count == 2)
      // not killed by its number, which was given back, so that another process may have it
      #expect(try !isRunning(numbers[0]))
      #expect(try wasRunningAndIsKilled(numbers[1]))
      let end = call == .wait ? stoppedAfter1Second : "its stop by its caller: \(isKilled)"
      // the program's shell may say before it that what it started was ended
      #expect(
        text.hasSuffix(
          "\n\(causeGiven)\nit ended with \(end). \(whatItStartedIsNotKnown(of: "\(numbers[0])"))\(limitOfOpenFiles)\nthe work went on\n"
            + "cleaned up"), "\(text)")
    }
  }

  /// The calls that give what a program printed have opened its files before the start, and give it all the same.
  @Test(arguments: [
    CallThatEndsPastABoundOrAtOnce.run, .attempt, .attemptInBytes, .attemptInOneLog, .answer,
  ])
  func eachWayOfRunningAProgramSaysWhereWhatItStartedCouldNotBeLookedForPastTheBound(
    call: CallThatEndsPastABoundOrAtOnce
  ) throws {
    let given = try textInOneLog(
      of: try testProgram(in: .endsOneWithNoFileLeftToOpen(file: "/dev/null", call: call)))
    let text = asWhereItWasNotKilled(given)
    let pid = try #require(
      text.firstMatch(of: /What the program ([0-9]+) had/)?.output.1, "\(text)")
    let end = "\(stoppedAfter1Second). \(whatItStartedIsNotKnown(of: pid))\(limitOfOpenFiles)"
    let printedNothing = call == .answer ? ". It printed no text" : ""
    #expect(
      text
        == (call == .attempt || call == .attemptInBytes || call == .attemptInOneLog
          ? "\(causeGiven)\nit ended with \(end)\nthe work went on\ncleaned up"
          : "its end is given: \(end)\n\(causeGiven)\nrefused: sleep \(secondsThatAProgramRuns) ended with \(end)\(printedNothing)\ncleaned up")
    )
  }

  /// Each prints into a folder of its own, whose name is made with no file to open, and has its own files open.
  @Test func twoAttemptsBegunWithFewFilesLeftToOpenGiveEachItsOwn() throws {
    try inFolder { folder in
      let text = try textInOneLog(
        of: try testProgram(in: .attemptsTwoAtOnceWithFewFilesLeftToOpen(file: "\(folder)/file")))
      #expect(
        text.split(separator: "\n").sorted()
          == ["cleaned up", "one printed one", "the work went on", "two printed two"], "\(text)")
    }
  }

  /// `attemptInOneLog` holds one file open while its program runs, and the others two: nothing more is needed. Not
  /// on macOS, where a start may open the program's files beside those that this process holds.
  @Test(arguments: [
    (CallThatGivesText.attempt, 2), (.attemptInBytes, 2), (.attemptInOneLog, 1), (.answer, 2),
  ])
  func aCallHasEnoughWithTheFilesThatItReads(call: CallThatGivesText, left: Int) throws {
    try inFolder { folder in
      let text = try saidWithFewFilesLeft(left, to: call, file: "\(folder)/file")
      let given =
        switch call {
        case .attempt: #"["printed", ""]"#
        case .attemptInBytes: #"["printed\n", ""]"#
        case .attemptInOneLog, .answer: #"["printed"]"#
        }
      #expect(text == "it gave \(given)\nthe work went on\ncleaned up")
    }
  }

  /// Something that the program left running makes the file shorter in the midst of the read, as the place says. On a machine
  /// that is held it may come too late, once all was read, which the file says: it is tried again then, and a test that it never
  /// came in time for fails.
  @Test(arguments: CallThatGivesText.allCases)
  func aTextThatIsMadeShorterAsTheCallReadsItIsRefused(call: CallThatGivesText) throws {
    for _ in 1...10 {
      let isRefused = try inFolder { folder in
        let file = "\(folder)/file"
        let text = try textInOneLog(
          of: try testProgram(in: .givesATextThatIsMadeShorterAsItIsRead(file: file, call: call)))
        try waitForFile(file)
        guard try String(contentsOfFile: file, encoding: .utf8) == "in time" else { return false }
        let held =
          call == .attemptInOneLog
          ? "but its output and its errors together held 62914560 bytes as it ended, and hold "
          : "but its output held 62914560 bytes as it ended, and holds "
        #expect(
          text.hasPrefix(
            "the end of its refusal: none\nthe end that is not its cause: exit status 0\nrefused: perl -e "
          ),
          "\(text.prefix(300))")
        #expect(text.contains(" ended with exit status 0, \(held)"), "\(text.suffix(800))")
        return true
      }
      if isRefused { return }
    }
    Issue.record(
      "\(call) had read all that its program printed before the file of that was made shorter, in each of 10 tries: the file is to be made shorter in the midst of the read in one of them, for the call to refuse it"
    )
  }

  /// As a program does that has closed its input: what it opens next has the number 0, and the program's file is not to be that.
  /// Another thread of this process may open something of its own meanwhile, which has that number then.
  @Test func theFileOfAProgramIsNotTheInputOfAProcessThatHasClosedItsOwn() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          close(0)
          let found = try attempt(["sh", "-c", "readlink /proc/$PPID/fd/0; :"])
          #expect(!found.output.contains("/process-runner-"), "\(found.output)")
        })
    }
  }

  /// The ask cannot be told of it, and the program goes on after it. By the time it is ended the processes can be read, but what the ask
  /// had ended by then links nothing to the program any more.
  @Test func theEndOfAProgramSaysThatWhatItStartedCouldNotBeLookedForAsItWasAsked() throws {
    try inFolder { folder in
      let text = try textInOneLog(
        of: try testProgram(
          in: .asksOneWithNoFileLeftToOpenAndEndsItOnceThereIs(file: "\(folder)/file")))
      let pid = try #require(text.firstMatch(of: /its number is ([0-9]+)\n/)?.output.1, "\(text)")
      let when = " as the program was asked to end"
      #expect(
        text.hasSuffix(
          "\(causeGiven.dropLast())\(when)\"\nit ended with its stop by its caller: \(isKilled). "
            + "\(whatItStartedIsNotKnown(of: pid, when: when))\(limitOfOpenFiles)\nthe work went on\ncleaned up"
        ), "\(text)")
    }
  }

  /// The first ask found none, as no file was left, and what the program had started then is not known. The second finds what still is
  /// linked to it, which the program's own end parts from it.
  @Test func aSecondAskLooksForWhatTheProgramStartedWhereTheFirstCouldNot() throws {
    try inFolder { folder in
      let file = "\(folder)/file"
      let text = try textInOneLog(
        of: try testProgram(in: .asksOneAgainOnceFilesCanBeOpened(file: file)))
      #expect(try hasEndedOrIsKilled(try processNamed(in: file)))
      #expect(
        text.contains(" had ended with exit status 4 before this call sent it anything"), "\(text)")
      #expect(text.contains("could not be read as the program was asked to end ("), "\(text)")
    }
  }

  /// The process is held at its end as the SIGKILL reaches it, or its group is refused each signal, as another user's is. The library
  /// waits 10 seconds for it and goes on, however short the time to end is. The place says whether its call took no less than both times: a
  /// machine that is held makes it take longer, so no upper bound is looked at. Of the program with one left in its own group and one in
  /// another it says whether that was no less than `Running.mostTimeToEnd(endingWithin:)`. Side by side, as each takes that long.
  @Test(arguments: ProcessThatCannotBeEnded.allCases)
  func aGroupThatIsStillThere10SecondsAfterTheSIGKILLIsToldByItsNumber(
    which: ProcessThatCannotBeEnded
  ) throws {
    try inFolder { folder in
      func text(givenToEnd seconds: Int) throws -> String {
        try textInOneLog(
          of: try testProgram(
            in: .endsOneOfWhichAProcessCannotBeEnded(
              file: "\(folder)/file\(seconds)", which: which, secondsToEnd: seconds)),
          endingWith: .exited(which == .afterASignal ? 128 + SIGINT : 0))
      }
      // the program itself ends at the ask where the process is in another group. That one is waited for as long, so a time that
      // only a fault takes would be waited out each time
      let isToEndAtTheAsk = which == .anotherGroup || which == .anotherGroupOfAnotherUser
      let text =
        isToEndAtTheAsk
        ? try withTheFirstBound(byWhichTheProgram: "had ended at the ask") { bound in
          let text = try text(givenToEnd: Int(bound / .seconds(1)))
          return text.contains(isKilled) ? nil : text
        } : try text(givenToEnd: 0)
      let numbers = try #require(
        text.firstMatch(of: /the program is ([0-9]+) and the process ([0-9]+)\n/)?.output, "\(text)"
      )
      let isAnotherUsers = which == .anotherGroupOfAnotherUser
      let group = which == .anotherGroup || isAnotherUsers ? numbers.2 : numbers.1
      let mayStillRun =
        which == .oneOfEachGroup
        ? "The process groups \(numbers.1), \(numbers.2) were still there 10 s after the SIGKILL: look at them with ps -eo "
          + "pgid,pid,ppid,stat,user,args | awk '$1 == \(numbers.1) || $1 == \(numbers.2)', where one whose stat begins with D (U on "
          + "macOS) waits for the system, as for a disk or a folder of the network, and is over once that answers"
        : isAnotherUsers
          ? "The process group \(group) runs as another user, so that this process may not end it: run kill -s TERM -- -\(group) as that "
            + "user or as root"
          : "The process group \(group) was still there 10 s after the SIGKILL: look at it with ps -eo pgid,pid,ppid,stat,user,args | awk "
            + "'$1 == \(group)', where one whose stat begins with D (U on macOS) waits for the system, as for a disk or a folder of the "
            + "network, and is over once that answers"
      let past = "its stop past its bound of 0.1 s: "
      let said =
        switch which {
        case .ownGroup, .oneOfEachGroup:
          "it ended with \(past)\(isKilled)\(saidOfItsBound). \(mayStillRun)\nthe work went on"
        case .ofOneThatHadEnded:
          "its end is given: exit status 4\nrefused: PROGRAM had ended with exit status 4 before this call sent it anything, and what it had "
            + "left was to be ended too. \(saidOfTheKillWithTheAdvice(of: "It")). \(mayStillRun)"
        // the kill that it tells of first is its own, of what that program left, and the last one is not
        case .ofOneThatASIGKILLHadEnded:
          "its end is given: signal 9 (SIGKILL)\nrefused: PROGRAM had ended with signal 9 (SIGKILL) before this call sent it anything, and "
            + "what it had left was to be ended too. \(saidOfTheKillWithTheAdvice(of: "It")). \(mayStillRun)\(saidOfASIGKILL)"
        case .afterASignal:
          "its end is given: nil\nrefused: this process was asked to end by signal 2 (SIGINT). PROGRAM, \(saidOfTheKill(of: "").dropFirst(2)). \(mayStillRun)"
        case .anotherGroup, .anotherGroupOfAnotherUser:
          "it ended with \(past)\(isAskedAlone)\(saidOfItsBound). \(mayStillRun)\nthe work went on"
        }
      let given =
        (which == .oneOfEachGroup
          ? "it was given the most time that an end takes: true\nits groups are \(numbers.1), \(numbers.2)"
          : "it was given its time to end and 10 seconds to be over: true\nits groups are \(group)")
        + "\(isAnotherUsers ? " of another user" : ""), and more is known not to be: true\n"
      // the program's words are a script of its own
      #expect(
        text.replacing(/sh -c .+?(?= had ended with|, or a process)/, with: "PROGRAM")
          .hasSuffix("\(given)\(said)\ncleaned up"), "\(text)")
      if which == .afterASignal {
        #expect(text.contains(", killed true, may still run: \(mayStillRun)\n"), "\(text)")
      }
    }
  }

  /// The first look is made and ends what the program started, which then ends by itself or is still there at the next.
  @Test func aLookAfterTheFirstThatCouldNotBeMadeIsSaidToo() throws {
    try inFolder { folder in
      let text = try textInOneLog(
        of: try testProgram(
          in: .endsOneAfterWhatItStartedUntilNoFileIsLeftToOpen(file: "\(folder)/file")))
      // the program's shell may say before it that what it started was ended
      #expect(text.contains("\(causeGiven)\n"), "\(text)")
      #expect(
        text.contains(
          " had started may still run, which is not known, as the system's processes could not be read"
        ),
        "\(text)")
      // it ended while the call ran, and by itself: the call had asked what it started alone
      if text.contains("refused: ") {
        #expect(
          text.contains(" before this call sent it anything, and what it had left "), "\(text)")
      }
    }
  }
#endif

/// The time to end and 10 seconds to be over once killed, for the program's own group and for the groups that it had started.
@Test func theMostTimeThatEndingAProgramTakesIsTwoTimesThatOfAGroup() throws {
  let byDefault = try Running.mostTimeToEnd()
  #expect(byDefault == .seconds(40))
  let ofNoTime = try Running.mostTimeToEnd(endingWithin: .zero)
  #expect(ofNoTime == .seconds(20))
  let ofOneAndAHalf = try Running.mostTimeToEnd(endingWithin: .milliseconds(1500))
  #expect(ofOneAndAHalf == .seconds(23))
}

/// A caller sets the time that a supervisor gives it by this: of -10 seconds it would be 0. Each refusal says which call it is of.
@Test func theMostTimeThatEndingAProgramTakesIsRefusedForATimeBelow0AsAStartIs() {
  let why =
    "-10 s, and a time is 0 or more: write .zero for a program that is killed as soon as it was asked to end"
  #expect(
    refusal { _ = try Running.mostTimeToEnd(endingWithin: .seconds(-10)) }
      == "mostTimeToEnd(endingWithin:) was given \(why)")
  #expect(
    refusal {
      _ = try Running(["true"], output: nowhere, errors: nowhere, endingWithin: .seconds(-10))
    } == "cannot start true: endingWithin: is \(why)")
}

/// The number of such a group may be given to another before the program itself is over. Here the one process of it leaves the group
/// once the program was asked, comes back to make one of that number, and only then lets the program end: that group is sent nothing.
/// The library sees that it is gone only where it looks meanwhile, and a machine may hold this process for that long: the group then
/// stays away for twice as long.
@Test func aGroupThatIsGoneWhileTheProgramEndsIsNotAskedByItsNumberAfter() throws {
  for secondsAway in [1, 2, 4, 8, 16, 32] {
    var isSentNothing = false
    try inFolder { folder in
      let file = "\(folder)/file"
      let script = #"""
        my ($file, $away, $program) = (@ARGV, $$);
        sub made { open(F, ">$_[0].part"); print F $$; close F; rename("$_[0].part", $_[0]) }
        sub hold { select(undef, undef, undef, $_[0]) }
        $SIG{TERM} = sub { made("$file.asked") };
        defined(my $child = fork) or exit 5;
        if (!$child) {
          $SIG{TERM} = "DEFAULT";
          setpgrp(0, 0) or exit 6;
          made($file);
          hold(0.01) until -e "$file.asked";
          # the library looks every 2 milliseconds
          setpgrp(0, $program) or exit 6;
          hold($away);
          setpgrp(0, 0) or exit 6;
          made("$file.back");
          hold(1) for 1 .. \#(secondsThatAProgramRuns);
          exit 0;
        }
        hold(0.01) until -e "$file.back";
        """#
      let program = try Running(
        ["perl", "-e", script, file, "\(secondsAway)"], output: nowhere, errors: nowhere,
        endingWithin: timeThatOnlyAFaultTakes)
      try waitForFile(file)
      let itsEnd = try program.end()
      #expect(itsEnd == .stoppedByThisProcess(Stop(after: nil, isKilled: false)))
      isSentNothing = try wasRunningAndIsKilled(processNamed(in: file))
    }
    // its process runs on then, and a SIGTERM would have ended it
    if isSentNothing { return }
  }
  Issue.record(
    "end() of a program whose other group was gone meanwhile sent SIGTERM to the group that was made after it with the same number, in each of 6 tries, and is to send that one nothing"
  )
}

/// Its number may be another's by then. Here it is that of its group still, which is sent nothing.
@Test(arguments: ["endWhatItStartedThenItself", "killThenEndWhatItStarted", "askToEnd", "let-go"])
func aProgramThatThisProcessWaitedForByAnotherWayIsRefusedAndNothingIsSentToItsNumber(call: String)
  throws
{
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    var program = try Running(
      ["sh", "-c", #"sleep \#(secondsThatAProgramRuns) & echo $! > "$1""#, "sh", pidFile],
      output: nowhere, errors: nowhere)
    let pid = program.pid
    try #require(waitpid(pid, nil, 0) == pid)
    let left = try processNamed(in: pidFile)
    var refusal = "none"
    do {
      switch call {
      case "killThenEndWhatItStarted": _ = try program.killThenEndWhatItStarted()
      case "endWhatItStartedThenItself": _ = try program.endWhatItStartedThenItself()
      case "askToEnd":
        program.askToEnd()
        _ = try program.howItEnded()
      default: _ = consume program
      }
    } catch { refusal = "\(error)" }
    #expect(try wasRunningAndIsKilled(left))
    // letting go of one cannot say it
    #expect(refusal == (call == "let-go" ? "none" : refusalOfTheEndTakenElsewhere(pid)))
  }
}

/// The one it started has ended, and is a process of the program's until that waits for it. The place gives them as
/// many seconds to end as it has itself in all, so that it is stopped where the library waits for one that has ended. It lets
/// the program end by itself at the second look.
@Test func aChildThatHasEndedAndThatItsProgramDoesNotWaitForIsNotWaitedFor() throws {
  try inFolder { folder in
    let text = try textInOneLog(
      of: try testProgram(in: .endsOneAfterAChildThatItDoesNotWaitFor(file: "\(folder)/file")),
      stoppingAfter: timeThatOnlyAFaultTakes)
    #expect(text == "the work went on\ncleaned up")
  }
}

#if os(Linux)
  /// As in a container whose first process waits for no child: what the program left is that one's once the program has
  /// ended, and stays a process of its group as it has ended too. In the program's own group and in another. The place has
  /// as many seconds in all as it gives the program, as above.
  @Test(arguments: ["", "setpgrp(0, 0)"])
  func whatAProgramLeftAndNobodyWaitsForIsNotWaitedForOnceItHasEnded(group: String) throws {
    try inFolder { folder in
      let text = try textInOneLog(
        of: try testProgram(
          in: .letsGoOfOneThatLeavesWhatNobodyWaitsFor(file: "\(folder)/file", first: group)),
        stoppingAfter: timeThatOnlyAFaultTakes)
      #expect(text == "the work went on\ncleaned up")
    }
  }

  /// The system says of it what it says of one that has ended and is not waited for, but that it has more threads. It
  /// ignores what asks it to end, so that it has to be killed.
  @Test(arguments: ["", "setpgrp(0, 0);"])
  func aProcessWhoseMainThreadAloneHasEndedIsEndedAsAnyThatRuns(group: String) throws {
    try inFolder { folder in
      let pidFile = "\(folder)/pid"
      let running = try Running(
        [
          "sh", "-c", #"perl -e "$@" & wait"#, "sh", group + "exec(@ARGV)",
        ] + testProgram(in: .runsOnAsItsMainThreadHasEnded(file: pidFile)), output: nowhere,
        errors: nowhere, endingWithin: .seconds(1))
      try waitForFile(pidFile)
      let process = try processNamed(in: pidFile)
      try #require(try isRunning(process))
      _ = consume running
      #expect(try hasEndedOrIsKilled(process))
    }
  }
#endif

#if os(Linux)
  /// As one that holds much memory may be. It is given no seconds to end, which are not those that it has to be over once it
  /// is killed. Its end is held back until the library has gone on without it, and the process makes no further call then: a
  /// program that nobody waits for is a zombie until this process ends.
  /// Its own number says that it is still there, also where no process can be read.
  @Test(arguments: EndOfOneHeldBack.allCases)
  func aKilledProgramThatIsNotOverInTimeIsWaitedForOnceItIsWithNoFurtherCall(call: EndOfOneHeldBack)
    throws
  {
    try inFolder { folder in
      let text = try textInOneLog(
        of: try testProgram(
          in: .holdsBackTheEndOfTheProgramOfAnotherPlace(file: "\(folder)/file", call: call)))
      var end = ""
      if call != .letGo {
        let pid = try #require(text.firstMatch(of: /the program ([0-9]+)/)?.output.1, "\(text)")
        let isThere =
          "The process group \(pid) was still there 10 s after the SIGKILL: look at it with ps -eo pgid,pid,ppid,stat,user,args | awk "
          + "'$1 == \(pid)', where one whose stat begins with D (U on macOS) waits for the system, as for a disk or a folder of the "
          + "network, and is over once that answers"
        let program = sleeping.joined(separator: " ")
        // the report is told of it with no end, as nothing gave this process one
        end =
          call == .waitAfterASignal
          ? "came first\nprograms signaled first\nended \(program) with an end not known, killed true, may still run: \(isThere)\n"
            + "the program \(pid) is refused: this process was asked to end by signal 2 (SIGINT). \(saidOfTheKill(of: program)). \(isThere)\n"
          : "the program \(pid) ended with its stop by its caller: \(isKilled). \(isThere); and what"
            + "\(whatItStartedIsNotKnown(of: pid).dropFirst("What".count))\(limitOfOpenFiles)\n"
      }
      #expect(
        text
          == "\(end)it was given 10 seconds to be over: true\nit was waited for with no further call\nthe work went on\ncleaned up\n"
          + "the other place ended with exit status \(call == .waitAfterASignal ? 128 + SIGINT : 0)\nthe work went on\ncleaned up"
      )
    }
  }
#endif

/// By a count, as no comparison of time tells the 1 second of its start from the library's own 10 on a machine that is held.
/// The program starts the next process 0.05 seconds after the last has ended. The library ends the first, and only then
/// begins to count the 1 second. In that time it ends 21 more at the most (at 0, 0.05 and so on to 1.0), and then one more,
/// where it had found time left just before that was over. A machine that is held has fewer ended and never more, and a
/// library that takes 10 seconds ends a hundred and more. That the program is given the whole second is held by the time,
/// which a machine that is held only makes longer.
@Test func aProgramThatStartsOneAfterAnotherIsGivenTheSecondsOfItsStartAndNoMore() throws {
  try inFolder { folder in
    let (ready, output) = ("\(folder)/ready", "\(folder)/output")
    let startingOneAfterAnother = #"""
      $| = 1;
      my ($end, $program) = (time + \#(secondsThatAProgramRuns), $$);
      while (time < $end) {
        defined(my $child = fork) or exit 5;
        if (!$child) {
          setpgrp(0, 0);
          open(F, ">$ARGV[0]"); close F;
          # one started just before the program is ended is found by no look: it ends by itself then
          select(undef, undef, undef, 0.05) while time < $end && getppid() == $program;
          exit 0;
        }
        waitpid($child, 0);
        print ".";
        select(undef, undef, undef, 0.05);
      }
      """#
    let running = try Running(
      ["perl", "-e", startingOneAfterAnother, ready], output: .file(output), errors: nowhere,
      endingWithin: .seconds(1))
    try waitForFile(ready)
    let began = ContinuousClock.now
    _ = try running.endWhatItStartedThenItself()
    #expect(ContinuousClock.now - began >= .seconds(1))
    let ended = try String(contentsOfFile: output, encoding: .utf8).count
    #expect(ended <= 1 + 21 + 1)
  }
}

/// A filter it writes to has to end by itself, with all it holds written.
@Test func aProgramThatIsKilledFirstLeavesItsGroupTheTimeToEnd() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    // what it started writes only after it has seen the program gone, so one that is ended with the program writes nothing.
    // Its `sleep 0.2` is the time in which a library that does not wait for the group reads the file: without it what is
    // written may be there by then all the same, and that fault is not seen
    let script =
      #"(while kill -0 $$ 2>/dev/null; do sleep 0.05; done; sleep 0.2; echo rest > "$1") & "#
      + #": > "$1.ready"; "# + runningInAShell
    let running = try Running(
      ["sh", "-c", script, "sh", file], output: nowhere, errors: nowhere,
      endingWithin: timeThatOnlyAFaultTakes)
    try waitForFile("\(file).ready")
    _ = try running.killThenEndWhatItStarted()
    let textOfFile = try String(contentsOfFile: file, encoding: .utf8)
    #expect(textOfFile == "rest\n")
  }
}

/// What is linked to it as it is killed, and what was only as `askToEnd()` asked it.
@Test(arguments: [false, true])
func aProgramThatIsKilledFirstTakesWhatItStartedInAnotherGroupWithIt(isLinkedByAnAskAlone: Bool)
  throws
{
  try inFolder { folder in
    let pidFile = "\(folder)/pid"
    var running = try Running(
      startingOneInAnotherGroup(goesOn: true, writingItsNumberTo: pidFile),
      output: nowhere, errors: nowhere, endingWithin: .seconds(1))
    try waitForFile(pidFile)
    let started = try processNamed(in: pidFile)
    if isLinkedByAnAskAlone {
      running.askToEnd()
      #expect(try hasEndedOnceThere(processNamed(in: "\(pidFile).between")))
    }
    _ = try running.killThenEndWhatItStarted()
    #expect(try hasEndedOrIsKilled(started))
  }
}
