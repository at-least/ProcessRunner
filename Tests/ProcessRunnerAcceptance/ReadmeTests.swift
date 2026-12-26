import Foundation
import ProcessRunner
import SharedByTheTests
import Testing

private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent()

@Test func theReadmesExampleIsTheOneThatIsBuiltAndRun() throws {
  let example = try String(
    contentsOf: root.appending(path: "Tests/Example/main.swift"), encoding: .utf8)
  let readme = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8)
  #expect(
    readme.contains("```swift\n\(example)```\n"),
    "README.md's first example is not Tests/Example/main.swift: write that file's text in its place"
  )
  let text = try textInOneLog(of: [try besideTheTests("example")], in: root.path)
  #expect(text.contains("git version "), "\(text)")
}

/// The signal comes in the midst of the work, once the folder is there.
@Test func theReadmesCleanupIsTheOneThatIsBuiltAndRunsAfterASignal() throws {
  let cleanup = try String(
    contentsOf: root.appending(path: "Tests/SignalledProgram/ReadmesCleanup.swift"),
    encoding: .utf8)
  let readme = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8)
  #expect(
    readme.contains("```swift\n\(cleanup)```\n"),
    "README.md's cleanup is not Tests/SignalledProgram/ReadmesCleanup.swift: write that file's text in its place"
  )
  try inFolder { folder in
    let own = "\(folder)/own"
    let text = try textInOneLog(
      of: try testProgram(in: .readmesCleanup(folder: own)), endingWith: .exited(128 + SIGTERM))
    #expect(
      text.contains("refused: this process was asked to end by signal 15 (SIGTERM): touch "),
      "\(text)")
    #expect(!FileManager.default.fileExists(atPath: own), "\(text)")
  }
}

@Test func theReadmeSaysTheTimesTheBoundOfTheOutputTheSystemsAndTheSwiftOfTheCode() throws {
  // a line may end between two words
  let readme = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8)
    .replacing("\n", with: " ")
  let killed = "killed \(Int(Running.timeToEnd / .seconds(1))) seconds later"
  #expect(readme.contains(killed), "README.md does not say Running.timeToEnd: write \(killed)")
  #expect(
    programTimeBound == .seconds(3600),
    "README.md calls it an hour: write there what it is, and here")
  let hour = "here the hour that `run`"
  #expect(readme.contains(hour), "README.md does not say programTimeBound: write \(hour)")
  let mebibytes = programOutputBound >> 20
  for bound in [
    "`answer`, `attempt` and `attemptInBytes` by \(mebibytes) MiB for the output and as many for the errors",
    "`attemptInOneLog` by \(mebibytes) MiB for the output and the errors together",
  ] {
    #expect(
      readme.contains(bound),
      "README.md does not say what programOutputBound is the bound of: write \(bound)")
  }
  let manifest = try String(contentsOf: root.appending(path: "Package.swift"), encoding: .utf8)
  let lowest = try #require(
    manifest.firstMatch(of: /platforms: \[\.macOS\(\.v([0-9]+)\)\]/)?.output.1,
    "Package.swift names its lowest macOS in another way: read it here in that way")
  #expect(
    readme.contains("For macOS \(lowest) and Linux"),
    "README.md does not say Package.swift's lowest macOS: write For macOS \(lowest) and Linux")
  let swift = try #require(
    manifest.firstMatch(of: /swift-tools-version: ([0-9.]+)/)?.output.1,
    "Package.swift names the Swift it needs in another way: read it here in that way")
  #expect(
    readme.contains("It needs Swift \(swift) or newer."),
    "README.md does not say the Swift that Package.swift needs: write It needs Swift \(swift) or newer."
  )
}
