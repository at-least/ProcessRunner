import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

// MARK: one file as input and as output

#if canImport(Darwin)
  /// By the system, which opens the descriptor again: that is the program's input by then, open for reading alone.
  private func refusalOfTheInputsDescriptor(_ path: String, as use: String) -> String {
    "cannot start sort or open \(path): Permission denied: it is the file of its \(use) that cannot be opened: that names "
      + "descriptor 0, which is open in the program by then, but not for writing: give \(use): another file"
  }
#endif

/// Those by which the start sees a program's own input, as the words at `Running.init` say. macOS has no /proc.
#if os(Linux)
  private let namesOfTheProgramsInput = ["/dev/stdin", "/dev/fd/0", "/proc/self/fd/0"]
#else
  private let namesOfTheProgramsInput = ["/dev/stdin", "/dev/fd/0"]
#endif

/// The system would empty the file as it opens it for the output, after it was opened as the input and before the program
/// reads it. By either link the path is another than the input's, and by its descriptor it is the input's in the program
/// alone: macOS empties nothing by that, and refuses to open it.
@Test(
  arguments: ["its own path", "a link", "a hard link"] + namesOfTheProgramsInput,
  [["output"], ["errors"], ["output", "errors"]])
func aProgramGivenItsInputsFileToWriteIsRefusedAndTheFileIsKept(by path: String, uses: [String])
  throws
{
  try inFolder { folder in
    let (names, link) = ("\(folder)/names.txt", "\(folder)/link")
    try Data("b\na\n".utf8).write(to: URL(fileURLWithPath: names))
    switch path {
    case "a link":
      try FileManager.default.createSymbolicLink(
        atPath: link, withDestinationPath: "names.txt")
    case "a hard link": try FileManager.default.linkItem(atPath: names, toPath: link)
    default: break
    }
    let written =
      switch path {
      case "its own path": names
      case "a link", "a hard link": link
      default: path
      }
    let refused = refusal {
      _ = try Running(
        ["sort"], input: names, output: uses.contains("output") ? .file(written) : nowhere,
        errors: uses.contains("errors") ? .file(written) : nowhere)
    }
    let textOfNames = try String(contentsOfFile: names, encoding: .utf8)
    #expect(textOfNames == "b\na\n")
    #if canImport(Darwin)
      if namesOfTheProgramsInput.contains(path) {
        #expect(refused == refusalOfTheInputsDescriptor(path, as: uses[0]))
        return
      }
    #endif
    let asWritten = written == names ? "" : " (\(written))"
    let its = uses.map { "its \($0)\(asWritten)" }.joined(separator: " and ")
    // what a program had printed as it failed is not to stand in the place of what it reads, nor are its errors
    let onceDone = "in the place of \(names) once the program has ended with exit status 0"
    let mend =
      switch uses {
      case ["output"]: "give another file in output:, and put that \(onceDone)"
      case ["errors"]: "give errors: another file"
      default:
        "give another file in output: and one of its own in errors:, and put that of output: alone \(onceDone)"
      }
    #expect(
      refused
        == "cannot start sort: its input and \(its) are one file, \(names), which the system empties before the "
        + "program reads it: \(mend)")
  }
}

/// The system has a link of its own by the input's name, and nobody is to put a file in its place. macOS empties nothing by such
/// a name, and opens the descriptor again for what it is open for: where that is reading and writing, the library alone keeps
/// the program from writing into the file that it reads. Linux has closed that descriptor in the program by then, and refuses
/// the input before it opens the output: who was sent to another output first would be refused again. In a process of its own,
/// as it changes its input.
@Test func anOutputThatIsTheInputOfThisProcessIsToBeReplacedByItsOwnPath() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        try inFolder { folder in
          let names = "\(folder)/names.txt"
          try Data("b\na\n".utf8).write(to: URL(fileURLWithPath: names))
          for rights in [O_RDONLY, O_RDWR] {
            let opened = unsafe open(names, rights)
            dup2(opened, 0)
            let onceDone = "once the program has ended with exit status 0"
            func another(inThePlaceOf place: String) -> String {
              "give another file in output:, and put that in the place of \(place) \(onceDone)"
            }
            let itsInput = "the file which this process has as its standard input"
            let rows:
              [(
                input: String, named: Int32, output: String?, errors: String?, its: String,
                mend: String
              )] = [
                (
                  "/dev/stdin", 0, names, nil, "its output (\(names))", another(inThePlaceOf: names)
                ),
                (
                  "/dev/fd/\(opened)", opened, names, nil, "its output (\(names))",
                  another(inThePlaceOf: names)
                ),
                ("/dev/stdin", 0, "/dev/stdin", nil, "its output", another(inThePlaceOf: itsInput)),
                (
                  "/dev/fd/0", 0, "/dev/stdin", nil, "its output (/dev/stdin)",
                  another(inThePlaceOf: itsInput)
                ),
                (
                  "/dev/fd/\(opened)", opened, "/dev/fd/\(opened)", nil, "its output",
                  another(
                    inThePlaceOf: "the file which this process has as its descriptor \(opened)")
                ),
                (
                  "/dev/stdin", 0, nil, "/dev/fd/0", "its errors (/dev/fd/0)",
                  "give errors: another file"
                ),
                (
                  "/dev/stdin", 0, names, "/dev/stdin", "its output (\(names)) and its errors",
                  "give another file in output: and one of its own in errors:, and put that of output: alone in the place of "
                    + "\(names) \(onceDone)"
                ),
              ]
            for (input, named, output, errors, its, mend) in rows {
              let refused = refusal {
                _ = try Running(
                  ["sort"], input: input, output: output.map { .file($0) } ?? nowhere,
                  errors: errors.map { .file($0) } ?? nowhere)
              }
              #if canImport(Darwin)
                let whatFollows =
                  output == names
                  ? "which the system empties before the program reads it"
                  : "which the program would write into while it reads it, where this process has it open for writing too"
                let wanted =
                  "cannot start sort: its input and \(its) are one file, \(input), \(whatFollows): \(mend)"
              #else
                let wanted =
                  "cannot start sort or open \(input): No such file or directory: it is the file of its input that cannot be "
                  + "opened: that names descriptor \(named), which is closed in the program by then: give input: the path of "
                  + "the file itself"
              #endif
              #expect(refused == wanted)
              let textOfNames = try String(contentsOfFile: names, encoding: .utf8)
              #expect(textOfNames == "b\na\n")
            }
            close(opened)
          }
        }
      })
  }
}

/// The program has this process's own 1 and 2 as its input is opened, on Linux too, so it would be started, with that file
/// emptied by its path. In a process of its own, as its output and its errors are the input here.
@Test func anOutputThatIsTheInputIsRefusedWhereThatIsGivenByTheOutputOrTheErrorsOfThisProcess()
  async
{
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        try inFolder { folder in
          let names = "\(folder)/names.txt"
          try Data("b\na\n".utf8).write(to: URL(fileURLWithPath: names))
          for (input, named) in [("/dev/stdout", Int32(1)), ("/dev/fd/2", 2)] {
            let (own, itsInput) = (dup(named), unsafe open(names, O_RDWR))
            dup2(itsInput, named)
            let refused = refusal {
              _ = try Running(["sort"], input: input, output: .file(names), errors: nowhere)
            }
            dup2(own, named)
            #expect(
              refused
                == "cannot start sort: its input and its output (\(names)) are one file, \(input), which the system empties before "
                + "the program reads it: give another file in output:, and put that in the place of \(names) once the program has "
                + "ended with exit status 0")
            let textOfNames = try String(contentsOfFile: names, encoding: .utf8)
            #expect(textOfNames == "b\na\n")
          }
        }
      })
  }
}

#if canImport(Darwin)
  /// The output names another descriptor than the input's, by which this process has the same file open to add to it, as a
  /// shell starts a tool by `tool < f >> f`. Nothing is emptied, and it is no more refused than `.ofThisProcess` is. In a
  /// process of its own, as its input and its output are that file.
  @Test func anOutputThatNamesAnotherDescriptorOfTheInputsFileAddsToThatFile() async {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          try inFolder { folder in
            let names = "\(folder)/names.txt"
            for input in ["/dev/stdin", names] {
              try Data("b\na\n".utf8).write(to: URL(fileURLWithPath: names))
              dup2(unsafe open(names, O_RDONLY), 0)
              let (own, itsOutput) = (dup(1), unsafe open(names, O_WRONLY | O_APPEND))
              dup2(itsOutput, 1)
              let refused = refusal {
                let end = try Running(
                  ["sh", "-c", "echo c"], input: input, output: .file("/dev/stdout"),
                  errors: nowhere
                ).wait(stoppingAfter: timeThatOnlyAFaultTakes)
                #expect(end == .exited(0))
              }
              dup2(own, 1)
              #expect(refused == nil)
              let textOfNames = try String(contentsOfFile: names, encoding: .utf8)
              #expect(textOfNames == "b\na\nc\n")
            }
          }
        })
    }
  }
#endif

#if os(Linux)
  /// Linux has no such file, where macOS opens /dev/fd/00 as 0.
  @Test func aNameThatIsOfNoDescriptorIsToldAsAFileThatIsNotThere() throws {
    try inFolder { folder in
      let names = "\(folder)/names.txt"
      try Data("b\na\n".utf8).write(to: URL(fileURLWithPath: names))
      func notOpened(_ path: String, as use: String) -> String {
        "cannot start sort or open \(path): No such file or directory: it is the file of its \(use) that cannot be opened: "
      }
      for input in ["/dev/fd/-1", "/proc/self/fd/+1"] {
        #expect(
          refusal { _ = try Running(["sort"], input: input, output: nowhere, errors: nowhere) }
            == notOpened(input, as: "input")
            + "no file is at that path: write it before this start, or, in the code of this call, give input: another file"
        )
      }
      let refused = try #require(
        refusal {
          _ = try Running(["sort"], input: names, output: nowhere, errors: .file("/dev/fd/00"))
        })
      #expect(refused.hasPrefix(notOpened("/dev/fd/00", as: "errors")), "\(refused)")
      let textOfNames = try String(contentsOfFile: names, encoding: .utf8)
      #expect(textOfNames == "b\na\n")
    }
  }

  /// mkdir can make no such file, so it is not told to make a folder.
  @Test func anOutputByANameThatIsOfNoDescriptorIsRefusedWithTheMendInTheCall() throws {
    try inFolder { folder in
      let link = "\(folder)/link"
      try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "/dev/fd/-1")
      func said(_ path: String, as use: String) -> String {
        "cannot start true or open \(path): No such file or directory: it is the file of its \(use) that cannot be opened: "
          + "no descriptor has such a name: in the code of this call, give \(use): another file"
      }
      for path in ["/dev/fd/-1", "/proc/self/fd/+1", "/dev/fd/01", link] {
        #expect(
          refusal { try run(["true"], output: .file(path), errors: nowhere) }
            == said(path, as: "output"))
        #expect(
          refusal { try run(["true"], output: nowhere, errors: .file(path)) }
            == said(path, as: "errors"))
      }
    }
  }

  /// Its link is another name to the system, and the same text to Swift. A Mac's file system holds no two such names.
  @Test func aLinkWhoseNameDiffersFromTheInputsByItsBytesAloneIsNamedInTheRefusal() throws {
    try inFolder { folder in
      let (names, link) = ("\(folder)/\u{e9}", "\(folder)/e\u{301}")
      try Data("b\na\n".utf8).write(to: URL(fileURLWithPath: names))
      try FileManager.default.linkItem(atPath: names, toPath: link)
      let refused = try #require(
        refusal {
          _ = try Running(["sort"], input: names, output: .file(link), errors: nowhere)
        })
      let named = "its input and its output (\(link)) are one file, \(names), which"
      #expect(Data(refused.utf8).range(of: Data(named.utf8)) != nil, "\(refused)")
    }
  }
#endif

/// The name of this process's output is that of the program's as its errors are opened, which is another file. In a process of
/// its own, as its output is the input here.
@Test func errorsThatNameTheOutputAreNotTakenForTheInputThatTheOutputOfThisProcessIs() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        try inFolder { folder in
          let (names, output) = ("\(folder)/names.txt", "\(folder)/output")
          try Data("b\na\n".utf8).write(to: URL(fileURLWithPath: names))
          let (own, itsInput) = (dup(1), unsafe open(names, O_WRONLY | O_APPEND))
          dup2(itsInput, 1)
          let refused = refusal {
            let end = try Running(
              ["sort"], input: names, output: .file(output), errors: .file("/dev/stdout")
            ).wait(stoppingAfter: timeThatOnlyAFaultTakes)
            #expect(end == .exited(0))
          }
          dup2(own, 1)
          #expect(refused == nil)
          let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
          #expect(textOfOutput == "a\nb\n")
          let textOfNames = try String(contentsOfFile: names, encoding: .utf8)
          #expect(textOfNames == "b\na\n")
        }
      })
  }
}

/// The program's output is this process's own there, whose name its errors have. Linux empties the file by that name, and
/// macOS leaves what it holds. In a process of its own, as its output is the input here.
@Test func errorsThatNameTheOutputOfThisProcessWhichIsTheInputAreRefusedWhereThatWouldEmptyIt()
  async
{
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        try inFolder { folder in
          let names = "\(folder)/names.txt"
          try Data("b\na\n".utf8).write(to: URL(fileURLWithPath: names))
          let (own, itsInput) = (dup(1), unsafe open(names, O_WRONLY | O_APPEND))
          dup2(itsInput, 1)
          let refused = refusal {
            let end = try Running(
              ["true"], input: names, output: .ofThisProcess, errors: .file("/dev/stdout")
            ).wait(stoppingAfter: timeThatOnlyAFaultTakes)
            #expect(end == .exited(0))
          }
          dup2(own, 1)
          #if canImport(Darwin)
            #expect(refused == nil)
          #else
            #expect(
              refused
                == "cannot start true: its input and its errors (/dev/stdout) are one file, \(names), which the system empties before "
                + "the program reads it: give errors: another file")
          #endif
          let textOfNames = try String(contentsOfFile: names, encoding: .utf8)
          #expect(textOfNames == "b\na\n")
        }
      })
  }
}

#if os(Linux)
  /// The system closes the program's own output just before it opens the file for it, so the name is of nothing then: it refuses
  /// that file, and empties none. The library would name another cause, and who gave another file as it asks loses nothing by
  /// this one. An errors file so named does not keep the output before it from being emptied. In a process of its own, as its
  /// output and its errors are the file here.
  @Test func anOutputThatNamesADescriptorClosedInTheProgramIsLeftToTheSystemWhichEmptiesNothing()
    async
  {
    await #expect(processExitsWith: .success) {
      try sayingWhatIsThrown(
        by: { Issue.record($0) },
        in: {
          try inFolder { folder in
            let file = "\(folder)/file"
            let text = "#!/bin/sh\necho ran\n"
            try makeFileThatRuns(file, holding: text)
            func refused(
              _ words: [String], reading input: String, output: OutputDestination,
              errors: OutputDestination, whereItIs named: Int32
            ) -> String? {
              let (own, itself) = (dup(named), unsafe open(file, O_RDONLY))
              dup2(itself, named)
              close(itself)
              defer {
                dup2(own, named)
                close(own)
              }
              return refusal {
                _ = try Running(words, input: input, output: output, errors: errors)
              }
            }
            func bySystem(_ start: String, _ path: String, _ use: String, _ named: Int) -> String {
              "cannot start \(start) or open \(path): No such file or directory: it is the file of its \(use) that cannot be opened: "
                + "that names descriptor \(named), which is closed in the program by then: write \(use): .ofThisProcess for this "
                + "process's own"
            }
            #expect(
              refused(
                ["sort"], reading: file, output: .file("/dev/stdout"), errors: nowhere, whereItIs: 1
              )
                == bySystem("sort", "/dev/stdout", "output", 1))
            #expect(
              refused(
                [file], reading: "/dev/null", output: .file("/dev/fd/1"), errors: nowhere,
                whereItIs: 1)
                == bySystem(file, "/dev/fd/1", "output", 1))
            #expect(
              refused(
                ["sort"], reading: file, output: nowhere, errors: .file("/dev/stderr"), whereItIs: 2
              )
                == bySystem("sort", "/dev/stderr", "errors", 2))
            #expect(
              refused(
                ["sort"], reading: file, output: .file(file), errors: .file("/dev/stderr"),
                whereItIs: 2
              )
                == "cannot start sort: its input and its output are one file, \(file), which the system empties before the program "
                + "reads it: give another file in output:, and put that in the place of \(file) once the program has ended with exit "
                + "status 0")
            let textOfFile = try String(contentsOfFile: file, encoding: .utf8)
            #expect(textOfFile == text)
          }
        })
    }
  }
#endif

/// That name is of the program's output as its errors are opened, and of the program itself in this process, whose output that
/// is here. In a process of its own, as it changes its output.
@Test func errorsThatNameTheOutputAreNotTakenForTheProgramThatTheOutputOfThisProcessIs() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        try inFolder { folder in
          let (tool, output) = ("\(folder)/tool", "\(folder)/output")
          let text = "#!/bin/sh\necho ran\necho err >&2\n"
          try makeFileThatRuns(tool, holding: text)
          let (own, itself) = (dup(1), unsafe open(tool, O_RDONLY))
          dup2(itself, 1)
          let refused = refusal {
            try run([tool], output: .file(output), errors: .file("/dev/stdout"))
          }
          dup2(own, 1)
          #expect(refused == nil)
          let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
          #expect(textOfOutput == "ran\nerr\n")
          let textOfTool = try String(contentsOfFile: tool, encoding: .utf8)
          #expect(textOfTool == text)
        }
      })
  }
}

/// A device holds nothing to be emptied. Each open of the second makes a terminal, of which it is one end.
@Test(arguments: ["/dev/null", "/dev/ptmx"])
func aProgramReadsAndWritesTheOneFileWhereThatIsADevice(device: String) throws {
  let end = try Running(["true"], input: device, output: .file(device), errors: .file(device))
    .wait(stoppingAfter: timeThatOnlyAFaultTakes)
  #expect(end == .exited(0))
}

// MARK: a NUL

private let endsAtANUL =
  "holds a NUL, a byte of 0, at which the system ends what it reads, and it would have read "
private func splitOrGive(_ whole: String) -> String {
  "split the text at its NULs, as where they divide the paths that find -print0 writes, or give the \(whole) that was meant"
}

/// As a refusal shows it, with its bytes counted. It is no longer than the 400 bytes that one shows.
private func counted(_ text: String) -> String {
  "\"\(text.split(separator: "\0", omittingEmptySubsequences: false).joined(separator: #"\0"#))\" (\(text.utf8.count) bytes)"
}

/// The files would be opened, and the output emptied, before the program is run.
@Test func aWordThatHoldsANULIsRefusedAndNothingIsRunWithWhatStandsBeforeIt() throws {
  try inFolder { folder in
    let (kept, output) = ("\(folder)/kept", "\(folder)/output")
    for file in [kept, output] { try Data("before".utf8).write(to: URL(fileURLWithPath: file)) }
    #expect(
      refusal {
        try run(["rm", "-f", "\(kept)\0old"], output: .file(output), errors: .ofThisProcess)
      }
        == "cannot start rm -f \(kept)\\0old: word 3 of its words, \(counted("\(kept)\0old")), \(endsAtANUL)"
        + "\(counted(kept)): \(splitOrGive("word"))")
    for file in [kept, output] {
      let textOfFile = try String(contentsOfFile: file, encoding: .utf8)
      #expect(textOfFile == "before")
    }
    #expect(
      refusal { try run(["true\0false"], output: nowhere, errors: nowhere) }
        == "cannot start true\\0false: word 1 of its words, \"true\\0false\" (10 bytes), \(endsAtANUL)\"true\" (4 bytes): "
        + splitOrGive("word"))
  }
}

/// As one that was to be split at its NULs is, of a folder of many files. It is cut between two of Unicode's scalars, and a
/// letter there is of two bytes, so that every other place is inside one: the end of what is shown is, and with a letter of
/// one byte before the NUL its start too.
@Test(arguments: [("", ""), ("a", ""), ("", "a")])
func aLongWordThatHoldsANULIsShownByAPartOfItAroundTheFirst(beginningWith one: String, last: String)
  throws
{
  let e = "\u{e9}"
  let (before, behind) = (
    one + String(repeating: e, count: 50_000) + last, String(repeating: "\(e)\0", count: 50_000)
  )
  let word = "\(before)\0\(behind)"
  let refused = try #require(
    refusal { try run(["true", word, before], output: nowhere, errors: nowhere) })
  func es(_ count: Int) -> String { String(repeating: e, count: count) }
  let part = "…\(es(last.isEmpty ? 100 : 99))\(last)\\0\(String(repeating: "\(e)\\0", count: 66))…"
  // from its beginning, as it holds none
  let beginning = "\(one)\(es(one.isEmpty ? 200 : 199))…"
  let (all, first) = ("(\(word.utf8.count) bytes)", "(\(before.utf8.count) bytes)")
  #expect(
    refused
      == "cannot start true \(part) \(all) \(beginning) \(first): word 2 of its words, \"\(part)\" \(all), \(endsAtANUL)"
      + "\"\(beginning)\" \(first): \(splitOrGive("word"))")
}

/// All of it where it has no more than 400 bytes, and else its last 400, though the NUL stands less than 200 before its end.
@Test func aWordWhoseNULStandsNearItsEndIsShownWholeOrByItsLast400Bytes() {
  func a(_ count: Int) -> String { String(repeating: "a", count: count) }
  for (word, shown) in [
    ("\(a(300))\0\(a(99))", "\(a(300))\\0\(a(99))"), ("\(a(399))\0", "\(a(399))\\0"),
    ("\(a(400))\0", "…\(a(399))\\0"), ("\(a(900))\0\(a(99))", "…\(a(300))\\0\(a(99))"),
  ] {
    let refused = refusal { try run(["true", word], output: nowhere, errors: nowhere) } ?? "none"
    #expect(
      refused.contains("word 2 of its words, \"\(shown)\" (\(word.utf8.count) bytes), holds a NUL"),
      "\(refused)")
  }
}

/// As no refusal shows a word past the twelfth, which may be a secret.
@Test func aWordPastTheTwelfthThatHoldsANULIsRefusedByItsNumberAndItsLengthAlone() {
  let words = ["true"] + (2...12).map(String.init)
  #expect(
    refusal { try run(words + ["13", "--password=sécret\0"], output: nowhere, errors: nowhere) }
      == "cannot start true 2 3 4 5 6 7 8 9 10 11 12 and 2 more words: word 14 of its words, of 19 bytes, \(endsAtANUL)the "
      + "first 18 bytes of it: \(splitOrGive("word"))")
}

@Test(arguments: ["input", "output", "errors", "folder"])
func aPathThatHoldsANULIsRefusedAndTheOneBeforeItIsNeitherReadNorEmptied(use: String) throws {
  try inFolder { folder in
    let file = "\(folder)/file"
    try Data("before".utf8).write(to: URL(fileURLWithPath: file))
    let before = use == "folder" ? folder : file
    let path = "\(before)\0old"
    let refused = refusal {
      let end = try Running(
        ["true"], in: use == "folder" ? path : nil, input: use == "input" ? path : "/dev/null",
        output: use == "output" ? .file(path) : nowhere,
        errors: use == "errors" ? .file(path) : nowhere
      ).wait(stoppingAfter: programTimeBound)
      #expect(end == .exited(0))
    }
    let which =
      use == "folder"
      ? "the path of the folder it is to start in (in:)"
      : "the path of the file of its \(use) (\(use):)"
    #expect(
      refused
        == "cannot start true: \(which), \(counted(path)), \(endsAtANUL)\(counted(before)): \(splitOrGive("path"))"
    )
    let textOfFile = try String(contentsOfFile: file, encoding: .utf8)
    #expect(textOfFile == "before")
  }
}

/// A value may be a secret, so the refusal shows none of it.
@Test func aVariableThatHoldsANULIsRefusedAndItsValueIsNotShown() {
  for (environment, wanted) in [
    (
      ProgramEnvironment.ofThisProcess(adding: ["A": "1", "TOKEN": "sécret\0rest"]),
      "the value of its variable \"TOKEN\", of 12 bytes, \(endsAtANUL)the first 7 bytes of it. The value is not shown, as it "
        + "may be a secret: \(splitOrGive("value"))"
    ),
    (
      .ofThisProcess(adding: ["A": "b\0"]),
      "the value of its variable \"A\", of 2 bytes, \(endsAtANUL)the first byte of it. The value is not shown, as it may be a "
        + "secret: \(splitOrGive("value"))"
    ),
    (
      .ofThisProcess(adding: ["A": "\0b"]),
      "the value of its variable \"A\", of 2 bytes, \(endsAtANUL)nothing of it. The value is not shown, as it may be a "
        + "secret: \(splitOrGive("value"))"
    ),
    (
      .ofThisProcess(adding: ["\0C": "1"]),
      "the name of its variable, \"\\0C\" (2 bytes), \(endsAtANUL)no variable of it: \(splitOrGive("name"))"
    ),
    (
      .only(["AB\0C": "1", "PATH": "/usr/bin:/bin"]),
      "the name of its variable, \"AB\\0C\" (4 bytes), \(endsAtANUL)\"AB\" (2 bytes), and none of its value: "
        + splitOrGive("name")
    ),
  ] {
    #expect(
      refusal { try run(["true"], environment: environment, output: nowhere, errors: nowhere) }
        == "cannot start true: \(wanted)")
  }
}

// MARK: the names of variables

/// With what is shown of the name up to its first "=", and how many bytes stand behind that and in the value beside it.
private let namesThatHoldAnEqualsSign:
  [(name: String, value: String, shown: String, behind: String, beside: String)] = [
    ("API_KEY=s\u{e9}cret", "", "\"API_KEY\" (7 bytes)", "7 bytes", "0 bytes"),
    // of the lines JAVA_OPTS=-Dx=1, API_KEY=abcd== and A==x, split at their last "="
    ("JAVA_OPTS=-Dx", "1", "\"JAVA_OPTS\" (9 bytes)", "3 bytes", "1 byte"),
    ("API_KEY=abcd=", "", "\"API_KEY\" (7 bytes)", "5 bytes", "0 bytes"),
    ("A=", "x", "\"A\" (1 byte)", "0 bytes", "1 byte"),
    // one character of Swift's with the mark behind it
    ("A=\u{301}", "1", "\"A\" (1 byte)", "2 bytes", "1 byte"),
    ("KEY=s\u{e9}cret\0rest", "a\0b", "\"KEY\" (3 bytes)", "12 bytes", "3 bytes"),
    ("=B\0C", "1", "\"\" (0 bytes)", "3 bytes", "1 byte"),
    ("=", "1", "\"\" (0 bytes)", "0 bytes", "1 byte"),
  ]

private let giveItAName = "give the variable a name, or leave it out"

/// Such a name is a whole NAME=value, or what stood before a later "=" of a line that was split there: the rest of the value
/// is beside it then, and the mend is not to lose that. Neither part is shown, as the value may be a secret.
@Test(arguments: namesThatHoldAnEqualsSign)
func aVariableWhoseNameHoldsAnEqualsSignIsRefusedWithAMendThatLosesNoPartOfItsValue(
  name: String, value: String, shown: String, behind: String, beside: String
) {
  let mend =
    name.utf8.first == UInt8(ascii: "=")
    ? giveItAName
    : "give \(shown.prefix { $0 != " " }) as the name. Where a line was split at a later \"=\", split it at its first: the value is "
      + "then what stands behind the first \"=\", one more \"=\" and the value given beside the name. Where a whole NAME=value was "
      + "given as the name, and the value beside it is no part of that, the value is what stands behind the first \"=\""
  for environment in [
    ProgramEnvironment.ofThisProcess(adding: [name: value]),
    .only([name: value, "PATH": "/usr/bin:/bin"]),
  ] {
    #expect(
      refusal { try run(["true"], environment: environment, output: nowhere, errors: nowhere) }
        == "cannot start true: the name of a variable given in environment: holds \"=\", at which the system ends a name: up to "
        + "its first \"=\" it is \(shown), with \(behind) behind that, and it was given with a value of \(beside). What stands "
        + "behind the \"=\" and that value are not shown, as they may be secrets: \(mend)")
  }
}

/// What stands before the "=" would be refused for its NUL if it were given as the name. Behind the "=" may be a secret, and so may the
/// value be, which is a part of it where a line was split at a later "=".
@Test(arguments: [
  (
    "HOME\0FOO=s\u{e9}cret", "of 16 bytes and \"HOME\\0FOO\" (8 bytes)",
    "\"HOME\" (4 bytes), and none of its value"
  ),
  ("A\0B=c\0D=e", "of 9 bytes and \"A\\0B\" (3 bytes)", "\"A\" (1 byte), and none of its value"),
  ("\0C=", "of 3 bytes and \"\\0C\" (2 bytes)", "no variable of it"),
])
func aVariableWhoseNameHoldsANULBeforeAnEqualsSignIsRefusedForTheNUL(
  name: String, shown: String, read: String
) {
  for environment in [
    ProgramEnvironment.ofThisProcess(adding: [name: "beside"]),
    .only([name: "beside", "PATH": "/usr/bin:/bin"]),
  ] {
    #expect(
      refusal { try run(["true"], environment: environment, output: nowhere, errors: nowhere) }
        == "cannot start true: the name of its variable, \(shown) up to its first \"=\", \(endsAtANUL)\(read). What stands behind the "
        + "\"=\" and the value given beside the name are not shown, as they may be secrets: split the text that it was taken from at "
        + "its NULs, as where they divide the variables that env -0 writes, and then each part at its first \"=\" into a name and its "
        + "value, or give the name that was meant")
  }
}

@Test func aVariableOfNoNameIsRefused() {
  #expect(
    refusal {
      try run(
        ["true"], environment: .ofThisProcess(adding: ["": "1"]), output: nowhere, errors: nowhere)
    }
      == "cannot start true: the name of a variable given in environment: is empty, and the system would have read no variable "
      + "of it: \(giveItAName)")
}

private let nothingIsLeftOut =
  "No variable has such a name, so nothing would have been left out by it, and the program would have been given the variable that was meant"

private let namesThatLeaveNothingOut: [(name: String, why: String)] = [
  (
    "API_KEY=s\u{e9}cret",
    " holds \"=\", at which the system ends a name: up to its first \"=\" it is \"API_KEY\" (7 bytes), with 7 bytes behind that. What "
      + "stands behind the \"=\" is not shown, as it may be a secret. \(nothingIsLeftOut): give \"API_KEY\" alone, without the \"=\" and what stands behind it"
  ),
  (
    "A=b\0c",
    " holds \"=\", at which the system ends a name: up to its first \"=\" it is \"A\" (1 byte), with 3 bytes behind that. What stands "
      + "behind the \"=\" is not shown, as it may be a secret. \(nothingIsLeftOut): give \"A\" alone, without the \"=\" and what stands behind it"
  ),
  (
    "=b",
    " holds \"=\", at which the system ends a name: up to its first \"=\" it is \"\" (0 bytes), with 1 byte behind that. What stands "
      + "behind the \"=\" is not shown, as it may be a secret. \(nothingIsLeftOut): give the name of the variable that is to be left out"
  ),
  (
    "HOME\0FOO=s\u{e9}cret\0B",
    ", of 18 bytes and \"HOME\\0FOO\" (8 bytes) up to its first \"=\", holds a NUL, a byte of 0, before that. What stands behind the \"=\" is "
      + "not shown, as it may be a secret. \(nothingIsLeftOut): split the text at its NULs, as where they divide the variables that "
      + "env -0 writes, and give of each part only what stands before its first \"=\", or give the name that was meant"
  ),
  (
    "HOME\0PATH",
    ", \"HOME\\0PATH\" (9 bytes), holds a NUL, a byte of 0. \(nothingIsLeftOut): split the text at its NULs, as where they divide a list of "
      + "names, or give the name that was meant"
  ),
]

/// Who leaves a variable out mostly keeps a secret from the program, which would be started with it and no word of that. What stands behind
/// the "=" may be that secret. The program, which is not to be started, would empty the file.
@Test(arguments: namesThatLeaveNothingOut)
func aNameToLeaveOutThatNoVariableCanHaveIsRefusedAndNothingIsStarted(name: String, why: String)
  throws
{
  try inFolder { folder in
    let file = "\(folder)/file"
    try Data("before".utf8).write(to: URL(fileURLWithPath: file))
    // the first alone is one that a variable may have
    let environment = ProgramEnvironment.ofThisProcess(leavingOut: ["HOME", name])
    let wanted = "cannot start true: a name given in leavingOut:\(why)"
    #expect(
      refusal {
        try run(["true"], environment: environment, output: .file(file), errors: nowhere)
      } == wanted)
    #expect(refusal { _ = try programOnPath("true", environment: environment) } == wanted)
    let textOfFile = try String(contentsOfFile: file, encoding: .utf8)
    #expect(textOfFile == "before")
  }
}

/// This process may have a variable of no name, which the empty one leaves out, and need not have each that a caller names.
@Test func aNameToLeaveOutThatIsEmptyOrOfNoVariableOfThisProcessRefusesNoStart() throws {
  let printed = try answer(
    ["sh", "-c", #"echo "${A:-none}""#],
    environment: .ofThisProcess(adding: ["A": "1"], leavingOut: ["", "NO_SUCH_NAME_OF_THE_TESTS"]))
  #expect(printed == "1")
}

/// What a place of the test program prints, in a process that was started with these entries as its variables: no start of
/// the library's gives one that is no UTF-8, that stands there twice or that has no "=". Whoever starts a process may.
private func printed(by place: Place, startedWith entries: [[UInt8]]) throws -> [UInt8] {
  try inFolder { folder in
    let itsWords = try testProgram(in: place)
    let output = "\(folder)/output"
    let words = unsafe itsWords.map { unsafe strdup($0) } + [nil]
    let variables =
      unsafe entries.map { unsafe strdup($0.map { CChar(bitPattern: $0) } + [0]) } + [nil]
    defer { for unsafe text in unsafe words + variables { unsafe free(text) } }
    #if canImport(Darwin)
      var actions: posix_spawn_file_actions_t?
    #else
      var actions = unsafe posix_spawn_file_actions_t()
    #endif
    unsafe posix_spawn_file_actions_init(&actions)
    defer { unsafe posix_spawn_file_actions_destroy(&actions) }
    unsafe posix_spawn_file_actions_addopen(&actions, 1, output, O_WRONLY | O_CREAT, 0o600)
    var pid = pid_t()
    let status = unsafe posix_spawn(&pid, itsWords[0], &actions, nil, words, variables)
    try #require(status == 0)
    try #require(waitpid(pid, nil, 0) == pid)
    return Array(try Data(contentsOf: URL(fileURLWithPath: output)))
  }
}

/// Whoever starts a process may give it an entry with nothing before its "=", and nobody who starts a program from there
/// has written it. A program has it as this process does, also where it is handed on by `.only`.
@Test func aProcessThatWasGivenAVariableOfNoNameStartsItsProgramsWithIt() throws {
  let printed = try printed(
    by: .startsEnvWithItsOwnVariables,
    startedWith: ["=odd=1", "no equals sign", "PATH=/usr/bin:/bin"].map { Array($0.utf8) })
  #expect(
    String(decoding: printed, as: UTF8.self)
      == "with its own: =odd=1\nwith A over them: =odd=1 A=1\nwith those alone: =odd=1\nthe work went on\ncleaned up\n"
  )
}

/// The first is a name and a value in Latin-1, whose byte E9 is an "é" there and no UTF-8.
private let entriesThatNoStringHolds: [[UInt8]] = [
  Array("LATIN".utf8) + [0xe9] + Array("=caf".utf8) + [0xe9], Array("TWICE=first".utf8),
  Array("TWICE=second".utf8), Array("no equals sign".utf8), Array("=of no name".utf8),
]

/// `env` prints each entry as it was given it. The library changes those alone that the start names, by the whole name, and
/// sorts them: one of no name first, and one with no "=" by its own bytes. A program is looked for on the first PATH, as the
/// place does for the one that cleans up.
@Test(arguments: [
  (change: ChangeOfItsVariables.none, given: [String](), leftOut: [Int]()),
  (change: .addsTWICE, given: ["TWICE=given"], leftOut: [1, 2]),
  (change: .leavesTWICEOut, given: [], leftOut: [1, 2]),
  (change: .leavesLATINOut, given: [], leftOut: []),
  (change: .leavesTheOneOfNoNameOut, given: [], leftOut: [4]),
])
func aProgramIsGivenTheVariablesOfThisProcessByteForByte(
  change: ChangeOfItsVariables, given: [String], leftOut: [Int]
) throws {
  let printed = try printed(
    by: .startsEnvWithItsOwnVariablesAfterAChange(change),
    startedWith: entriesThatNoStringHolds + [
      Array("PATH=/usr/bin:/bin".utf8), Array("PATH=/no-such-folder-of-the-tests".utf8),
    ])
  let kept = entriesThatNoStringHolds.indices.filter { !leftOut.contains($0) }
    .map { entriesThatNoStringHolds[$0] }
  let byTheirNames =
    kept.filter { $0.first == UInt8(ascii: "=") }
    + kept.filter { $0.starts(with: "LATIN".utf8) }
    + (kept.filter { $0.starts(with: "TWICE".utf8) } + given.map { Array($0.utf8) })
    + kept.filter { $0.starts(with: "no".utf8) }
  // the C library or the system may have added others of its own to them
  let ofTheTest = printed.split(separator: UInt8(ascii: "\n")).map(Array.init).filter { line in
    ["=", "LATIN", "TWICE", "no "].contains { line.starts(with: $0.utf8) }
  }
  let text = String(decoding: printed, as: UTF8.self)
  #expect(ofTheTest == byTheirNames, "\(text)")
  #expect(text.hasSuffix("the work went on\ncleaned up\n"), "\(text)")
}

// MARK: sorted

/// `env` prints them as it was given them. One run in 20! would find them in this order by chance.
@Test func aProgramIsGivenItsVariablesSortedByTheirNames() throws {
  let names = (1...20).map { "V\($0)" }
  let variables = Dictionary(uniqueKeysWithValues: names.map { ($0, "1") })
  let printed = try answer(["/usr/bin/env"], environment: .only(variables))
  #expect(printed.split(separator: "\n").map(String.init) == names.sorted().map { "\($0)=1" })
}

/// Swift puts the first behind the second, as it compares the one letter that the "e" and its mark are the same as.
@Test func aProgramIsGivenItsVariablesInTheOrderOfTheBytesOfTheirNames() throws {
  let printed = try answer(["/usr/bin/env"], environment: .only(["e\u{301}": "1", "f": "2"]))
  #expect(Array(printed.utf8) == Array("e\u{301}=1\nf=2".utf8))
}

/// The process has a variable whose name is one letter, "\u{e9}". The same letter as an "e" and a mark is another name to the
/// system, and the same to Swift: were the names compared as Swift compares two texts, a variable that is given would take the place of
/// that one, and the name of the one would leave out the other.
@Test func aNameThatIsAnothersLetterInOtherBytesIsAVariableOfItsOwn() throws {
  let printed = try answer(
    testProgram(in: .changesAVariableNamedByOneLetter),
    environment: .ofThisProcess(adding: ["\u{e9}": "its own"]))
  let wanted =
    "added: e\u{301}=given \u{e9}=its own\nleft out by the other: \u{e9}=its own\nleft out: \n"
    + "the work went on\ncleaned up"
  #expect(Array(printed.utf8) == Array(wanted.utf8), "\(printed)")
}

// MARK: by bytes

/// What stands behind the "/" and behind the ":" is a mark that is one character of Swift's with it.
@Test func aProgramIsStartedByAPathWhoseSlashHasACombiningMarkBehindIt() throws {
  try inFolder { folder in
    let (tool, itsFolder) = ("\u{301}tool", "\u{301}bin")
    for name in ["bin", itsFolder] {
      try run(["mkdir", "\(folder)/\(name)"], output: nowhere, errors: .ofThisProcess)
      try makeFileThatRuns("\(folder)/\(name)/\(tool)", holding: "#!/bin/sh\necho ran\n")
    }
    let answered = try answer(["bin/\(tool)"], in: folder)
    #expect(answered == "ran")
    let itsPath = ProgramEnvironment.only(["PATH": "/no-such-folder-of-the-tests:\(itsFolder)"])
    let answeredByItsPath = try answer([tool], in: folder, environment: itsPath)
    #expect(answeredByItsPath == "ran")
  }
}

/// It holds a quote and a "/", each with such a mark behind it. The command makes that folder and no other.
@Test func aCommandOfARefusalNamesByOneWordAPathWhoseQuoteHasACombiningMarkBehindIt() throws {
  try inFolder { folder in
    let missing = "\(folder)/it'\u{301}s none; echo '\u{301}/\u{301}deeper"
    let output = "\(missing)/output"
    let refused = try #require(
      refusal { try run(["true"], output: .file(output), errors: nowhere) })
    let command = try #require(
      refused.firstMatch(
        of: /as by (mkdir -p .+), or, in the code of this call, give output: another file/)?.output
        .1,
      "\(refused)")
    try run(["sh", "-c", String(command)], output: nowhere, errors: .ofThisProcess)
    try run(["true"], output: .file(output), errors: nowhere)
  }
}

/// An Arabic number sign is one character with the "/" behind it.
@Test func anInputOfAFolderIsNamedAsOneAlsoWhereItsLastSlashIsOneCharacterWithWhatIsBeforeIt()
  throws
{
  try inFolder { folder in
    let input = "\(folder)/missing\u{600}/"
    #expect(
      refusal { _ = try Running(["true"], input: input, output: nowhere, errors: nowhere) }
        == "cannot start true or open \(input): No such file or directory: it is the file of its input that cannot be "
        + "opened: that path is one of a folder, not of a file: give input: another file")
  }
}

// MARK: a refused start and its files

#if canImport(Darwin)
  /// The system makes no file in a folder with that flag, which its owner may set, and says EPERM. The output is a device, which
  /// a start always comes past.
  @Test func anErrorsFileThatMayNotBeMadeIsNamedWhereTheOutputIsADevice() throws {
    try inFolder { folder in
      let errors = "\(folder)/errors"
      try run(["chflags", "uchg", folder], output: nowhere, errors: .ofThisProcess)
      let refused = refusal { try run(["true"], output: nowhere, errors: .file(errors)) }
      try run(["chflags", "nouchg", folder], output: nowhere, errors: .ofThisProcess)
      #expect(
        refused
          == "cannot start true or open \(errors): Operation not permitted: it is the file of its errors that cannot be "
          + "opened: what mends it is not known here: look at it with ls -ld \(quoted(errors)), or, in the code of this call, give errors: another file"
      )
    }
  }
#endif

/// As the words at `Running.init` say. The first is refused by this library, and each other by the system: at the program, at
/// the folder, and at the errors and the input, which it opens last and first.
@Test
func aStartThatTheSystemRefusesHasEmptiedTheFilesBeforeTheCauseAndOneThatTheLibraryRefusesNone()
  throws
{
  try inFolder { folder in
    let (output, errors) = ("\(folder)/output", "\(folder)/errors")
    let tool = "\(folder)/tool"
    try makeFileThatRuns(tool, holding: "#!/no-such-folder-of-the-tests/sh\n")
    func left(by start: () throws -> Void) throws -> [String] {
      for file in [output, errors] {
        try Data("before".utf8).write(to: URL(fileURLWithPath: file))
      }
      #expect(throws: Refused.self) { try start() }
      return try [output, errors].map { try String(contentsOfFile: $0, encoding: .utf8) }
    }
    let leftByNoProgram = try left {
      try run(["\(folder)/none"], output: .file(output), errors: .file(errors))
    }
    #expect(leftByNoProgram == ["before", "before"])
    let leftByOneOfNoInterpreter = try left {
      try run([tool], output: .file(output), errors: .file(errors))
    }
    #expect(leftByOneOfNoInterpreter == ["", ""])
    // root may enter it
    if isNotRoot {
      let closed = "\(folder)/closed"
      try FileManager.default.createDirectory(atPath: closed, withIntermediateDirectories: false)
      let status = unsafe chmod(closed, 0)
      try #require(status == 0)
      // so that it can be removed with the folder it is in
      defer { unsafe chmod(closed, 0o700) }
      let leftByAClosedFolder = try left {
        try run(["true"], in: closed, output: .file(output), errors: .file(errors))
      }
      #expect(leftByAClosedFolder == ["", ""])
    }
    let leftByNoErrors = try left {
      try run(["true"], output: .file(output), errors: .file("\(folder)/none/errors"))
    }
    #expect(leftByNoErrors == ["", "before"])
    let leftByNoInput = try left {
      _ = try Running(
        ["true"], input: "\(folder)/none", output: .file(output), errors: .file(errors))
    }
    #expect(leftByNoInput == ["before", "before"])
  }
}

/// The start holds at its errors, a pipe that nobody reads yet, with its output emptied by then: what another program writes
/// there is written now, and then the pipe is read, so that the start goes on, is refused and looks for the cause. In a
/// process of its own, as a start that holds keeps every other of the process waiting.
@Test func aRefusedStartLeavesWhatAnotherProgramWroteIntoItsOutputSinceItWasEmptied() async {
  await #expect(processExitsWith: .success) {
    try sayingWhatIsThrown(
      by: { Issue.record($0) },
      in: {
        try inFolder { folder in
          let (output, errors) = ("\(folder)/output", "\(folder)/errors")
          let tool = "\(folder)/tool"
          try makeFileThatRuns(tool, holding: "#!/no-such-folder-of-the-tests/sh\n")
          try Data("before".utf8).write(to: URL(fileURLWithPath: output))
          let status = unsafe mkfifo(errors, 0o600)
          try #require(status == 0)
          Thread {
            var status = stat()
            while unsafe stat(output, &status) == 0, status.st_size > 0 { usleep(1_000) }
            let written = unsafe open(output, O_WRONLY | O_APPEND)
            _ = unsafe write(written, "meanwhile", 9)
            close(written)
            // kept open, as the look for the cause opens it too
            _ = unsafe open(errors, O_RDONLY)
          }.start()
          let refused = refusal {
            try run([tool], output: .file(output), errors: .file(errors))
          }
          #expect(
            refused?.hasPrefix(
              "cannot start \(tool): No such file or directory: the program is there, but not what "
            )
              == true, "\(refused ?? "none")")
          let textOfOutput = try String(contentsOfFile: output, encoding: .utf8)
          #expect(textOfOutput == "meanwhile")
        }
      })
  }
}
