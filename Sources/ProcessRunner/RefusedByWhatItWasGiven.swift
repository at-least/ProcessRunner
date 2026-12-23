import Foundation

// What a start is refused for before any file is opened, as the system would do another thing than was asked, or lose what
// a file holds, and say nothing of it.

/// The system opens the input first, then empties the same file for the output, and the program finds nothing to read.
func refuseToEmptyTheInput(
  _ input: String, before words: [String], in folder: String?, steps: [StepOfAStart]
) throws(Refused) {
  guard fileStatus(input).map({ $0.st_mode & S_IFMT }) == S_IFREG else { return }
  var written: [FileOfAStart] = []
  // what the program has as each descriptor by then: a path that names one, as /dev/stdin does, is opened in the program,
  // where it is another file than in this process
  var opened: [Int32: String] = [:]
  for case .opens(let file) in steps {
    let path = file.descriptorItNames.flatMap { opened[$0] } ?? file.path
    opened[file.use.descriptor] = path
    if file.use != .input, isOneFile(path, input) { written.append(file) }
  }
  if written.isEmpty { return }
  let its = written.map { "its \($0.use.rawValue)\($0.path == input ? "" : " (\($0.path))")" }
  // what a program had printed as it failed is not to stand in the place of what it reads, nor are its errors
  let onceDone = "in the place of \(input) once the program has ended with exit status 0"
  let mend =
    switch written.map(\.use) {
    case [.output]: "give another file in output:, and put that \(onceDone)"
    case [.errors]: "give another file in errors:"
    default:
      "give another file in output: and one of its own in errors:, and put that of output: alone \(onceDone)"
    }
  throw Refused(
    "cannot start \(Running.firstWords(of: words))\(folder.map { " in \($0)" } ?? ""): its input and "
      + "\(its.joined(separator: " and ")) are one file, \(input), which the system empties before the program reads it: "
      + mend
  )
}

/// The system ends each word, path and variable at a NUL, and would take what stands before it for the whole.
func refuseANUL(
  in words: [String], steps: [StepOfAStart], variables: [(key: String, value: String)]
) throws(Refused) {
  guard let found = whatHoldsANUL(among: words, steps: steps, variables: variables) else { return }
  throw Refused(
    "cannot start \(Running.firstWords(of: words.map(withEachNULShown))): \(found.which) holds a NUL, a byte of 0, at "
      + "which the system ends what it reads, and it would have read \(found.read): give it without the NUL. One is most "
      + "often there where a text whose parts NULs divide, as find -print0 writes it, was not split at them, or where a "
      + "C string was read past its end")
}

/// The first of them, and what the system would have read of it, in the words of the refusal.
private func whatHoldsANUL(
  among words: [String], steps: [StepOfAStart], variables: [(key: String, value: String)]
) -> (which: String, read: String)? {
  for (index, word) in words.enumerated() {
    if let read = word.bytesBeforeANUL {
      return ("word \(index + 1) of its words, \"\(withEachNULShown(word))\",", "\"\(read)\"")
    }
  }
  for step in steps {
    let (path, which) =
      switch step {
      case .opens(let file):
        (file.path, "the path of the file of its \(file.use.rawValue) (\(file.use.rawValue):)")
      case .enters(let folder): (folder, "the path of the folder it is to start in (in:)")
      }
    if let read = path.bytesBeforeANUL {
      return ("\(which), \"\(withEachNULShown(path))\",", "\"\(read)\"")
    }
  }
  for (name, value) in variables {
    if let read = name.bytesBeforeANUL {
      return (
        "the name of its variable \"\(withEachNULShown(name))\"",
        "\"\(read)\", and none of its value"
      )
    }
    if let read = value.bytesBeforeANUL {
      return (
        "the value of its variable \(name)",
        "the first \(read.utf8.count) bytes of it. The value is not shown, as it may be a secret"
      )
    }
  }
  return nil
}

/// The system ends the name of a variable at its first "=", and knows none of no name.
func refuseANameReadAsAnother(
  among variables: [(key: String, value: String)], before words: [String]
) throws(Refused) {
  for (name, value) in variables where name.isEmpty || name.bytesHold("=") {
    // who started this process may have given it such a one, and no start is refused for what its caller did not write
    if environmentOfThisProcess[name] == value { continue }
    let start =
      "cannot start \(Running.firstWords(of: words)): the name of a variable given in environment: is"
    if name.isEmpty {
      throw Refused(
        "\(start) empty, and the system would have read no variable of it: give the variable a name, or leave it out"
      )
    }
    let parts = name.parts(betweenBytesOf: "=")
    throw Refused(
      "\(start) \"\(name)\", which holds \"=\", at which the system ends a name: it would have read the variable "
        + "\"\(parts[0])\", its value beginning with \"\(parts.dropFirst().joined(separator: "="))=\": give a name "
        + "without \"=\", and as its value what is to stand behind that")
  }
}

/// Whoever reads the refusal sees nothing of a NUL itself.
private func withEachNULShown(_ text: String) -> String {
  text.parts(betweenBytesOf: "\0").joined(separator: #"\0"#)
}
