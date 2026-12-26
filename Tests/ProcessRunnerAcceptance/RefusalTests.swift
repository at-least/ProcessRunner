import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

/// What it throws, or nil where it throws nothing.
func refusal(of work: () throws -> Void) -> String? {
  do { try work() } catch {
    recordWhereANameWithAColonEndsASentence(of: "\(error)")
    return "\(error)"
  }
  return nil
}

/// The name of an argument has its colon, and "in output:." reads as a sentence that was cut off. So does a text that ends by one, as
/// whoever prints it writes the full stop behind it. For every text that a test asks `refusal(of:)` for, so that a new one is held too.
func recordWhereANameWithAColonEndsASentence(of text: String) {
  let atTheEnd =
    /\b(?:atASignal|endingWithin|environment|errors|in|input|leavingOut|output|outputUpTo|stoppingAfter|upTo):(?:[.;](?:\s|$)|$)/
  if let found = text.firstMatch(of: atTheEnd) {
    Issue.record(
      "a sentence ends with \"\(found.output)\": name the argument before what it is to be given, as in \"give output: another file\", in \(text)"
    )
  }
}

func cannotBeRemoved(_ folder: String, _ systemsWords: String) -> String {
  "\(folder) cannot be removed: \(systemsWords): \(whatIsLeft(in: folder))"
}

private func whatIsLeft(in folder: String) -> String {
  let (giveTheRight, remove) = commandsThatRemove(folder)
  return
    "what the program printed may still be in it: \(giveTheRight) lets it be read there, and \(remove) after that removes it; "
    + "where that is refused too, \(remove) run as root does"
}

private func commandsThatRemove(_ folder: String) -> (giveTheRight: String, remove: String) {
  ("chmod -R u+rwx \(quoted(folder))", "rm -rf \(quoted(folder))")
}

/// For a program in perl: `$file`, the path of the file that its errors go to, by the file's name, and `$folder`, the one it
/// is in. Linux gives that as a link, and a Mac by F_GETPATH, 50, there with what the links in it name in their place, so not
/// as the library writes it.
let findingTheFileOfItsErrors = #"""
  my $file = "\0" x 1024;
  if ($^O eq "darwin") { fcntl(STDERR, 50, $file) or die "$!"; $file =~ s/\0.*//s }
  else { $file = readlink("/proc/self/fd/2") or die "$!" }
  (my $folder = $file) =~ s{/[^/]+$}{};

  """#

/// Beside that it writes `$folder` to the file of its first word.
let writingThePathOfItsFolder =
  findingTheFileOfItsErrors + #"""
    open(F, ">$ARGV[0]") or die "$!"; print F $folder; close F;

    """#

/// The folder of the files that the program prints into cannot be removed after that, but by who gives back the right to it.
let closingAFolderInItsOwn =
  writingThePathOfItsFolder + #"""
    mkdir "$folder/in" or die "$!";
    open(F, ">$folder/in/file") or die "$!"; close F;
    chmod 0500, "$folder/in" or die "$!";

    """#

/// The folder whose path a program wrote as it finds it, where macOS follows the links in it.
private func asTheLibraryWritesIt(_ itsFolder: String) -> String {
  FileManager.default.temporaryDirectory.appending(
    path: URL(fileURLWithPath: itsFolder).lastPathComponent
  ).path
}

#if os(Linux)
  private let mayMakeASystemOfItsOwn =
    (try? attempt([
      "unshare", "--user", "--map-root-user", "--mount", "mount", "-t", "tmpfs", "none", "/dev",
    ]).end) == .exited(0)

  /// In a system of its own whose process 1 is of another user namespace than the words, where /proc says of a process to those alone
  /// who may debug it: the system refuses them each file of that one, as it does each user those of another's processes there.
  private func besideAProcessThatMayNotBeRead(_ words: [String]) -> [String] {
    [
      "unshare", "--user", "--map-root-user", "--mount", "--pid", "--fork", "sh", "-c",
      // a last command may be run in the place of the shell, which is to stay as process 1
      #"mount -t proc -o hidepid=1 proc /proc && unshare --user --map-root-user "$@"; exit $?"#,
      "sh",
    ] + words
  }

  private let mayMountAProcOfItsOwn =
    (try? attempt(besideAProcessThatMayNotBeRead(["true"])).end) == .exited(0)
#endif

/// As an array holds no value that cannot be copied. The program is let go of with it.
private final class Held {
  let program: Running
  init(_ program: consuming Running) { self.program = program }
}

/// In a process of its own, whose slots no other test takes.
@Test func aStartWithEverySlotTakenSaysWhatFreesOne() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        var held: [Held] = []
        for _ in 0..<256 {
          // each has ended soon, and keeps its slot all the same
          held.append(Held(try Running(["true"], output: .ofThisProcess, errors: .ofThisProcess)))
        }
        let refused = #expect(throws: Refused.self) {
          try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
        }
        #expect(
          refused?.description
            == "cannot start true: 256 programs are started and not waited for: wait for one of them, or let go of it, "
            + "before this start")
        held.removeLast()
        try run(["true"], output: .ofThisProcess, errors: .ofThisProcess)
      })
  }
}

@Test func anInputThatIsNotThereIsNamedAsTheCauseAndNoOutputIsMadeForIt() throws {
  try inFolder { folder in
    let (input, output) = ("\(folder)/input", "\(folder)/none/output")
    let refused = refusal {
      _ = try Running(["true"], input: input, output: .file(output), errors: .ofThisProcess)
    }
    #expect(
      refused
        == "cannot start true or open \(input): No such file or directory: it is the file of its input that cannot be opened: no "
        + "file is at that path: write it before this start, or, in the code of this call, give input: another file"
    )
    let output2 = "\(folder)/output"
    #expect(
      refusal {
        _ = try Running(["true"], input: input, output: .file(output2), errors: .ofThisProcess)
      } == refused)
    #expect(!FileManager.default.fileExists(atPath: output2))
  }
}

/// Of the three files the last alone cannot be opened, and is the one named.
@Test func anOutputInAFolderThatIsNotThereIsNamedWithTheFolderToMake() throws {
  try inFolder { folder in
    let (output, errors) = ("\(folder)/output", "\(folder)/it's none/errors")
    let refused = refusal { try run(["true"], output: .file(output), errors: .file(errors)) }
    #expect(
      refused
        == "cannot start true or open \(errors): No such file or directory: it is the file of its errors that cannot be opened: a "
        + "folder of that path, or of the one it links to, is not there: make it before this start, as by mkdir -p "
        + "\(quoted("\(folder)/it's none")), or, in the code of this call, give errors: another file"
    )
  }
}

/// The folder that the link is in is there, and so is the link that names the folder of the second. The last is no link: its
/// folder is named as it was given.
@Test func anOutputThatLinksIntoAFolderThatIsNotThereIsNamedWithTheFolderToMake() throws {
  try inFolder { folder in
    let (file, linked) = ("\(folder)/file", "\(folder)/linked")
    try FileManager.default.createSymbolicLink(
      atPath: file, withDestinationPath: "none/deeper/output")
    try FileManager.default.createSymbolicLink(
      atPath: linked, withDestinationPath: "\(folder)/gone")
    for (output, toMake) in [
      (file, "none/deeper"), ("\(linked)/deeper/output", "gone/deeper"),
      ("\(folder)//twice/output", "/twice"),
    ] {
      let command = "mkdir -p \(quoted("\(folder)/\(toMake)"))"
      #expect(
        refusal { try run(["true"], output: .file(output), errors: .ofThisProcess) }
          == "cannot start true or open \(output): No such file or directory: it is the file of its output that cannot be "
          + "opened: a folder of that path, or of the one it links to, is not there: make it before this start, as by "
          + "\(command), or, in the code of this call, give output: another file")
      try run(["sh", "-c", command], output: nowhere, errors: .ofThisProcess)
      try run(["true"], output: .file(output), errors: .ofThisProcess)
    }
  }
}

@Test func anOutputThatIsAFolderOrLiesInAFileIsRefusedWithThatCause() throws {
  try inFolder { folder in
    #expect(
      refusal { try run(["true"], output: .file(folder), errors: .ofThisProcess) }
        == "cannot start true or open \(folder): Is a directory: it is the file of its output that cannot be opened: that path is "
        + "one of a folder, not of a file: give output: another file")
    #expect(
      refusal { try run(["true"], output: .file("\(folder)/missing/"), errors: .ofThisProcess) }
        .map { $0.replacing("No such file or directory", with: "Is a directory") }
        == "cannot start true or open \(folder)/missing/: Is a directory: it is the file of its output that cannot be "
        + "opened: that path is one of a folder, not of a file: give output: another file")
    #expect(
      refusal { try run(["true"], output: .file(""), errors: .ofThisProcess) }
        == "cannot start true or open : No such file or directory: it is the file of its output that cannot be opened: the "
        + "path is empty: give output: another file")
    #expect(
      refusal {
        _ = try Running(
          ["true"], input: "\(folder)/missing/", output: .ofThisProcess, errors: .ofThisProcess)
      }
        == "cannot start true or open \(folder)/missing/: No such file or directory: it is the file of its input that "
        + "cannot be opened: that path is one of a folder, not of a file: give input: another file"
    )
    let file = "\(folder)/file"
    try Data().write(to: URL(fileURLWithPath: file))
    #expect(
      refusal { try run(["true"], output: .file("\(file)/output"), errors: .ofThisProcess) }
        == "cannot start true or open \(file)/output: Not a directory: it is the file of its output that cannot be opened: a file "
        + "stands where that path has a folder: give output: another file")
  }
}

/// Each name before the links is of a folder that is not there. No mkdir makes a file's path of one that ends so, nor of a link to one,
/// also where the way goes on from that link through a second one, which is the last name of what the first names or stands before it.
@Test(arguments: [
  "missing/.", "missing/..", "missing/deeper/..", "link", "linked", "byTwoLinks",
  "byOneInTheMiddle",
])
func aPathThatEndsAsAFoldersIsRefusedAsOneBelowAFolderThatIsNotThereToo(name: String) throws {
  try inFolder { folder in
    for (link, named) in [
      ("link", "missing/.."), ("linked", "missing/"), ("second", "missing"),
      ("byTwoLinks", "second/"), ("byOneInTheMiddle", "second/deeper/"),
    ] {
      try FileManager.default.createSymbolicLink(
        atPath: "\(folder)/\(link)", withDestinationPath: named)
    }
    let path = "\(folder)/\(name)"
    // what Linux says of a path to write that ends in "/", also by a link
    func inOneSystemsWords(_ refused: String?) -> String? {
      refused?.replacing("Is a directory", with: "No such file or directory")
    }
    func refused(_ use: String) -> String {
      "cannot start true or open \(path): No such file or directory: it is the file of its \(use) that cannot be opened: that "
        + "path is one of a folder, not of a file: give \(use): another file"
    }
    #expect(
      refusal { _ = try Running(["true"], input: path, output: nowhere, errors: nowhere) }
        == refused("input"))
    #expect(
      inOneSystemsWords(refusal { try run(["true"], output: .file(path), errors: nowhere) })
        == refused("output"))
    #expect(
      inOneSystemsWords(refusal { try run(["true"], output: nowhere, errors: .file(path)) })
        == refused("errors"))
  }
}

@Test(.enabled(if: isNotRoot, "root may read and write every file"))
func aFileThatThisProcessMayNotOpenIsRefusedWithWhoMay() throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    try Data().write(to: URL(fileURLWithPath: file))
    let status = unsafe chmod(file, 0)
    try #require(status == 0)
    let mend =
      "give it the right to (ls -ld \(quoted(folder)) \(quoted(file)) shows who has it), or, in the code of this call, give"
    #expect(
      refusal {
        _ = try Running(["true"], input: file, output: .ofThisProcess, errors: .ofThisProcess)
      }
        == "cannot start true or open \(file): Permission denied: it is the file of its input that cannot be opened: this process may "
        + "not read it: \(mend) input: another file")
    #expect(
      refusal { try run(["true"], output: .file(file), errors: .ofThisProcess) }
        == "cannot start true or open \(file): Permission denied: it is the file of its output that cannot be opened: this process "
        + "may not write it, or make it in its folder: \(mend) output: another file")
  }
}

@Test(.enabled(if: isNotRoot, "root may enter every folder"))
func aFolderThatThisProcessMayNotEnterIsRefusedAsTheCause() throws {
  try inFolder { folder in
    let closed = "\(folder)/closed"
    try FileManager.default.createDirectory(atPath: closed, withIntermediateDirectories: false)
    let status = unsafe chmod(closed, 0)
    try #require(status == 0)
    // so that it can be removed with the folder it is in
    defer { unsafe chmod(closed, 0o700) }
    #expect(
      refusal {
        try run(["true"], in: closed, output: .file("\(folder)/output"), errors: .ofThisProcess)
      }
        == "cannot start true in \(closed): Permission denied: it is the folder it is to start in that this process cannot "
        + "enter: give it the right to (ls -ld \(quoted(closed)) shows who has it), or, in the code of this call, give in: another folder"
    )
  }
}

/// Each is in a folder of the closed one, which is the only one that the command can show, by its path or by a link that is outside of it.
@Test(
  .enabled(if: isNotRoot, "root may enter every folder"),
  arguments: [WhatAStartIsGiven.folder, .input, .output, .errors], [false, true])
func whatAStartIsGivenBehindAClosedFolderIsRefusedWithThatFolder(
  given: WhatAStartIsGiven, isByALink: Bool
) throws {
  try inFolder { folder in
    let closed = "\(folder)/closed one"
    try FileManager.default.createDirectory(
      atPath: "\(closed)/between/folder", withIntermediateDirectories: true)
    try Data().write(to: URL(fileURLWithPath: "\(closed)/between/file"))
    let name = given == .folder ? "folder" : "file"
    try FileManager.default.createSymbolicLink(
      atPath: "\(folder)/link", withDestinationPath: "closed one/between/\(name)")
    let status = unsafe chmod(closed, 0)
    try #require(status == 0)
    // so that it can be removed with the folder it is in
    defer { unsafe chmod(closed, 0o700) }
    let path = isByALink ? "\(folder)/link" : "\(closed)/between/\(name)"
    let mayNotEnterIt =
      "this process may not enter \(closed): give it the right to (ls -ld \(quoted(closed)) shows who has it), or, in the code of this call, give "
    let its =
      switch given {
      case .folder:
        ": the folder \(path) it is to start in cannot be looked at, as \(mayNotEnterIt)in: another folder"
      case .input, .output, .errors:
        " or open \(path): Permission denied: it is the file of its \(given) that cannot be opened: \(mayNotEnterIt)\(given): another file"
      }
    let refused = refusal {
      switch given {
      case .folder: try run(["true"], in: path, output: nowhere, errors: nowhere)
      case .input:
        _ = try Running(["true"], input: path, output: nowhere, errors: nowhere)
      case .output: try run(["true"], output: .file(path), errors: nowhere)
      case .errors: try run(["true"], output: nowhere, errors: .file(path))
      }
    }
    #expect(refused == "cannot start true\(its)")
  }
}

enum WhatAStartIsGiven { case folder, input, output, errors }

/// The files it is given can be opened, so that none of them is named.
@Test func aScriptWhoseInterpreterIsNotThereIsRefusedWithThatCause() throws {
  try inFolder { folder in
    let tool = "\(folder)/tool"
    try makeFileThatRuns(tool, holding: "#!/no-such-folder-of-the-tests/sh\n")
    #expect(
      refusal {
        try run(["./tool"], in: folder, output: .file("\(folder)/output"), errors: nowhere)
      }
        == "cannot start ./tool in \(folder): No such file or directory: the program is there, but not what the system "
        + "runs it by. Of a script that is the interpreter that its first line names, which head -n 1 \(quoted("\(folder)/./tool")) "
        + "| LC_ALL=C cat -v shows (a ^M after the name is of a line end of Windows, and makes it another name): install that "
        + "one, or mend the line. Of any other program it is the loader it was built for: get the program that was "
        + "built for this system")
  }
}

@Test func aScriptWhoseInterpreterMayNotRunIsRefusedWithThatCause() throws {
  try inFolder { folder in
    let tool = "\(folder)/tool"
    try makeFileThatRuns(tool, holding: "#!/\n")
    #expect(
      refusal { try run([tool], output: nowhere, errors: nowhere) }
        == "cannot start \(tool): Permission denied: this process may run the program, but not what the system runs it by. "
        + "Of a script that is the interpreter that its first line names, which head -n 1 \(quoted(tool)) | LC_ALL=C cat -v shows: name a "
        + "program there that this process may run. Of any other program what mends it is not known here: look for a "
        + "rule of the system's that keeps it from running, as one of SELinux or AppArmor")
  }
}

/// The last names a file that is no program itself, or a line that Linux does not read to its end.
@Test(arguments: [
  "echo ran\n", "\u{FEFF}#!/bin/sh\necho ran\n",
  "#!/\(String(repeating: "a", count: 600))\necho ran\n",
])
func aFileThatIsNoProgramAndNamesNoneIsRefusedWithWhatItsFirstLineHasToHold(text: String) throws {
  try inFolder { folder in
    let tool = "\(folder)/a tool"
    try makeFileThatRuns(tool, holding: text)
    let file = quoted(tool)
    #expect(
      refusal { try run([tool], output: nowhere, errors: nowhere) }
        == "cannot start \(tool): Exec format error: the system can run neither the file nor what its first line names, "
        + "which head -n 1 \(file) | LC_ALL=C cat -v shows. Where it is a script, #! has to be the first two bytes of that line "
        + "(M-oM-;M-? before them is a byte order mark, to be taken out), and after them the path of a program of this "
        + "system, as in #!/bin/sh, on a line no longer than the system reads (255 bytes on Linux); or give the "
        + "interpreter as the first word and \(tool) as the second. Where it is a program, it was built for another "
        + "system or is not whole, which file \(file) shows: get the one for this system")
  }
}

@Test func aStartOfMoreThanTheSystemTakesIsRefusedWithThatCause() {
  // longer than Linux takes for one, and than macOS takes for all
  let long = String(repeating: "a", count: 10_000_000)
  #expect(
    refusal {
      try run(
        ["true"], environment: .ofThisProcess(adding: ["A": long]), output: nowhere, errors: nowhere
      )
    }
      == "cannot start true: Argument list too long: its words and its variables are longer than the system takes, all "
      + "together or one of them alone: give it less, as by a file that it reads")
}

/// In a process of its own, as the limit is that of the process.
@Test(.enabled(if: isNotRoot, "no limit of processes holds for root"))
func aStartPastTheLimitOfProcessesIsRefusedWithThatCause() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        let (output, errors) = try inFolder { ("\($0).output", "\($0).errors") }
        try Data("before\n".utf8).write(to: URL(fileURLWithPath: output))
        defer { try? FileManager.default.removeItem(atPath: output) }
        let refused = try LimitOfThisProcess.ofProcesses.whileLowered(to: 1) {
          refusal { try run(["true"], output: .file(output), errors: .file(errors)) }
        }
        // it opened none of its files, and what looks for the cause after it does not either
        let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
        #expect(textOfOutput == "before\n")
        #expect(!FileManager.default.fileExists(atPath: errors))
        #expect(
          refused
            == "cannot start true: Resource temporarily unavailable: a limit of processes is reached, that of this user "
            + "(ulimit -u shows it in a bash or a zsh that is open; the sh of Debian and Ubuntu does not know it), that of the "
            + "service or the container this process runs in, or the whole system's: "
            + "end some that run, or raise the limit")
      })
  }
}

#if os(Linux)
  /// Each can be opened by this process, and not by the program as it starts.
  @Test func aFileThatNamesADescriptorIsRefusedWithWhatToWriteInItsPlace() throws {
    let its = "No such file or directory: it is the file of its"
    let closed = "which is closed in the program by then:"
    #expect(
      refusal { try run(["true"], output: .file("/dev/stdout"), errors: .ofThisProcess) }
        == "cannot start true or open /dev/stdout: \(its) output that cannot be opened: that names descriptor 1, \(closed) "
        + "write output: .ofThisProcess for this process's own")
    #expect(
      refusal {
        _ = try Running(
          ["true"], input: "/dev/stdin", output: .ofThisProcess, errors: .ofThisProcess)
      }
        == "cannot start true or open /dev/stdin: \(its) input that cannot be opened: that names descriptor 0, \(closed) "
        + "give input: the path of the file itself")
    let held = unsafe open("/dev/null", O_WRONLY)
    try #require(held > 2)
    defer { close(held) }
    #expect(
      refusal { try run(["true"], output: .ofThisProcess, errors: .file("/dev/fd/\(held)")) }
        == "cannot start true or open /dev/fd/\(held): \(its) errors that cannot be opened: that names descriptor \(held), "
        + "\(closed) give errors: the path of the file itself")
  }

  /// Each names the other as its interpreter.
  @Test func aStartRefusedForACauseThatIsNotKnownSaysSoAndWhatToLookAt() throws {
    try inFolder { folder in
      let tool = quoted("\(folder)/./tool")
      let output = "\(folder)/output"
      try makeFileThatRuns("\(folder)/tool", holding: "#!./other\n")
      try makeFileThatRuns("\(folder)/other", holding: "#!./tool\n")
      #expect(
        refusal { try run(["./tool"], in: folder, output: .file(output), errors: .ofThisProcess) }
          == "cannot start ./tool in \(folder): Too many levels of symbolic links: what mends it is not known here. Look at the "
          + "program with ls -l \(tool) and file \(tool), at whether \(quoted(output)) may be emptied and written, and at what "
          + "the system's manual says of this error (man 2 execve)")
      // its caller names no file, and those of the library are gone by then
      #expect(
        refusal { _ = try attempt(["./tool"], in: folder) }
          == "cannot start ./tool in \(folder): Too many levels of symbolic links: what mends it is not known here. Look at "
          + "the program with ls -l \(tool) and file \(tool), and at what the system's manual says of this error "
          + "(man 2 execve)")
    }
  }

  /// In a process of its own, as the limit is that of the process.
  @Test func aStartThatCannotBePreparedSaysWhatToLookAt() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          let refused = try LimitOfThisProcess.ofOpenFiles.whileLowered(to: 3) {
            refusal { try run(["true"], output: .ofThisProcess, errors: .ofThisProcess) }
          }
          #expect(
            refused
              == "cannot prepare true: Bad file descriptor: what mends it is not known here. Look at this process's limit "
              + "of open files (ulimit -n), which has to be above 3, and at the memory left to it")
        })
    }
  }

  /// Its descriptor, for the caller to close. The file holds "text".
  private func aFileInMemoryThatMayNotBeEmptied() throws -> Int32 {
    // Swift's Glibc has no name of it, nor of its numbers: MFD_CLOEXEC | MFD_ALLOW_SEALING, F_ADD_SEALS, F_SEAL_SHRINK
    let found = try unsafe #require(dlsym(dlopen(nil, RTLD_NOW), "memfd_create"))
    let makeAFileInMemory = unsafe unsafeBitCast(
      found, to: (@convention(c) (UnsafePointer<CChar>, UInt32) -> Int32).self)
    let sealed = unsafe makeAFileInMemory("sealed", 1 | 2)
    try #require(sealed != -1)
    let written = unsafe write(sealed, "text", 4)
    try #require(written == 4)
    try #require(fcntl(sealed, 1033, 2) == 0)
    return sealed
  }

  /// The errors name the output, which is this process's own, so that the program has the very file. In a process of its own, as it
  /// changes its output.
  @Test func errorsThatNameAnOutputOfThisProcessThatMayNotBeEmptiedAreNamed() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          let (own, sealed) = (dup(1), try aFileInMemoryThatMayNotBeEmptied())
          dup2(sealed, 1)
          let refused = refusal {
            try run(["true"], output: .ofThisProcess, errors: .file("/dev/stdout"))
          }
          dup2(own, 1)
          let text = refused ?? "it was started"
          #expect(
            text.hasPrefix(
              "cannot start true or open /dev/stdout: Operation not permitted: it has one of two causes, and which one is not known here. "
                + "Either the file of its errors may be opened and not be emptied, "), "\(text)")
          #expect(
            text.hasSuffix(
              ". Where these commands are run, /dev/stdout names another file than in the program: give them the path of the file that the "
                + "program has there"), "\(text)")
        })
    }
  }

  /// The file may be opened to be written, and not to be emptied, as the start opens it. The start did not come to the errors.
  @Test func anOutputThatMayNotBeEmptiedIsNamedAndTheErrorsFileIsNotMade() throws {
    try inFolder { folder in
      let sealed = try aFileInMemoryThatMayNotBeEmptied()
      defer { close(sealed) }
      let (output, errors) = ("/proc/\(getpid())/fd/\(sealed)", "\(folder)/errors")
      let program = quoted(try programOnPath("true"))
      #expect(
        refusal { try run(["true"], output: .file(output), errors: .file(errors)) }
          == "cannot start true or open \(output): Operation not permitted: it has one of two causes, and which one is not "
          + "known here. Either the file of its output may be opened and not be emptied, as one that may only be appended to "
          + "(lsattr \(output) shows an a for it): in the code of this call, give output: another file. Or the system refused the program, and "
          + "something has written to that file since this start emptied it: look at the program with ls -l \(program) and "
          + "file \(program), at what the system's manual says of this error (man 2 execve), and at who writes to the file "
          + "with fuser -v \(output) (of the package psmisc on Debian and Ubuntu)"
      )
      #expect(!FileManager.default.fileExists(atPath: errors))
    }
  }

  /// The name of this process's output is that of the program's, which is closed with the one and a file with the other: the
  /// files are looked at together. In a program of one thread, as another could open a file by the number of the closed one
  /// meanwhile.
  @Test func errorsThatNameTheOutputAreTheCauseWhereThatIsClosedAndNotWhereItIsAFile() throws {
    try inFolder { folder in
      let textOfOneWithNoFile = try textInOneLog(
        of: try testProgram(
          in: .startsOneWhoseErrorsGoToTheOutputAsThatOfThisProcessIsClosed(file: nil)))
      #expect(
        textOfOneWithNoFile
          == "refused: cannot start true or open /dev/stdout: No such file or directory: it is the file of its errors that "
          + "cannot be opened: that names descriptor 1, which is closed in the program by then: give errors: the path of "
          + "the file itself\ncleaned up")
      let file = "\(folder)/file"
      let text = try textInOneLog(
        of: try testProgram(
          in: .startsOneWhoseErrorsGoToTheOutputAsThatOfThisProcessIsClosed(file: file)))
      #expect(
        text.hasPrefix(
          "refused: cannot start \(file): No such file or directory: the program is there, but not what "
        ), "\(text)")
    }
  }

  /// In the system of a container that was given none. Whoever may make no such system for a run skips it.
  @Test(.enabled(if: mayMakeASystemOfItsOwn, "it takes the right to user namespaces (unshare)"))
  func aStartWhereTheSystemHasNoDevNullSaysSo() throws {
    let text = try textInOneLog(
      of: [
        "unshare", "--user", "--map-root-user", "--mount", "sh", "-c",
        #"mount -t tmpfs none /dev && exec "$@""#, "sh",
      ] + (try testProgram(in: .writesIntoTheOutputsOfThisProcess)))
    let refused = try #require(text.firstMatch(of: /refused: (.+)/)?.output.1, "\(text)")
    #expect(
      refused.hasSuffix(
        " or open /dev/null: No such file or directory: it is the file of its input that cannot be opened: this "
          + "process finds no /dev/null, which a program reads that is given nothing to read: where this process runs in "
          + "a container or by chroot, give that the system's /dev; else make it, as by mknod -m 666 /dev/null c 1 3 run "
          + "as root"), "\(text)")
  }

  /// The system's words of these errors are "No such process", which would be read as of the program, and "No such file or
  /// directory", which names none.
  @Test(
    .enabled(if: mayMakeASystemOfItsOwn, "it takes the right to user namespaces (unshare)"),
    arguments: [true, false])
  func whereProcHoldsNoProcessOrIsNotThereThatIsTheCauseAndNotThatTheProgramIsGone(isThere: Bool)
    throws
  {
    let text = try inFolder { folder in
      asWhereItWasNotKilled(
        try textInOneLog(
          of: ["unshare", "--user", "--map-root-user", "--mount"]
            + (try testProgram(in: .endsOneWhereProcHoldsNoProcess(newRoot: isThere ? nil : folder)))
        ))
    }
    let pid = try #require(text.firstMatch(of: /^its number is ([0-9]+)\n/)?.output.1, "\(text)")
    let given = "why the processes were not read: \"/proc held no process\""
    let mend =
      ". This process has no /proc of the system's: where it runs in a container or by chroot, give "
      + "that the system's /proc; else mount it, as by mkdir -p /proc && mount -t proc proc /proc run as root. ps "
      + "reads the same /proc, and finds nothing before that"
    let notKnown = whatItStartedIsNotKnown(of: pid, why: "/proc held no process")
    // it gives the end and the text all the same. In the empty folder there is no program to start
    var ofAnAttempt = ""
    if isThere {
      let number = text.matches(of: /What the program ([0-9]+) had/).last?.output.1 ?? ""
      ofAnAttempt =
        "it printed printed\n\(given)\nit ended with \(stoppedAfter1Second). "
        + "\(whatItStartedIsNotKnown(of: number, why: "/proc held no process"))\(mend)\n"
    }
    #expect(
      text
        == "its number is \(pid)\nasked what it runs as: what the program \(pid) had started cannot be named, as the "
        + "system's processes could not be read (/proc held no process): look for it with ps -eo pid,ppid,pgid,args\(mend)\n"
        + "\(given)\nit ended with its stop by its caller: \(isKilled). \(notKnown)\(mend)\n\(ofAnAttempt)the work went on\ncleaned up"
    )
  }

  /// As where something removed the device and a shell's `> /dev/null` made a file. The start's caller named no input, and another output
  /// would leave the file there. A start that reads it alone, as that of the cleanup, is refused nothing.
  @Test(.enabled(if: mayMakeASystemOfItsOwn, "it takes the right to user namespaces (unshare)"))
  func aStartThatReadsAndWritesADevNullThatIsARegularFileSaysThat() throws {
    let text = try textInOneLog(
      of: [
        "unshare", "--user", "--map-root-user", "--mount", "sh", "-c",
        #"mount -t tmpfs none /dev && echo kept > /dev/null && "$@" && cat /dev/null"#, "sh",
      ] + (try testProgram(in: .writesIntoDevNull)))
    let refused = ["its output goes", "its errors go", "its output and its errors go"].map {
      "refused: cannot start true: /dev/null is a regular file here and no device, so it would keep what is written to it, and give that to "
        + "each program that is given nothing to read. This program is given it as its input, and \($0) to it too: where this "
        + "process runs in a container or by chroot, give that the system's /dev; else remove the file and make the device, as by "
        + "rm /dev/null && mknod -m 666 /dev/null c 1 3 run as root\n"
    }
    #expect(text == "\(refused.joined())the work went on\ncleaned up\nkept")
  }

  /// With hidepid=1 the system's error is EPERM, where a file whose rights keep its reader from it gives EACCES, which
  /// `aProcessWhoseFileThisUserHasNoRightToReadIsLeftOut` holds. Were it an error of the whole look, no program could be ended there
  /// with what it had started.
  @Test(
    .enabled(
      if: mayMountAProcOfItsOwn,
      "it takes the right to user namespaces (unshare) and to mount a /proc in one"))
  func aProcessThatProcIsMountedToHideFromThisUserIsLeftOutOfTheLook() throws {
    let text = try textInOneLog(
      of: besideAProcessThatMayNotBeRead(
        try testProgram(in: .looksAtTheProcessesBesideOneThatItMayNotRead)))
    #expect(
      text
        == "the file of process 1 is refused with Operation not permitted\nthe program is found, and it alone: true\n"
        + "the work went on\ncleaned up")
  }

  /// The system refuses to open it for as long as it runs, whatever its rights are by then.
  @Test func anOutputThatIsAProgramThatRunsIsNamedAlsoWhereItMayNoLongerBeRun() throws {
    try inFolder { folder in
      let running = "\(folder)/sleep"
      try run(["cp", try programOnPath("sleep"), running], output: nowhere, errors: nowhere)
      let program = try Running(
        [running, "\(secondsThatAProgramRuns)"], output: nowhere, errors: nowhere)
      try run(["chmod", "a-x", running], output: nowhere, errors: nowhere)
      #expect(
        refusal { try run(["true"], output: .file(running), errors: .ofThisProcess) }
          == "cannot start true or open \(running): Text file busy: it is the file of its output that cannot be opened: that is a "
          + "program that runs, which fuser -v \(quoted(running)) (of the package psmisc on Debian and Ubuntu) shows: end that program first, or, in the "
          + "code of this call, give output: another file")
      let endByNow = try program.howItEnded()
      #expect(endByNow == nil)
    }
  }
#endif

/// Its program closes a folder beside its own output, whose path it writes. The text of an attempt is given by nothing else
/// then, and that of an answer that was refused stands before it. The folder is removed by the commands of the refusal.
@Test(
  .enabled(if: isNotRoot, "root may remove what is in every folder"), arguments: [true, false])
func aFolderOfAnAttemptOrAnAnswerThatCannotBeRemovedIsNamedWithTheCommands(isAnAttempt: Bool)
  throws
{
  try inFolder { folder in
    let named = "\(folder)/named"
    let closing =
      closingAFolderInItsOwn + #"""
        exit 3;
        """#
    let words = ["perl", "-e", closing, named]
    var refusedAs: Refused?
    do {
      if isAnAttempt { _ = try attempt(words) } else { _ = try answer(words) }
    } catch let error as Refused { refusedAs = error }
    let refused = refusedAs?.description ?? "none"
    // an attempt gives an end of the program's own by no refusal: the words say it
    #expect(refusedAs?.end == (isAnAttempt ? nil : .exited(3)))
    let itsFolder = try String(contentsOfFile: named, encoding: .utf8)
    #expect(FileManager.default.fileExists(atPath: "\(itsFolder)/in/file"))
    let before =
      "\(Running.firstWords(of: words)) ended with exit status 3; \(isAnAttempt ? "" : "it printed no text; ")and "
    let found = refused.firstMatch(
      of: /(?:^|; and )(\/.+) cannot be removed: Permission denied( \(.+?\))?:/)
    let left = String(found?.output.1 ?? "no folder")
    let deepIn = String(found?.output.2 ?? "")
    #expect(refused == before + cannotBeRemoved(left, "Permission denied\(deepIn)"))
    #expect(
      URL(fileURLWithPath: left).lastPathComponent
        == URL(fileURLWithPath: itsFolder).lastPathComponent)
    #if os(Linux)
      // what Foundation names on macOS of what is deep in the folder is its own
      #expect(deepIn == " (\(left)/in/file)")
    #endif
    let (giveTheRight, remove) = commandsThatRemove(itsFolder)
    try run(["sh", "-c", giveTheRight], output: nowhere, errors: .ofThisProcess)
    try run(["sh", "-c", remove], output: nowhere, errors: .ofThisProcess)
    #expect(!FileManager.default.fileExists(atPath: itsFolder))
  }
}

/// After a program that ended with exit status 0, and after another refusal of the call, for the end or for an output that is no
/// UTF-8, whose own values are kept: who removes a temporary folder of its own reads there what to leave.
@Test(
  .enabled(if: isNotRoot, "root may remove what is in every folder"),
  arguments: CallThatGivesText.allCases, ["exit 0", "exit 3", #"print "\xff"; exit 0"#])
func theFolderThatCannotBeRemovedIsAValueOfTheRefusal(call: CallThatGivesText, ending: String)
  throws
{
  try inFolder { folder in
    let named = "\(folder)/named"
    let words = ["perl", "-e", closingAFolderInItsOwn + ending, named]
    let refused = try #require(
      #expect(throws: Refused.self) { try call.texts(of: words) })
    let left = asTheLibraryWritesIt(try String(contentsOfFile: named, encoding: .utf8))
    defer {
      unsafe chmod("\(left)/in", 0o700)
      try? FileManager.default.removeItem(atPath: left)
    }
    #expect(refused.folderOfWhatWasPrinted == left)
    #expect(refused.description.contains("\(left) cannot be removed: "), "\(refused)")
    #expect(FileManager.default.fileExists(atPath: "\(left)/in/file"))
    let itsEnd = End.exited(ending == "exit 3" ? 3 : 0)
    let isTheCause = call == .answer && itsEnd != .exited(0)
    #expect(refused.end == (isTheCause ? itsEnd : nil))
    #expect(refused.endThatIsNotTheCause == (isTheCause ? nil : itsEnd))
    let reworded = refused.replacingDescription(with: "it is kept")
    #expect(reworded.folderOfWhatWasPrinted == left)
  }
}

/// Its signal is no answer of its own, and what it printed is no UTF-8.
@Test func aSignalThatEndedAProgramWhoseOutputIsNotGivenIsTheEndThatIsNotTheCauseOfAnAttemptAlone()
{
  let words = ["sh", "-c", #"printf '\377'; kill -TERM $$"#]
  let ofAnAttempt = #expect(throws: Refused.self) { try attempt(words) }
  #expect(ofAnAttempt?.end == nil)
  #expect(ofAnAttempt?.endThatIsNotTheCause == .signaled(SIGTERM))
  let ofAnAnswer = #expect(throws: Refused.self) { try answer(words) }
  #expect(ofAnAnswer?.end == .signaled(SIGTERM))
  #expect(ofAnAnswer?.endThatIsNotTheCause == nil)
}

@Test func aRefusalForTheEndOrOfAStartHasNoEndThatIsNotTheCause() {
  let refusals = [
    #expect(throws: Refused.self) { try run(["false"], output: nowhere, errors: nowhere) },
    #expect(throws: Refused.self) { _ = try answer(["false"]) },
    #expect(throws: Refused.self) { _ = try attempt(["no-such-program-of-the-tests"]) },
  ]
  #expect(refusals.map { $0?.end } == [.exited(1), .exited(1), nil])
  #expect(refusals.allSatisfy { $0 != nil && $0?.endThatIsNotTheCause == nil })
}

/// A refusal of what was printed, one of an end and one of a start, and none has a folder left.
@Test func aRefusalThatLeavesNoFolderOfWhatWasPrintedNamesNone() {
  for words in [["perl", "-e", #"print "\xff""#], ["false"], ["no-such-program-of-the-tests"]] {
    let refused = #expect(throws: Refused.self) { try answer(words) }
    #expect(refused?.folderOfWhatWasPrinted == nil, "\(words)")
  }
}

/// The attempt gives nothing but the refusal, so that says how the program ended as well, and gives the stop as its end.
@Test(.enabled(if: isNotRoot, "root may remove what is in every folder"))
func anAttemptPastItsBoundWhoseFolderCannotBeRemovedSaysThatItWasStopped() throws {
  try inFolder { folder in
    let named = "\(folder)/named"
    let closing =
      closingAFolderInItsOwn + #"""
        exec("sleep", "\#(secondsThatAProgramRuns)");
        """#
    let words = ["perl", "-e", closing, named]
    let (refused, bound) = try withTheFirstBound(byWhichTheProgram: "had closed its folder") {
      bound -> (Refused, Duration)? in
      do {
        _ = try attempt(words, stoppingAfter: bound)
        return nil
      } catch { return (try #require(error as? Refused), bound) }
    }
    let itsFolder = try String(contentsOfFile: named, encoding: .utf8)
    guard case .stoppedByThisProcess(let stop) = refused.end else {
      let itsEnd = refused.end.map { "\($0)" } ?? "nil"
      let wrong: String =
        "attempt(\(Running.firstWords(of: words)), stoppingAfter: \(bound)) was to be refused with an end of "
        + ".stoppedByThisProcess, as its program runs past that bound, and the end of its refusal is \(itsEnd). "
        + "The refusal says: \(refused)"
      Issue.record("\(wrong)")
      return
    }
    #expect(stop.after == bound)
    #expect(refused.endThatIsNotTheCause == nil)
    let said = "\(refused)"
    #expect(
      said.hasPrefix(
        "\(Running.firstWords(of: words)) ended with \(End.stoppedByThisProcess(stop)). /"),
      "\(said)")
    #expect(said.contains(" cannot be removed: Permission denied"), "\(said)")
    let (giveTheRight, remove) = commandsThatRemove(itsFolder)
    try run(["sh", "-c", "\(giveTheRight) && \(remove)"], output: nowhere, errors: .ofThisProcess)
  }
}

/// The refusal of the signal has no end, as others have, and is told before that of the folder all the same. The program
/// sends the signal to the process that waits for it, once its folder cannot be emptied.
@Test(.enabled(if: isNotRoot, "root may remove what is in every folder"))
func aSignalIsToldAlsoWhereTheFolderOfAnAttemptCannotBeRemoved() throws {
  try inFolder { folder in
    let named = "\(folder)/named"
    let closing =
      closingAFolderInItsOwn + #"""
        $SIG{INT} = $SIG{TERM} = sub {
          $SIG{INT} = $SIG{TERM} = "IGNORE";
          select(undef, undef, undef, \#(secondsToEndOnceAsked));
          exit 0;
        };
        kill "INT", getppid();
        sleep \#(secondsThatAProgramRuns);
        """#
    let printed = try textInOneLog(
      of: try testProgram(in: .attemptsOneThatSendsTheSignal(file: named, script: closing)),
      endingWith: .exited(128 + SIGINT))
    let left = asTheLibraryWritesIt(try String(contentsOfFile: named, encoding: .utf8))
    defer {
      unsafe chmod("\(left)/in", 0o700)
      try? FileManager.default.removeItem(atPath: left)
    }
    let text = try withoutTheKillOfOneThatHadItsTimeToEnd(
      printed, of: ["perl", "-e", closing, named])
    // what Foundation names of what is deep in the folder is compared where that is the only refusal
    let deepIn = text.firstMatch(of: /Permission denied( \(.+?\))?:/)?.output.1 ?? ""
    #expect(
      text.hasSuffix(
        "\nrefused: this process was asked to end by signal 2 (SIGINT); and \(cannotBeRemoved(left, "Permission denied\(deepIn)"))\ncleaned up"
      ), "\(text)")
    // of the program, which had ended by itself once it was asked, neither end is given
    #expect(
      text.contains("the end of its refusal: none\nthe folder that it leaves: \(left)\nrefused: "),
      "\(text)")
  }
}

/// The start opens both pipes, and its program then cannot be run. By the time the library looks for the cause nobody has
/// the other end of the first, for which an open that waits would hold it for good.
@Test(arguments: FirstPipe.allCases)
func aRefusedStartIsNotHeldByAPipeWhoseOtherEndIsGone(first: FirstPipe) throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    let text = try textInOneLog(
      of: try testProgram(
        in: .startsAScriptOfNoInterpreterWhoseFirstPipeHasNoOtherEndLeft(file: file, first: first)))
    #expect(
      text.hasPrefix(
        "refused: cannot start \(file): No such file or directory: the program is there, but not what "
      ), "\(text)")
  }
}

/// A process loses its locks of a file (fcntl, lockf) as it closes any descriptor of it, and SQLite's are such locks.
@Test func aRefusedStartKeepsTheLocksOfThisProcessOnTheFilesItWasGiven() throws {
  try inFolder { folder in
    let tool = "\(folder)/tool"
    try makeFileThatRuns(tool, holding: "#!/no-such-folder-of-the-tests/sh\n")
    let file = "\(folder)/file"
    let names = ["input", "output", "errors"].map { "\(file).\($0)" }
    let held = names.map { unsafe open($0, O_RDWR | O_CREAT, 0o600) }
    defer { for descriptor in held { close(descriptor) } }
    for descriptor in held {
      var lock = flock()
      lock.l_type = Int16(F_WRLCK)
      let status = unsafe fcntl(descriptor, F_SETLK, &lock)
      try #require(status == 0)
    }
    func whoLocksThem() throws -> String {
      try answer(testProgram(in: .saysWhoLocks(file: file)))
    }
    let allThree = names.map { "\($0) is locked by \(getpid())" }.joined(separator: "\n")
    let lockedBefore = try whoLocksThem()
    try #require(lockedBefore.hasPrefix(allThree), "\(lockedBefore)")
    #expect(throws: Refused.self) {
      _ = try Running(
        [tool], input: names[0], output: .file(names[1]), errors: .file(names[2]))
    }
    let lockedAfter = try whoLocksThem()
    #expect(lockedAfter.hasPrefix(allThree), "\(lockedAfter)")
  }
}

/// What the library looks for the cause of a refused start by. Where a system does not do so, a refusal of a file that cannot
/// be opened names the program.
@Test func theSystemOpensTheFilesOfAStartBeforeItRefusesAProgramWhosePathIsTooLong() throws {
  try inFolder { folder in
    let tooLong = "/" + String(repeating: "a", count: Int(PATH_MAX))
    func errorOfAStart(writingTo file: String) -> Int32 {
      #if canImport(Darwin)
        var actions: posix_spawn_file_actions_t?
      #else
        var actions = unsafe posix_spawn_file_actions_t()
      #endif
      unsafe posix_spawn_file_actions_init(&actions)
      defer { unsafe posix_spawn_file_actions_destroy(&actions) }
      unsafe posix_spawn_file_actions_addopen(&actions, 1, file, O_WRONLY | O_CREAT, 0o600)
      var none: [UnsafeMutablePointer<CChar>?] = unsafe [nil]
      var started = pid_t()
      return unsafe posix_spawn(&started, tooLong, &actions, nil, &none, &none)
    }
    let orItDoesNot =
      "this system refuses the path before it opens the files: RefusedStart has to look for the cause by another program"
    #expect(errorOfAStart(writingTo: "\(folder)/none/file") == ENOENT, "\(orItDoesNot)")
    #expect(errorOfAStart(writingTo: "\(folder)/file") == ENAMETOOLONG)
    #expect(FileManager.default.fileExists(atPath: "\(folder)/file"), "\(orItDoesNot)")
  }
}

/// A name longer than a file system takes is refused by the error that the look for a cause tells the opened files by.
@Test func anOutputWhoseNameIsTooLongIsNamedAsTheCause() throws {
  try inFolder { folder in
    let output = "\(folder)/\(String(repeating: "a", count: 300))"
    #expect(
      refusal { try run(["true"], output: .file(output), errors: .ofThisProcess) }
        == "cannot start true or open \(output): File name too long: it is the file of its output that cannot be opened: "
        + "what mends it is not known here: look at it with ls -ld \(quoted(output)), or, in the code of this call, give output: another file"
    )
  }
}

/// Refused before the start, which would empty the file. By either link the path is another than the program's.
@Test(arguments: ["output", "errors"], [true, false])
func aProgramGivenItsOwnFileToWriteIsRefusedAndTheFileIsKept(use: String, byAHardLink: Bool) throws
{
  try inFolder { folder in
    let (tool, link) = ("\(folder)/tool", "\(folder)/link")
    let text = "#!/bin/sh\necho ran\n"
    try makeFileThatRuns(tool, holding: text)
    if byAHardLink {
      try FileManager.default.linkItem(atPath: tool, toPath: link)
    } else {
      try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "tool")
    }
    let isItsOutput = use == "output"
    #expect(
      refusal {
        try run(
          ["./tool"], in: folder, output: isItsOutput ? .file(link) : nowhere,
          errors: isItsOutput ? nowhere : .file(link))
      }
        == "cannot start ./tool in \(folder): its \(isItsOutput ? "output goes" : "errors go") to the file of the program itself: "
        + "give \(use): another file")
    let textOfTool = try String(contentsOfFile: tool, encoding: .utf8)
    #expect(textOfTool == text)
  }
}

/// It is read alone, so nothing is lost by it.
@Test func aProgramGivenItsOwnFileAsItsInputReadsIt() throws {
  try inFolder { folder in
    let (tool, output) = ("\(folder)/tool", "\(folder)/output")
    let text = "#!/bin/sh\ncat\n"
    try makeFileThatRuns(tool, holding: text)
    let program = try Running([tool], input: tool, output: .file(output), errors: .ofThisProcess)
    let itsEnd = try program.wait(stoppingAfter: timeThatOnlyAFaultTakes)
    #expect(itsEnd == .exited(0))
    let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
    #expect(textOfOutput == text)
  }
}

/// It makes a folder that nothing can be made in, as this process's umask takes that right away. In a process of its own,
/// as the umask is that of the process.
@Test(.enabled(if: isNotRoot, "root may write in every folder"), arguments: [true, false])
func anAttemptOrAnAnswerThatCannotMakeItsFilesNamesTheTemporaryFolder(isAnAttempt: Bool) async {
  await #expect(processExitsWith: .success) { [isAnAttempt] in
    let before = umask(0o300)
    let refused = #expect(throws: Refused.self) {
      if isAnAttempt { _ = try attempt(["true"]) } else { _ = try answer(["true"]) }
    }
    umask(before)
    let folder = quoted(FileManager.default.temporaryDirectory.path)
    let text = refused?.description ?? ""
    #expect(
      text.hasPrefix("cannot start true or open \(FileManager.default.temporaryDirectory.path)"),
      "\(text)")
    #expect(
      text.hasSuffix(
        "/output: Permission denied: it is the file of its output that cannot be opened, which this library makes in "
          + "the temporary folder: \(lookAtTheTemporaryFolder(folder))"), "\(text)")
  }
}

#if os(Linux)
  /// In a process of its own, whose temporary folder has a name that a shell is given in quotes. On Linux alone, for the reason below.
  @Test(.enabled(if: isNotRoot, "root may remove what is in every folder"))
  func theFolderThatIsLeftIsGivenAsItsPathAndNotAsAShellIsGivenIt() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          try inFolder { folder in
            let temporary = "\(folder)/of the tool"
            try FileManager.default.createDirectory(
              atPath: temporary, withIntermediateDirectories: false)
            unsafe setenv("TMPDIR", temporary, 1)
            let refused = #expect(throws: Refused.self) {
              try attempt(["perl", "-e", closingAFolderInItsOwn, "\(folder)/named"])
            }
            let left = try String(contentsOfFile: "\(folder)/named", encoding: .utf8)
            defer { unsafe chmod("\(left)/in", 0o700) }
            #expect(left.hasPrefix("\(temporary)/"), "\(left)")
            #expect(refused?.folderOfWhatWasPrinted == left)
            let said = refused?.description ?? "none"
            #expect(said.contains("rm -rf '\(left)'"), "\(said)")
          }
        })
    }
  }

  /// In a process of its own, whose temporary folder it is. On Linux alone, as Foundation gives a Mac's user one folder
  /// whatever TMPDIR says.
  @Test func anAttemptWhoseTemporaryFolderCannotBeUsedNamesIt() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          try inFolder { folder in
            let temporary = "\(folder)/file/in it"
            try Data().write(to: URL(fileURLWithPath: "\(folder)/file"))
            unsafe setenv("TMPDIR", temporary, 1)
            try #require(FileManager.default.temporaryDirectory.path == temporary)
            #expect(
              refusal { _ = try attempt(["true"]) }
                == "cannot make a folder for what the program prints in the temporary folder \(temporary): Not a directory: "
                + lookAtTheTemporaryFolder(quoted(temporary)))
          }
        })
    }
  }
#endif

/// What stands at the name of the file by the end is another file, one that may not be read, a pipe, whose opening would hold
/// until somebody writes to it, or nothing, also where the program removed the folder with both files: nothing is left to remove.
@Test(
  arguments: CallThatGivesText.allCases,
  [
    #"chmod(0, $file)"#, #"unlink($file)"#,
    #"rename($file, "$file.old") and open(F, ">$file") and print F "of another\n" and close F"#,
    #"unlink($file) and !system("mkfifo", $file)"#,
    #"$file =~ s/output$// and !system("rm", "-r", $file)"#,
  ])
func whatAProgramPrintsIsGivenWhateverItDoesToTheNameOfItsFile(
  call: CallThatGivesText, hiding: String
) throws {
  let words = [
    "perl", "-e",
    findingTheFileOfItsErrors
      + #"$file =~ s/errors$/output/; syswrite STDOUT, "before\n"; \#(hiding) or die "$!"; syswrite STDOUT, "after\n""#,
  ]
  let given = try call.texts(of: words)
  let wanted =
    switch call {
    case .attempt: ["before\nafter", ""]
    case .attemptInBytes: ["before\nafter\n", ""]
    case .attemptInOneLog, .answer: ["before\nafter"]
    }
  #expect(given == wanted)
}

/// By a descriptor that is open for writing alone, or by one that is closed, whose size is not had either: no disk at hand
/// fails. The folder is left, with what was printed.
@Test(arguments: [
  (
    call: CallThatGivesText.attempt, status: 0, file: FileOfAText.errors,
    descriptor: DescriptorThatIsNotRead.forWriting
  ),
  (call: .attemptInBytes, status: 0, file: .errors, descriptor: .forWriting),
  (call: .attemptInOneLog, status: 0, file: .output, descriptor: .forWriting),
  (call: .answer, status: 1, file: .errors, descriptor: .forWriting),
  (call: .attempt, status: 3, file: .errors, descriptor: .closed),
  (call: .answer, status: 3, file: .errors, descriptor: .closed),
])
func whatTheSystemDoesNotReadBackIsRefusedAndItsFolderIsLeft(
  call: CallThatGivesText, status: Int, file: FileOfAText, descriptor: DescriptorThatIsNotRead
) throws {
  try inFolder { folder in
    let text = try textInOneLog(
      of: try testProgram(
        in: .cannotReadBackWhatItsProgramPrinted(
          file: "\(folder)/file", call: call, status: status, script: writingThePathOfItsFolder,
          printsInto: file, descriptor: descriptor, removesItsFolder: false)))
    let itsFolder = try String(contentsOfFile: "\(folder)/file.folder", encoding: .utf8)
    let left = asTheLibraryWritesIt(itsFolder)
    // the script among them is of many lines
    let words = try #require(
      text.firstMatch(of: /its words are ((?s:.+?))\nthe end of its refusal:/)?.output.1, "\(text)")
    let temporary = quoted(FileManager.default.temporaryDirectory.path)
    #expect(
      text
        == "its words are \(words)\nthe end of its refusal: \(call != .answer ? "none" : "exit status \(status)")\n\(call == .answer ? "" : "the end that is not its cause: exit status \(status)\n")the folder that it leaves: \(left)\nrefused: \(words) ended with exit status \(status), but what it printed cannot be read "
        + "from \(left)/\(file): Bad file descriptor: what mends it is not known here. Look at the disk that holds the temporary "
        + "folder, as with df -h \(temporary), and at what the system's log says of it. The folder \(left) is not removed: "
        + "\(whatIsLeft(in: left))\ncleaned up")
    let textOfFile = try String(contentsOfFile: "\(left)/\(file)", encoding: .utf8)
    #expect(textOfFile == "printed\n")
    // the program's words before it are a script
    let looked = try LookByCommands(
      of: String(text.split(separator: " cannot be read from ").last ?? ""), toShow: [["%"]])
    #expect(looked.wrong + looked.notRun == [])
    let (giveTheRight, remove) = commandsThatRemove(itsFolder)
    try run(["sh", "-c", giveTheRight], output: nowhere, errors: .ofThisProcess)
    try run(["sh", "-c", remove], output: nowhere, errors: .ofThisProcess)
    #expect(!FileManager.default.fileExists(atPath: itsFolder))
  }
}

/// The words are as where it is there, which `folderOfWhatWasPrinted` is not.
@Test func aFolderThatTheProgramItselfRemovedIsNotGivenAsLeftWhereWhatItPrintedIsNotReadBack()
  throws
{
  try inFolder { folder in
    let text = try textInOneLog(
      of: try testProgram(
        in: .cannotReadBackWhatItsProgramPrinted(
          file: "\(folder)/file", call: .attempt, status: 0, script: writingThePathOfItsFolder,
          printsInto: .errors, descriptor: .forWriting, removesItsFolder: true)))
    let itsFolder = try String(contentsOfFile: "\(folder)/file.folder", encoding: .utf8)
    #expect(!FileManager.default.fileExists(atPath: itsFolder))
    #expect(
      text.contains(" ended with exit status 0, but what it printed cannot be read"), "\(text)")
    #expect(!text.contains("the folder that it leaves"), "\(text)")
  }
}

private func lookAtTheTemporaryFolder(_ folder: String) -> String {
  #if os(Linux)
    let orAnother = "or name another one in the variable TMPDIR"
  #else
    let orAnother =
      "or, in the code of this call, have the program print into files that you name: call run with output: .file(…) and errors: .file(…), which throws unless "
      + "the program ends with exit status 0, and leaves the files as they were written also then"
  #endif
  return
    "look at that one with ls -ld \(folder), at the room it has left with df -h \(folder) and df -i \(folder), at whether "
    + "something removes what is made in it, and at this process's umask; \(orAnother)"
}

@Test(arguments: [true, false])
func theFolderOfWhatAProgramPrintsIsOpenToThisUserAloneWhileItRuns(isAnAttempt: Bool) throws {
  let script =
    findingTheFileOfItsErrors + #"""
      $file =~ m{/process-runner-[^/]+/(output|errors)$} or die $file;
      printf("%o\n", (stat($folder))[2] & 07777);
      """#
  let words = ["perl", "-e", script]
  let rights = try isAnAttempt ? attempt(words).output : answer(words)
  #expect(rights == "700")
}

private var theEndsOfProgramsAreLost: String {
  #if os(Linux)
    let how =
      "ignores SIGCHLD, by itself or as it was started so, or has it handled with SA_NOCLDWAIT"
    let orByWhoStartsIt = "; or have this process started by one that does not ignore SIGCHLD"
  #else
    let how = "ignores SIGCHLD by itself, or has it handled with SA_NOCLDWAIT"
    let orByWhoStartsIt = ""
  #endif
  return
    "this process \(how), and the system keeps the end of no program for it then: call signal(SIGCHLD, SIG_DFL) before this "
    + "start and after whatever ignores SIGCHLD; or, where this process is to handle SIGCHLD, give it a handler without "
    + "SA_NOCLDWAIT\(orByWhoStartsIt)"
}

/// macOS keeps the ends of the programs of such a process, and Linux does not. It is started by perl, as the sh of Debian
/// leaves the SIGCHLD that its `trap` ignores at its default in what it runs; the place refuses where it was not ignored.
@Test func aProcessStartedWithSIGCHLDIgnoredHasItsProgramsEndsOnMacOSAndIsRefusedTheStartOnLinux()
  throws
{
  let text = try textInOneLog(
    of: ["perl", "-e", #"$SIG{CHLD} = "IGNORE"; exec @ARGV or die "$!""#]
      + (try testProgram(in: .startedWithSIGCHLDIgnored)))
  #if os(Linux)
    // the start of the place's cleanup is refused too
    #expect(text == "refused: cannot start sh -c exit 3: \(theEndsOfProgramsAreLost)")
  #else
    #expect(text == "its program ended with exit status 3\nthe work went on\ncleaned up")
  #endif
}

/// The system keeps the end of no program then. Each is mended as the refusal says. In a process of its own, as what it does
/// at a signal holds for all of it.
@Test(arguments: [true, false])
func aStartWhereTheEndsOfProgramsAreLostIsRefusedBeforeItsFilesAreEmptied(isIgnored: Bool) async {
  await #expect(processExitsWith: .success) { [isIgnored] in
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        let handler: @convention(c) (Int32) -> Void = { _ in }
        // a start before it finds nothing to refuse, and does not keep the next from it
        try run(["true"], output: nowhere, errors: .ofThisProcess)
        if isIgnored {
          _ = signal(SIGCHLD, SIG_IGN)
        } else {
          _ = signal(SIGCHLD, handler)
          var action = sigaction()
          let read = unsafe sigaction(SIGCHLD, nil, &action)
          try #require(read == 0)
          action.sa_flags = Int32(SA_NOCLDWAIT)
          let set = unsafe sigaction(SIGCHLD, &action, nil)
          try #require(set == 0)
        }
        try inFolder { folder in
          let output = "\(folder)/output"
          try Data("before".utf8).write(to: URL(fileURLWithPath: output))
          #expect(
            refusal { try run(["true"], output: .file(output), errors: .ofThisProcess) }
              == "cannot start true: \(theEndsOfProgramsAreLost)")
          let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
          #expect(textOfOutput == "before")
          _ = signal(SIGCHLD, isIgnored ? SIG_DFL : handler)
          try run(["true"], output: .file(output), errors: .ofThisProcess)
        }
      })
  }
}

/// By this process after the start, which the start could not refuse. The program runs until then, as the system keeps the
/// end of one that ended before. In a process of its own, as above.
@Test func theWaitForAProgramWhoseEndWasLostAsSIGCHLDIsIgnoredSinceItsStartNamesThat() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        try inFolder { folder in
          let file = "\(folder)/file"
          let program = try Running(
            runningUntilThere(file, then: "exit 0"), output: nowhere, errors: nowhere)
          let pid = program.pid
          _ = signal(SIGCHLD, SIG_IGN)
          try Data().write(to: URL(fileURLWithPath: file))
          var refused = "none"
          do { refused = "none: \(try program.wait(stoppingAfter: programTimeBound))" } catch {
            refused = "\(error)"
          }
          #expect(refused == refusalOfTheEndTakenElsewhere(pid))
        }
      })
  }
}

/// As above, by another thread as the call waits.
@Test func anAttemptWhoseProgramsEndIsTakenByAnotherWayGivesNeitherEnd() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        try inFolder { folder in
          let file = "\(folder)/file"
          Thread {
            do {
              try waitForFile("\(file).ready")
              _ = signal(SIGCHLD, SIG_IGN)
              try Data().write(to: URL(fileURLWithPath: file))
            } catch { Issue.record(error) }
          }.start()
          let words = [
            "sh", "-c",
            #": > "$1.ready"; \#(holdingInAShell(untilThereIs: #""$1""#)); exit 0"#, "sh", file,
          ]
          let refused = #expect(throws: Refused.self) { try attempt(words) }
          #expect(
            refused?.mayStillRun?.isEndTakenElsewhere == true, "\(String(describing: refused))")
          #expect(refused?.end == nil)
          #expect(refused?.endThatIsNotTheCause == nil)
        }
      })
  }
}

/// Where the errors' file is empty the output may say more. A path that is not from the root is told from there, as who reads
/// the refusal may be in another folder.
@Test func aRunsRefusalSaysWhichFileHoldsTheErrors() throws {
  try inFolder { folder in
    let (output, errors) = ("\(folder)/output", "\(folder)/errors")
    func refused(_ script: String, _ output: OutputDestination, _ errors: OutputDestination)
      -> String?
    {
      refusal { try run(["sh", "-c", script], output: output, errors: errors) }
    }
    #expect(
      refused("echo err >&2; exit 3", .file(output), .file(errors))
        == "sh -c echo err >&2; exit 3 ended with exit status 3; its errors went to \(errors)")
    #expect(
      refused("exit 3", .file(output), .file(errors))
        == "sh -c exit 3 ended with exit status 3; its errors went to \(errors), which holds nothing, and its output "
        + "to \(output)")
    #expect(
      refused("exit 3", .ofThisProcess, .file(errors))
        == "sh -c exit 3 ended with exit status 3; its errors went to \(errors), which holds nothing"
    )
    #expect(
      refused("echo out; kill -KILL $$", .file(output), .file(output))
        == "sh -c echo out; kill -KILL $$ ended with signal 9 (SIGKILL); its output and its errors went to \(output)"
        + saidOfASIGKILL
    )
    #expect(
      refused("exit 3", .file(output), nowhere)
        == "sh -c exit 3 ended with exit status 3; its errors went to /dev/null, and its output to \(output)"
    )
    // that name is of the program's output there, and of this process's here
    #expect(
      refused("exit 3", .file(output), .file("/dev/stdout"))
        == "sh -c exit 3 ended with exit status 3; its output and its errors went to \(output), which holds nothing"
    )
    // whether anything was written there is not to be seen
    let pipe = "\(folder)/pipe"
    let status = unsafe mkfifo(pipe, 0o600)
    try #require(status == 0)
    let reader = unsafe open(pipe, O_RDONLY | O_NONBLOCK)
    defer { close(reader) }
    #expect(
      refused("exit 3", .file(output), .file(pipe))
        == "sh -c exit 3 ended with exit status 3; its errors went to \(pipe)")
    let here = FileManager.default.currentDirectoryPath
    let fromHere = here.split(separator: "/").map { _ in "../" }.joined() + errors.dropFirst()
    #expect(
      refused("exit 3", .ofThisProcess, .file(fromHere))
        == "sh -c exit 3 ended with exit status 3; its errors went to \(here)/\(fromHere), which holds nothing"
    )
    #expect(
      refused("exit 3", .file(output), .ofThisProcess) == "sh -c exit 3 ended with exit status 3")
  }
}

#if os(Linux)
  /// macOS opens a descriptor again only for what it is open for already, and refuses the start.
  @Test func aRunsRefusalNamesTheFileOfTheInputWhereTheErrorsWentToThatByItsDescriptor() {
    #expect(
      refusal {
        try run(
          ["sh", "-c", "exit 3"], input: "/dev/zero", output: .ofThisProcess,
          errors: .file("/dev/stdin"))
      } == "sh -c exit 3 ended with exit status 3; its errors went to /dev/zero")
  }
#endif

/// The cause of its refusal is its end, so a caller that goes on where the processes could not be read does not go on here.
@Test func theRefusalOfAProgramThatEndedWithAnotherStatusGivesNoCauseOfProcessesNotRead() {
  for refused in [
    #expect(throws: Refused.self) { try run(["false"], output: nowhere, errors: nowhere) },
    #expect(throws: Refused.self) { _ = try answer(["false"]) },
  ] {
    #expect(refused?.end == .exited(1))
    #expect(refused?.mayStillRun == nil)
  }
}

@Test func anAnswersRefusalSaysWhereTheProgramPrintedNothing() {
  #expect(
    refusal { _ = try answer(["sh", "-c", "echo; exit 3"]) }
      == "sh -c echo; exit 3 ended with exit status 3; it printed no text")
  #expect(
    refusal { _ = try answer(["false"]) } == "false ended with exit status 1; it printed no text")
}

/// As the shell of this system names each: many a number is another signal's on macOS than on Linux.
@Test func anEndByASignalNamesIt() throws {
  let named = try answer([
    "bash", "-c",
    #"for number in $(seq 1 31); do echo "signal $number (SIG$(kill -l "$number"))"; done"#,
  ])
  #expect(
    named.split(separator: "\n").map(String.init) == (Int32(1)...31).map { "\(End.signaled($0))" })
  // a real-time one of Linux's has no name
  // as the words at `interruptingSignal` give it
  #expect("\(End.signaled(SIGTERM))" == "signal 15 (SIGTERM)")
  #expect("\(End.signaled(40))" == "signal 40")
}

/// Whatever else the refusal is of, as none but it says how the program ended. The end alone does not say it: a `SignalReport` is given
/// one of a program that this library itself has killed too.
@Test func eachRefusalOfAProgramThatASIGKILLEndedSaysThatTheCallDidNotSendIt() throws {
  let (silent, noText) = ("kill -KILL $$", #"printf '\377'; kill -KILL $$"#)
  #expect(
    refusal { _ = try answer(["sh", "-c", silent]) }
      == "sh -c \(silent) ended with signal 9 (SIGKILL); it printed no text\(saidOfASIGKILL)")
  #expect(
    refusal { _ = try answer(["sh", "-c", "echo said >&2; \(silent)"]) }
      == "said\nsh -c echo said >&2; \(silent) ended with signal 9 (SIGKILL)\(saidOfASIGKILL)")
  let ofAnotherCause = try #require(refusal { _ = try attempt(["sh", "-c", noText]) })
  #expect(
    ofAnotherCause.hasPrefix(
      "sh -c \(noText) ended with signal 9 (SIGKILL), but its output is no UTF-8: "),
    "\(ofAnotherCause)")
  #expect(ofAnotherCause.hasSuffix(saidOfASIGKILL), "\(ofAnotherCause)")
  // no other signal comes of memory that runs out
  #expect(
    refusal { try run(["sh", "-c", "kill -TERM $$"], output: nowhere, errors: .ofThisProcess) }
      == "sh -c kill -TERM $$ ended with signal 15 (SIGTERM)")
  let itsEnd = try attempt(["sh", "-c", silent]).end
  #expect("\(itsEnd)" == "signal 9 (SIGKILL)")
}

/// Of each kind that has one of the values beside the words. The properties are read by reflection, so that one added later, which a
/// refusal made anew would lose, is looked at too.
@Test func aRefusalWithItsDescriptionReplacedKeepsAllElseThatItSays() throws {
  func others(than description: String, of refused: Refused) -> [String] {
    Mirror(reflecting: refused).children.compactMap { name, value in
      name == description ? nil : "\(name ?? "no name"): \(value)"
    }
  }
  let stop = End.stoppedByThisProcess(
    Stop(
      after: nil, isKilled: true, mayStillRun: MayStillRun(program: 12, isEndTakenElsewhere: true)))
  let ofAnEnd = try #require(
    #expect(throws: Refused.self) { try run(["false"], output: nowhere, errors: nowhere) })
  let ofAProgramNotFound = try #require(
    #expect(throws: Refused.self) { try programOnPath("no-such-program-of-the-tests") })
  let ofAnOutputNotGiven = try #require(
    #expect(throws: Refused.self) { try attempt(["perl", "-e", #"print "\xff""#]) })
  for (refused, given) in [
    (ofAnEnd, "end: Optional("), (ofAnOutputNotGiven, "endThatIsNotTheCause: Optional("),
    (Refused("it was stopped", end: stop), "mayStillRun: Optional("),
    (ofAProgramNotFound, "notOnThePath: Optional("),
  ] {
    let reworded = refused.replacingDescription(with: "install it by the package of the tests")
    #expect("\(reworded)" == "install it by the package of the tests")
    let kept = others(than: "description", of: reworded)
    #expect(kept == others(than: "description", of: refused))
    #expect(kept.contains { $0.hasPrefix(given) }, "\(kept)")
  }
  // as by its name, which the code further out reads
  #expect(
    ofAProgramNotFound.replacingDescription(with: "install it").notOnThePath?.program
      == "no-such-program-of-the-tests")
}
