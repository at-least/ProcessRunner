import Foundation

/// A folder of the test's own below that of the temporary files, which is removed with all in it once `work` is over.
public func inFolder<Made>(_ work: (String) throws -> Made) throws -> Made {
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "process-runner-tests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: folder) }
  return try work(folder.path)
}
