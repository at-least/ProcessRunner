import ProcessRunner

/// Does the work, then removes the folder the work wrote, also where a signal ended the work.
func removing(_ folder: String, after work: () throws -> Void) throws {
  defer {
    do {
      try run(
        ["rm", "-rf", folder], output: .ofThisProcess, errors: .ofThisProcess,
        afterASignal: .startsAsCleanup)
    } catch {
      print("\(folder) is left: \(error)")
    }
  }
  try work()
}
