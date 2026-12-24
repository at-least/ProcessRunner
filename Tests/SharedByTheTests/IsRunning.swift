import ProcessRunner

/// Whether the process runs, by one look. One killed and not yet waited for is a zombie: none that runs. On Linux one whose
/// main thread alone has ended is shown as a zombie too, and with an l, as it has more threads: it runs.
///
/// By a program of the cleanup's, as a place of the test program asks after a signal too.
public func isRunning(_ pid: Int32) throws -> Bool {
  let state = try attempt(
    ["ps", "-o", "stat=", "-p", "\(pid)"], stoppingAfter: timeThatOnlyAFaultTakes,
    atASignal: .runsAsCleanup
  ).output
  return !state.isEmpty && (!state.hasPrefix("Z") || state.contains("l"))
}
