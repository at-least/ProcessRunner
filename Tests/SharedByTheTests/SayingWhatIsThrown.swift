/// For what throws in a test that runs in a process of its own (`processExitsWith:`): an error that such a test lets out ends that
/// process by a trap, and of the error nothing is said anywhere. `record` is a call of `Issue.record`: the package of the tests is not
/// imported here, as the test program is linked with this.
public func sayingWhatIsThrown<Made>(
  by record: (any Error) -> Void, in work: () throws -> Made
) throws -> Made {
  do { return try work() } catch {
    record(error)
    throw error
  }
}
