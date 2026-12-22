import Foundation
import Testing

@testable import ProcessRunner

/// A signal to a group reaches each process of it, so one that is to be left would be ended with the one beside it.
@Test func aGroupThatHoldsAProcessNotChosenIsLeft() throws {
  let running = try Running(
    [
      "sh", "-c", #"perl -e 'setpgrp(0, 0); exec("sh", "-c", "sleep 30 & sleep 30; true")' & wait"#,
    ],
    output: "/dev/null", errors: "/dev/null")
  var started = running.processes()
  while started.count < 4 {
    usleep(10_000)
    started = running.processes()
  }
  let (program, leader, beside) = (started[0], started[1], started[2])
  #expect(otherGroups(startedBy: program) == [leader])
  #expect(otherGroups(startedBy: program, where: { $0 == leader }) == [leader])
  #expect(otherGroups(startedBy: program, where: { $0 == beside }) == [])
}
