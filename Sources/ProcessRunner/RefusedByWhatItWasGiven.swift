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
  let start = Running.firstWords(
    of: words.map { word in
      let part = PartOfAText(of: word)
      return part.isAll ? part.shown : "\(part.shown) (\(bytes(of: word)))"
    })
  throw Refused(
    "cannot start \(start): \(found.which) holds a NUL, a byte of 0, at which the system ends what it reads, and it would "
      + "have read \(found.read): split the text at its NULs, as where they divide the paths that find -print0 writes, or "
      + "give the \(found.whole) that was meant")
}

/// The first of them, what the system would have read of it, and what the whole is, in the words of the refusal.
private func whatHoldsANUL(
  among words: [String], steps: [StepOfAStart], variables: [(key: String, value: String)]
) -> (which: String, read: String, whole: String)? {
  for (index, word) in words.enumerated() {
    if let read = word.bytesBeforeANUL {
      let which = "word \(index + 1) of its words,"
      return index < Running.shownWords
        ? ("\(which) \(counted(word)),", counted(read), "word")
        : ("\(which) of \(bytes(of: word)),", "the first \(bytes(of: read)) of it", "word")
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
      return ("\(which), \(counted(path)),", counted(read), "path")
    }
  }
  for (name, value) in variables {
    if let read = name.bytesBeforeANUL {
      return (
        "the name of its variable, \(counted(name)),", "\(counted(read)), and none of its value",
        "name"
      )
    }
    if let read = value.bytesBeforeANUL {
      return (
        "the value of its variable \"\(PartOfAText(of: name).shown)\", of \(bytes(of: value)),",
        "the first \(bytes(of: read)) of it. The value is not shown, as it may be a secret", "value"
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

private func counted(_ text: String) -> String {
  "\"\(PartOfAText(of: text).shown)\" (\(bytes(of: text)))"
}

private func bytes(of text: String) -> String {
  text.utf8.count == 1 ? "1 byte" : "\(text.utf8.count) bytes"
}

/// What a refusal shows of a text that may be of any length, as a list of files that was not split at its NULs is.
private struct PartOfAText {
  /// Around the first NUL, or from the beginning where there is none. With "…" at each end where it was cut, and `\0` for each
  /// NUL, of which its reader would see nothing.
  let shown: String
  let isAll: Bool

  init(of text: String) {
    let bytes = text.utf8
    var start = bytes.startIndex
    if let nul = bytes.firstIndex(of: 0) {
      start = bytes.index(nul, offsetBy: -200, limitedBy: start) ?? start
    }
    var end = bytes.index(start, offsetBy: 400, limitedBy: bytes.endIndex) ?? bytes.endIndex
    // not in the midst of the bytes of one of Unicode's scalars, which would be shown as another
    while start > bytes.startIndex, UTF8.isContinuation(bytes[start]) {
      bytes.formIndex(after: &start)
    }
    while end < bytes.endIndex, UTF8.isContinuation(bytes[end]) { bytes.formIndex(before: &end) }
    let part = String(decoding: bytes[start..<end], as: UTF8.self)
      .parts(betweenBytesOf: "\0").joined(separator: #"\0"#)
    shown =
      (start == bytes.startIndex ? "" : "…") + part + (end == bytes.endIndex ? "" : "…")
    isAll = start == bytes.startIndex && end == bytes.endIndex
  }
}
