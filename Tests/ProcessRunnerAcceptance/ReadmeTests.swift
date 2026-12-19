import Foundation
import ProcessRunner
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
  let (end, text) = try attempt([try besideTheTests("example")], in: root.path)
  #expect(end == .exited(0))
  #expect(text.contains("git version "), "\(text)")
}
