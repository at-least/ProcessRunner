import Foundation

// What a start is refused for before any file is opened, as the system would do another thing than was asked, or lose what
// a file holds, and say nothing of it.

/// The system opens the input first, then empties the same file for the output, and the program finds nothing to read.
func refuseToEmptyTheInput(
  _ input: String, before words: [String], in folder: String?, steps: [StepOfAStart]
) throws(Refused) {
  guard fileStatus(input).map({ $0.st_mode & S_IFMT }) == S_IFREG else { return }
  let written = steps.compactMap { step in
    if case .opens(let file) = step, file.use != .input, isOneFile(file.path, input) {
      file
    } else {
      nil
    }
  }
  if written.isEmpty { return }
  let its = written.map { "its \($0.use.rawValue)\($0.path == input ? "" : " (\($0.path))")" }
  let arguments = written.map { "\($0.use.rawValue):" }.joined(separator: " and ")
  throw Refused(
    "cannot start \(Running.firstWords(of: words))\(folder.map { " in \($0)" } ?? ""): its input and "
      + "\(its.joined(separator: " and ")) are one file, \(input), which the system empties before the program reads it: "
      + "give another file in \(arguments), and put that in the place of \(input) once the program has ended"
  )
}
