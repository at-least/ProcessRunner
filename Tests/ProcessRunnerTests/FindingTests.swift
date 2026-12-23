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

/// A turn that is over does not end the wait.
@Test func aWaitWithNoBoundOutlastsATurnOfItsOwn() throws {
  let program = try Running(
    ["sh", "-c", "sleep \(1.5 * Running.secondsOfATurn); exit 4"], output: .ofThisProcess,
    errors: .ofThisProcess)
  #expect(try program.waitWithNoBound() == .exited(4))
}
