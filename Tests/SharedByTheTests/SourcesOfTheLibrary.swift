public import Foundation

/// Of this checkout, which the tests were built in.
public let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources")

/// The compiler's words that build the library's sources as `mode` says, each file but those `without`, whose place another of the
/// test's takes. Each C target is given to it by a module map of the test's own in `folder`, so that nothing of the build folder is read.
public func compilersWords(_ mode: [String], without: Set<String> = [], in folder: String) throws
  -> [String]
{
  var words = ["swiftc"] + mode + ["-module-name", "ProcessRunner", "-swift-version", "6"]
  for target in ["ProcessTable", "SignalsAtTheStart", "VariablesOfThisProcess"] {
    let map = "\(folder)/\(target)"
    try FileManager.default.createDirectory(atPath: map, withIntermediateDirectories: false)
    let header = sources.appending(path: "\(target)/include/\(target).h").path
    try Data("module \(target) { header \"\(header)\" export * }\n".utf8)
      .write(to: URL(fileURLWithPath: "\(map)/module.modulemap"))
    words += ["-I", map]
  }
  let library = sources.appending(path: "ProcessRunner").path
  for file in try FileManager.default.contentsOfDirectory(atPath: library).sorted()
  where file.hasSuffix(".swift") && !without.contains(file) { words.append("\(library)/\(file)") }
  return words
}
