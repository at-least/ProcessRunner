/// How a path, a PATH, the name of a variable and a word of a shell's are looked at: by their bytes, as the system and a
/// shell read them. Swift's own `contains`, `hasPrefix`, `hasSuffix`, `split` and `replacing` go by characters, and one of
/// those is a mark with a combining one behind it, which they take for another than the mark: in "bin/\u{301}tool" they
/// find no "/". A `mark` is of ASCII, whose byte stands in UTF-8 for nothing else.
extension String {
  func bytesHold(_ mark: Unicode.Scalar) -> Bool { utf8.contains(UInt8(ascii: mark)) }

  func bytesBegin(with start: String) -> Bool { utf8.starts(with: start.utf8) }

  func bytesEnd(with end: String) -> Bool { utf8.suffix(end.utf8.count).elementsEqual(end.utf8) }

  /// An empty one too, as before a mark that it begins with.
  func parts(betweenBytesOf mark: Unicode.Scalar) -> [String] {
    utf8.split(separator: UInt8(ascii: mark), omittingEmptySubsequences: false)
      .map { String(decoding: $0, as: UTF8.self) }
  }

  /// What the system reads of it, whose strings end at the first NUL, a byte of 0. Nil where it holds none.
  var bytesBeforeANUL: String? {
    utf8.firstIndex(of: 0).map { String(decoding: utf8[..<$0], as: UTF8.self) }
  }
}
