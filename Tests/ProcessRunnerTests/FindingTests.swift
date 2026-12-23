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

/// A turn that is over does not end the wait.
@Test func aWaitWithNoBoundOutlastsATurnOfItsOwn() throws {
  let program = try Running(
    ["sh", "-c", "sleep \(1.5 * Running.secondsOfATurn); exit 4"], output: .ofThisProcess,
    errors: .ofThisProcess)
  #expect(try program.waitWithNoBound() == .exited(4))
}

@Test func aWaitTheSystemRefusesIsNoEnd() {
  // this process's own pid is no child of it
  #expect(throws: Refused.self) { try Running.endByNow(of: getpid()) }
}
