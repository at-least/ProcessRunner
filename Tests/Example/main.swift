import ProcessRunner

do {
  // ended past a minute, with every process it started
  let (end, output, errors) = try attempt(
    ["git", "status", "--short"], stoppingAfter: .seconds(60))
  print(end == .exited(0) ? output : "\(errors)\ngit ended with \(end)")

  // its output and its errors in the order they were written, to be shown and not to be read as data
  let (ofTheCheck, log) = try attemptInOneLog(["git", "fsck", "--no-dangling"])
  print("\(log)\ngit ended with \(ofTheCheck)")

  let version = try answer(["git", "--version"])
  print(version)
} catch {
  print("refused: \(error)")
}
