import Foundation
import Testing

@testable import ProcessRunner

@Test func aProgramsCandidatesFollowThePATHAndAFolderNotFromTheRootIsReadInTheFolderItStartsIn() {
  #expect(candidates("tool/x", on: "/two", in: nil, from: "/here") == ["/here/tool/x"])
  #expect(candidates("./x", on: "/two", in: "sub", from: "/here") == ["/here/sub/./x"])
  #expect(candidates("/a/x", on: "/two", in: "sub", from: "/here") == ["/a/x"])
  #expect(
    candidates("tool", on: "one:/two:", in: nil, from: "/here")
      == ["/here/one/tool", "/two/tool", "/here/tool"])
  #expect(
    candidates("tool", on: "one:/two:", in: "sub", from: "/here")
      == ["/here/sub/one/tool", "/two/tool", "/here/sub/tool"])
  #expect(
    candidates("tool", on: "one:/two:", in: "/there", from: "/here")
      == ["/there/one/tool", "/two/tool", "/there/tool"])
}

/// Where this process's folder has no path, what is read in it is given as it was written, and never from /. An entry of the
/// PATH is passed over there.
@Test func inAFolderWithNoPathNoCandidateIsMadeFromTheRoot() {
  #expect(candidates("./x", on: "/two", in: nil, from: "") == ["./x"])
  #expect(candidates("./x", on: "/two", in: "sub", from: "") == ["sub/./x"])
  #expect(candidates("tool", on: "one:/two:", in: nil, from: "") == ["/two/tool"])
  #expect(candidates("tool", on: "one:/two:", in: "sub", from: "") == ["/two/tool"])
  #expect(
    candidates("tool", on: "one:", in: "/there", from: "") == ["/there/one/tool", "/there/tool"])
}

/// A turn that is over does not end the wait.
@Test func aWaitWithNoBoundOutlastsATurnOfItsOwn() throws {
  let program = try Running(
    ["sh", "-c", "sleep \(1.5 * Running.secondsOfATurn); exit 4"], output: .ofThisProcess,
    errors: .ofThisProcess)
  #expect(try program.waitWithNoBound() == .exited(4))
}
