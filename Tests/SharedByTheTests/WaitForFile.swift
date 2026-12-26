import Foundation
import ProcessRunner

/// Holds until `isSo` gives true, and refuses with what `refusal` gives where it has not within `timeThatOnlyAFaultTakes`.
public func waitUntil(_ isSo: () throws -> Bool, orRefuse refusal: () -> String) throws {
  let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
  while try !isSo() {
    if ContinuousClock.now > limit { throw Refused(refusal()) }
    usleep(10_000)
  }
}

/// Holds until a program of the test's has written it. One that has not within `timeThatOnlyAFaultTakes` fails the test,
/// and is let go of as the test ends by that.
public func waitForFile(_ path: String) throws {
  try waitUntil(
    { FileManager.default.fileExists(atPath: path) },
    orRefuse: {
      "\(path) is not there after \(timeThatOnlyAFaultTakes): look at the program that is to write it"
    })
}
