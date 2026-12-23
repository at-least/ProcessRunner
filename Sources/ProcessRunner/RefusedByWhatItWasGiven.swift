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
  let its = written.map {
    "its \($0.use.rawValue)\($0.path.bytesAre(input) ? "" : " (\($0.path))")"
  }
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

/// The system ends each word, path and variable at a NUL, and would take what stands before it for the whole. It ends the
/// name of a variable at its first "=" too, and knows none of no name.
func refuseWhatTheSystemReadsAsAnother(
  words: [String], steps: [StepOfAStart], variables: [(key: String, value: String)]
) throws(Refused) {
  for (index, word) in words.enumerated() {
    if let read = word.bytesBeforeANUL {
      let which = "word \(index + 1) of its words,"
      throw index < Running.shownWords
        ? refusalOfANUL(
          in: "\(which) \(counted(word)),", read: counted(read), whole: "word", before: words)
        : refusalOfANUL(
          in: "\(which) of \(bytes(of: word)),", read: "\(beginning(read)) of it",
          whole: "word",
          before: words)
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
      throw refusalOfANUL(
        in: "\(which), \(counted(path)),", read: counted(read), whole: "path", before: words)
    }
  }
  for (name, value) in variables {
    let its = NameOfAVariable(name)
    if let read = name.bytesBeforeANUL { throw its.refusalOfItsNUL(read: read, before: words) }
    // who started this process may have given it one of no name, and no start is refused for what its caller did not write
    if name.isEmpty || its.behindTheEquals != nil, environmentOfThisProcess[name] != value {
      throw its.refusalOfItsEquals(before: words)
    }
    if let read = value.bytesBeforeANUL {
      throw refusalOfANUL(
        in: "the value of its variable \"\(PartOfAText(of: name).shown)\", of \(bytes(of: value)),",
        read: "\(beginning(read)) of it. The value is not shown, as it may be a secret",
        whole: "value",
        before: words)
    }
  }
}

/// `mend` is one of its own where the split is not all there is to do.
private func refusalOfANUL(
  in which: String, read: String, whole: String, before words: [String], mend: String? = nil
) -> Refused {
  let start = Running.firstWords(
    of: words.map { word in
      let part = PartOfAText(of: word)
      return part.isAll ? part.shown : "\(part.shown) (\(bytes(of: word)))"
    })
  let split =
    "split the text at its NULs, as where they divide the paths that find -print0 writes, or give the \(whole) that was meant"
  return Refused(
    "cannot start \(start): \(which) holds a NUL, a byte of 0, at which the system ends what it reads, and it would have "
      + "read \(read): \(mend ?? split)")
}

/// The name that a variable is given by. What stands behind a "=" in it is counted in a refusal and not shown: such a name is
/// most often a whole NAME=value, whose value may be a secret.
private struct NameOfAVariable {
  let whole: String
  let upToTheEquals: String
  /// Nil where the name holds no "=".
  let behindTheEquals: String?

  init(_ name: String) {
    let parts = name.parts(betweenBytesOf: "=")
    whole = name
    upToTheEquals = parts[0]
    behindTheEquals = parts.count > 1 ? parts.dropFirst().joined(separator: "=") : nil
  }

  private static let mendOfNone = "give the variable a name, or leave it out"

  private func notShown(_ behind: String) -> String {
    "\(bytes(of: behind)), not shown, as \(behind.utf8.count == 1 ? "it" : "they") may be a secret"
  }

  private var mendOfTheEquals: String {
    "give \"\(PartOfAText(of: upToTheEquals).shown)\" as the name, and what stands behind the \"=\" as its value"
  }

  func refusalOfItsEquals(before words: [String]) -> Refused {
    let start =
      "cannot start \(Running.firstWords(of: words)): the name of a variable given in environment:"
    let endsIt = "\"=\", at which the system ends a name"
    guard let behind = behindTheEquals else {
      return Refused(
        "\(start) is empty, and the system would have read no variable of it: \(Self.mendOfNone)")
    }
    if upToTheEquals.isEmpty {
      let more = behind.isEmpty ? "" : ". Behind that \"=\" stands more (\(notShown(behind)))"
      return Refused(
        "\(start) begins with \(endsIt), and it would have read no variable of it\(more): \(Self.mendOfNone)"
      )
    }
    let shown = PartOfAText(of: upToTheEquals).shown
    let read = "it would have read the variable \"\(shown)\", its value beginning with"
    if behind.isEmpty {
      return Refused(
        "\(start) holds \(endsIt): \(read) \"=\": give \"\(shown)\" as the name")
    }
    return Refused(
      "\(start) holds \(endsIt): \(read) what stands behind that \"=\" (\(notShown(behind))): \(mendOfTheEquals)"
    )
  }

  /// `read` is what stands before the NUL.
  func refusalOfItsNUL(read: String, before words: [String]) -> Refused {
    let noneOfItsValue =
      read.isEmpty ? "no variable of it" : "\(counted(read)), and none of its value"
    guard let behind = behindTheEquals else {
      return refusalOfANUL(
        in: "the name of its variable, \(counted(whole)),", read: noneOfItsValue, whole: "name",
        before: words)
    }
    let itIs = upToTheEquals.isEmpty ? "has nothing before" : "is \(counted(upToTheEquals)) up to"
    let goesOn =
      behind.isEmpty
      ? ", with nothing behind that" : " and goes on behind that (\(notShown(behind)))"
    let which = "the name of its variable, which \(itIs) its first \"=\"\(goesOn),"
    if upToTheEquals.isEmpty {
      return refusalOfANUL(
        in: which, read: "no variable of it", whole: "name", before: words, mend: Self.mendOfNone)
    }
    // the NUL stands before the "=", which the system does not come to
    guard let value = behind.bytesBeforeANUL, upToTheEquals.bytesBeforeANUL == nil else {
      return refusalOfANUL(in: which, read: noneOfItsValue, whole: "name", before: words)
    }
    let itsValue =
      value.isEmpty
      ? "an empty value" : "\(beginning(value)) behind that \"=\" as its value"
    return refusalOfANUL(
      in: which, read: "the variable \(counted(upToTheEquals)), with \(itsValue)",
      whole: "name", before: words,
      mend: "\(mendOfTheEquals), and that split at its NULs or as it was meant")
  }
}

private func counted(_ text: String) -> String {
  "\"\(PartOfAText(of: text).shown)\" (\(bytes(of: text)))"
}

private func bytes(of text: String) -> String {
  text.utf8.count == 1 ? "1 byte" : "\(text.utf8.count) bytes"
}

/// What the system would have read of a text that is not shown.
private func beginning(_ read: String) -> String {
  switch read.utf8.count {
  case 0: "nothing"
  case 1: "the first byte"
  default: "the first \(bytes(of: read))"
  }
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
