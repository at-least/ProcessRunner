import Foundation

// What a start is refused for before any file is opened, as the system would do another thing than was asked, or lose what
// a file holds, and say nothing of it.

/// The system opens the input first, then empties the same file for the output, and the program finds nothing to read. Where a
/// path that names a descriptor empties nothing, as on macOS, and the input is given by such a path, the program has that
/// descriptor's own rights to the file: by the same descriptor as its output it would write into what it still reads.
func refuseAnOutputThatIsTheInput(
  _ input: String, before words: [String], in folder: String?, steps: [StepOfAStart]
) throws(Refused) {
  guard isRegularFile(input) else { return }
  let descriptorOfTheInput = input.descriptorItNames
  #if os(Linux)
    // the system refuses that input itself, which the start opens first, and empties nothing: the program has no descriptor from
    // 3 up by then, and 0 is closed just before it is opened. Of this process's own it has 1 and 2 still, and reads by them
    if let descriptorOfTheInput, ![1, 2].contains(descriptorOfTheInput) { return }
  #endif
  let files = filesAsTheProgramHasThem(steps)
  let written = files.filter { file, path in
    let isByThatDescriptor =
      file.use != .input && descriptorOfTheInput != nil
      && path.descriptorItNames == descriptorOfTheInput
    return (file.isEmptied || isByThatDescriptor) && isOneFile(path, input)
  }.map(\.file)
  if written.isEmpty { return }
  let its = written.map {
    "its \($0.use.rawValue)\($0.path.bytesAre(input) ? "" : " (\($0.path))")"
  }
  // the name of a descriptor is a link of the system's, and no file is to be put in the place of that
  let place =
    switch input.descriptorItNames {
    case nil: input
    case let own?:
      files.first { $0.file.use == .output && $0.file.path.descriptorItNames == nil }?.path
        ?? "the file which this process has as its \(own == 0 ? "standard input" : "descriptor \(own)")"
    }
  // what a program had printed as it failed is not to stand in the place of what it reads, nor are its errors
  let onceDone = "in the place of \(place) once the program has ended with exit status 0"
  let mend =
    switch written.map(\.use) {
    case [.output]: "give another file in output:, and put that \(onceDone)"
    case [.errors]: "give another file in errors:"
    default:
      "give another file in output: and one of its own in errors:, and put that of output: alone \(onceDone)"
    }
  let whatFollows =
    written.contains(where: \.isEmptied)
    ? "which the system empties before the program reads it"
    : "which the program would write into while it reads it, where this process has it open for writing too"
  throw Refused(
    "cannot start \(Running.firstWords(of: words))\(folder.map { " in \($0)" } ?? ""): its input and "
      + "\(its.joined(separator: " and ")) are one file, \(input), \(whatFollows): \(mend)")
}

/// The system ends each word, path and variable at a NUL, and would take what stands before it for the whole. It ends the
/// name of a variable at its first "=" too, and knows none of no name. `variables` are those that the caller wrote.
func refuseWhatTheSystemReadsAsAnother(
  words: [String], steps: [StepOfAStart], variables: [(name: String, value: String)]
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
    // who started this process may have given it one of no name, which `.only` hands on as Foundation gives it, and no start is
    // refused for what its caller did not write
    let isOfThisProcess =
      name.isEmpty
      && variablesOfThisProcess().contains { own in
        own.name?.isEmpty == true && own.value?.bytesAre(value) == true
      }
    if name.isEmpty || name.bytesHold("="), !isOfThisProcess {
      throw refusalOfAName(name, givenWith: value, before: words)
    }
    if let read = name.bytesBeforeANUL {
      throw refusalOfANUL(
        in: "the name of its variable, \(counted(name)),",
        read: read.isEmpty ? "no variable of it" : "\(counted(read)), and none of its value",
        whole: "name", before: words)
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

private func refusalOfANUL(
  in which: String, read: String, whole: String, before words: [String]
) -> Refused {
  let start = Running.firstWords(
    of: words.map { word in
      let part = PartOfAText(of: word)
      return part.isAll ? part.shown : "\(part.shown) (\(bytes(of: word)))"
    })
  return Refused(
    "cannot start \(start): \(which) holds a NUL, a byte of 0, at which the system ends what it reads, and it would have "
      + "read \(read): split the text at its NULs, as where they divide the paths that find -print0 writes, or give the "
      + "\(whole) that was meant")
}

/// Of a name that is empty or holds a "=". Such a one is a whole NAME=value, or a line split at a later "=", which left the end
/// of the value beside the name: neither part of the value is shown, as it may be a secret, and the mend loses none.
private func refusalOfAName(_ name: String, givenWith value: String, before words: [String])
  -> Refused
{
  let start =
    "cannot start \(Running.firstWords(of: words)): the name of a variable given in environment:"
  let giveItAName = "give the variable a name, or leave it out"
  guard let equals = name.utf8.firstIndex(of: UInt8(ascii: "=")) else {
    return Refused(
      "\(start) is empty, and the system would have read no variable of it: \(giveItAName)")
  }
  let upToIt = String(decoding: name.utf8[..<equals], as: UTF8.self)
  let behindIt = String(decoding: name.utf8[equals...].dropFirst(), as: UTF8.self)
  let mend =
    upToIt.isEmpty
    ? giveItAName
    : "give \"\(PartOfAText(of: upToIt).shown)\" as the name. Where a line was split at a later \"=\", split it at its first: the "
      + "value is then what stands behind the first \"=\", one more \"=\" and the value given beside the name. Where a whole "
      + "NAME=value was given as the name, and the value beside it is no part of that, the value is what stands behind the "
      + "first \"=\""
  return Refused(
    "\(start) holds \"=\", at which the system ends a name: up to its first \"=\" it is \(counted(upToIt)), with "
      + "\(bytes(of: behindIt)) behind that, and it was given with a value of \(bytes(of: value)). What stands behind the \"=\" "
      + "and that value are not shown, as they may be secrets: \(mend)")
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
