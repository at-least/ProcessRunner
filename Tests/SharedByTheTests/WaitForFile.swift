import Foundation
import ProcessRunner

/// Holds until a program of the test's has written it. One that has not within `timeThatOnlyAFaultTakes` fails the test,
/// and is let go of as the test ends by that.
public func waitForFile(_ path: String) throws {
  let limit = ContinuousClock.now + timeThatOnlyAFaultTakes
  while !FileManager.default.fileExists(atPath: path) {
    if ContinuousClock.now > limit {
      throw Refused(
        "\(path) is not there after \(timeThatOnlyAFaultTakes): look at the program that is to write it"
      )
    }
    usleep(10_000)
  }
}
