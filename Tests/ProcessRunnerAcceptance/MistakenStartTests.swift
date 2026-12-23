import Foundation
import ProcessRunner
import Testing

// MARK: sorted

/// `env` prints them as it was given them. One run in 20! would find them in this order by chance.
@Test func aProgramIsGivenItsVariablesSortedByTheirNames() throws {
  let names = (1...20).map { "V\($0)" }
  let variables = Dictionary(uniqueKeysWithValues: names.map { ($0, "1") })
  let printed = try answer(["/usr/bin/env"], environment: .only(variables))
  #expect(printed.split(separator: "\n").map(String.init) == names.sorted().map { "\($0)=1" })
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
    #expect(try answer(["bin/\(tool)"], in: folder) == "ran")
    let itsPath = ProgramEnvironment.only(["PATH": "/no-such-folder-of-the-tests:\(itsFolder)"])
    #expect(try answer([tool], in: folder, environment: itsPath) == "ran")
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
      refused.firstMatch(of: /as by (mkdir -p .+), or give another file/)?.output.1, "\(refused)")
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
        + "opened: that path is one of a folder, not of a file: give another file in input:")
  }
}
