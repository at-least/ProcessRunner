import ProcessRunner

do {
  // ended past a minute, with every process it started
  let (end, text) = try attempt(["git", "status", "--short"], stoppingAfter: .seconds(60))
  print(end == .exited(0) ? text : "git ended with \(end): \(text)")

  let version = try answer(["git", "--version"])
  print(version)
} catch {
  print("refused: \(error)")
}
