import Foundation
import Testing

@testable import ProcessRunner

/// None is made a path from the root, as the folder that it is read in may have none.
@Test func aProgramsCandidatesFollowThePATHAndEachIsAsTheSystemReadsItInTheFolderItStartsIn() {
  #expect(candidates("tool/x", on: "/two") == ["tool/x"])
  #expect(candidates("./x", on: "/two") == ["./x"])
  #expect(candidates("/a/x", on: "/two") == ["/a/x"])
  #expect(candidates("tool", on: "one:/two:") == ["one/tool", "/two/tool", "./tool"])
}

@Test func whatAProgramReadsInTheFolderItStartsInIsLookedForInThatOne() {
  #expect(asReadHere("one/tool", in: nil) == "one/tool")
  #expect(asReadHere("one/tool", in: "sub") == "sub/one/tool")
  #expect(asReadHere("one/tool", in: "/there") == "/there/one/tool")
  #expect(asReadHere("/two/tool", in: "sub") == "/two/tool")
}

/// The system reads bytes, and Swift's characters may be of several: a mark with a combining one behind it is another, and so
/// is one behind an Arabic number sign. No test may make a file whose path begins so.
@Test func aSlashAndAColonAreSeenWhateverStandsBesideThem() {
  #expect(
    candidates("\u{301}tool", on: "/one:\u{301}two") == [
      "/one/\u{301}tool", "\u{301}two/\u{301}tool",
    ])
  #expect(candidates("bin/\u{301}tool", on: "/one") == ["bin/\u{301}tool"])
  #expect(candidates("bin\u{600}/tool", on: "/one") == ["bin\u{600}/tool"])
  #expect(asReadHere("/\u{301}tool", in: "sub") == "/\u{301}tool")
  #expect(fromTheRoot("/\u{301}tool") == "/\u{301}tool")
  #expect(readInAFolderWithNoPath("/\u{301}tool", whereThatIsThere: "") == nil)
}

@Test(arguments: ["it's", "'\u{301}; echo more", "\u{600}'; echo more", "'", "a b\u{301}", "\r\n"])
func aPathIsOneWordOfAShellAsARefusalShowsIt(path: String) throws {
  let read = try attempt(["sh", "-c", "printf '<%s>' \(quotedForAShell(path))"])
  #expect(read.end == .exited(0))
  // by its bytes, as two strings may be equal to Swift that a system tells apart
  #expect(Array(read.text.utf8) == Array("<\(path)>".utf8))
}

/// A turn that is over does not end the wait.
@Test func aWaitWithNoBoundOutlastsATurnOfItsOwn() throws {
  let program = try Running(
    ["sh", "-c", "sleep \(1.5 * Running.secondsOfATurn); exit 4"], output: .ofThisProcess,
    errors: .ofThisProcess)
  #expect(try program.waitWithNoBound() == .exited(4))
}
