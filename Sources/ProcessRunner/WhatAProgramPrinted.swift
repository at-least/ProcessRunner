import Foundation

/// The system's number of why a file could not be opened or read.
struct FileNotRead: Error { let error: Int32 }

/// Why bytes that a file held at the program's end are not given.
enum BytesNotGiven: Error {
  case notRead(FileNotRead)
  /// The file has become shorter since, as by what the program left running, and holds so many now, or did a moment ago.
  case shorter(now: Int)

  /// Of a read that found the end of the file at `itsEnd`, before all that was asked for. `size` gives what the file holds now.
  init(atItsEnd itsEnd: Int, size: () throws(FileNotRead) -> Int) {
    // it may end before the part that was asked for
    do { self = .shorter(now: min(itsEnd, try size())) } catch { self = .notRead(error) }
  }
}

/// A file that the library has a program print into, to give what it holds. It is made and opened before the program is started,
/// and closed as nothing holds this any more. It is looked at and read by its descriptor alone: a program may remove the name of
/// its file, or have another file there, a pipe too, and print on.
final class PrintedFile: Sendable {
  let path: String
  /// Which of the two it holds, or both.
  let holds: [FileOfAStart.Use]
  /// The bytes that it may hold.
  let bound: Int
  private let descriptor: Int32

  init(making path: String, for holds: [FileOfAStart.Use], bound: Int) throws(FileNotRead) {
    // none is there: its folder was made for it
    var descriptor = unsafe open(path, O_RDONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o644)
    if (0...2).contains(descriptor) {
      // of a process that has closed its own input, output or errors: it would read this file as its input, or its prints would
      // fail for a file that it does not know of. A program that another thread starts before the move, with this process's own
      // output or errors (`.ofThisProcess`), has this file as that one on macOS, though this process has none to give: its prints
      // fail, as the file is open for reading alone. On Linux it is closed as that program begins. The right to start
      // (`RightToStart.whileNoOtherStarts`) would shut that out, and is not taken: a start has it for as long as a pipe among its
      // files has no other end, and a call that is refused with no wait, as each of the work's is after a signal, would wait here
      // for that one
      let own = descriptor
      descriptor = fcntl(own, F_DUPFD_CLOEXEC, 3)
      // from 3 up there is none to have where the limit of open files is 3 or less, and the system calls the 3 invalid for that
      let error = errno == EINVAL ? EMFILE : errno
      close(own)
      errno = error
    }
    guard descriptor >= 0 else { throw FileNotRead(error: errno) }
    self.descriptor = descriptor
    self.path = path
    self.holds = holds
    self.bound = bound
  }

  deinit { close(descriptor) }

  /// What it holds now. What the program started may print on after its end.
  func size() throws(FileNotRead) -> Int {
    var found = stat()
    guard unsafe fstat(descriptor, &found) == 0 else { throw FileNotRead(error: errno) }
    return Int(found.st_size)
  }

  /// The most that one read asks for. This process answers no signal, a SIGSTOP neither, until a read of a file is over: one of a whole
  /// output would hold it off for as long as the disk takes for all of that.
  private static let bytesOfARead = 65_536

  /// All of them, as a part would be taken for the whole.
  func bytes(_ places: Range<Int>) throws(BytesNotGiven) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: places.count)
    var count = 0
    while count < places.count {
      let read = bytes.withUnsafeMutableBytes {
        let rest = unsafe UnsafeMutableRawBufferPointer(rebasing: $0[count...])
        return unsafe pread(
          descriptor, rest.baseAddress, min(rest.count, Self.bytesOfARead),
          off_t(places.lowerBound + count))
      }
      if read < 0 {
        if errno == EINTR { continue }
        throw .notRead(FileNotRead(error: errno))
      }
      if read == 0 {
        throw BytesNotGiven(atItsEnd: places.lowerBound + count, size: size)
      }
      count += read
    }
    return bytes
  }

  /// The place behind the last byte before `place` that is no line end there: 0 where there is no other. A line end is each
  /// "\n" and each "\r\n", and nothing else: no "\r" alone, no form feed, no U+2028, which Swift takes for one too. Read
  /// backwards in parts, as nothing bounds how many there are.
  private func endOfItsText(before place: Int) throws(BytesNotGiven) -> Int {
    var end = place
    // whether what stands behind `end` is a "\n", whose "\r" is a part of it
    var isBeforeALineFeed = false
    while end > 0 {
      let start = max(0, end - Self.bytesOfARead)
      for byte in try bytes(start..<end).reversed() {
        guard byte == UInt8(ascii: "\n") || (byte == UInt8(ascii: "\r") && isBeforeALineFeed) else {
          return end
        }
        isBeforeALineFeed = byte == UInt8(ascii: "\n")
        end -= 1
      }
    }
    return 0
  }

  /// What it held at the program's end, which is `size`, without the line ends at its end. Read in parts, so that it is held once.
  /// For a reader (`isToShow`) each byte that is no UTF-8 is the three of U+FFFD, or a few of them together are. Else the read is
  /// over at the first such byte, which is given with the text of the parts before it, as nobody is given that text then.
  func text(upTo size: Int, isToShow: Bool) throws(BytesNotGiven) -> (
    text: String, firstOfNoUTF8: ByteOfNoUTF8?
  ) {
    // looked for in the file: to take them from the text would copy it
    let size = try endOfItsText(before: size)
    var text = ""
    text.reserveCapacity(size)
    var hasRoomForEachSign = false
    var start = 0
    while start < size {
      var part = try bytes(start..<min(start + Self.bytesOfARead, size))
      // what may be a character's first bytes alone is read again with the rest of it
      if start + part.count < size,
        let last = part.indices.suffix(3).last(where: { part[$0] >= 0xC0 }),
        last > 0
      {
        part.removeSubrange(last...)
      }
      if let valid = String(validating: part, as: UTF8.self) {
        text += valid
      } else if isToShow {
        if !hasRoomForEachSign {
          // at once: a text that grows by itself is copied each time, and there twice meanwhile. The system gives memory for what is
          // written of it alone
          text.reserveCapacity(text.utf8.count + 3 * (size - start))
          hasRoomForEachSign = true
        }
        text += String(decoding: part, as: UTF8.self)
      } else {
        // no bytes are known of which the two say otherwise. With no place the text so far would be given as the whole
        guard let place = placeOfNoUTF8(in: part) else {
          fatalError(
            "String(validating:as:) refuses \(part.count) bytes of \(path), from byte \(start) on, as no UTF-8, and placeOfNoUTF8(in:) "
              + "finds none among them that is not: the two are to agree, and nothing is given of what the program printed"
          )
        }
        return (text, ByteOfNoUTF8(byte: part[place], place: start + place))
      }
      start += part.count
    }
    return (text, nil)
  }

  /// `answer` says both to its callers in numbers.
  static let (linesShown, bytesShown) = (40, 16_384)

  /// The last lines of a program's output or errors, for a refusal to show: nil where that holds nothing but line ends. The
  /// end of the file is read alone, so that neither the refusal nor the memory it takes follows what the program printed, be it one
  /// line with no end. What is left out is said first: in bytes, and in lines where they are known, which is where all of it
  /// was read. Of a file that has become shorter than `size`, what it held at the program's end, it is what is there.
  func lastLines(of use: FileOfAStart.Use, upTo size: Int) throws(FileNotRead) -> String? {
    var size = size
    while true {
      do { return try lastLinesOfAll(of: use, upTo: size) } catch {
        switch error {
        case .notRead(let notRead): throw notRead
        // less each time
        case .shorter(let now): size = now
        }
      }
    }
  }

  private func lastLinesOfAll(of use: FileOfAStart.Use, upTo size: Int) throws(BytesNotGiven)
    -> String?
  {
    let end = try endOfItsText(before: size)
    if end == 0 { return nil }
    let startOfThoseRead = max(0, end - Self.bytesShown)
    let read = try bytes(startOfThoseRead..<end)
    // by bytes: a line may end by "\r\n", which is one character of Swift's and none of "\n", and to compare characters may take
    // the square of the number of marks behind a letter
    let lineFeeds = read.indices.filter { read[$0] == UInt8(ascii: "\n") }
    let shown =
      if lineFeeds.count >= Self.linesShown {
        read[(lineFeeds[lineFeeds.count - Self.linesShown] + 1)...]
      } else if startOfThoseRead > 0 {
        // from the first byte that begins a character, which is among the first four where the text is UTF-8
        read[(read.prefix(3).firstIndex { $0 & 0xC0 != 0x80 } ?? min(3, read.count))...]
      } else {
        read[...]
      }
    let left = startOfThoseRead + shown.startIndex
    let text = String(decoding: shown, as: UTF8.self)
    if left == 0 { return text }
    let itsLines =
      startOfThoseRead == 0
      ? "which are the first \(lineFeeds.count + 1 - Self.linesShown) of \(lineFeeds.count + 1) lines"
      : "whose lines were not counted"
    return
      "(the first \(left) of the \(size) bytes of its \(use.rawValue) are left out, \(itsLines))\n\(text)"
  }
}

/// A byte that is no part of a character in UTF-8, or that begins one whose other bytes do not follow.
struct ByteOfNoUTF8: Equatable {
  let byte: UInt8
  /// How many stand before it.
  let place: Int
}

private func placeOfNoUTF8(in bytes: [UInt8]) -> Int? {
  var parser = Unicode.UTF8.ForwardParser()
  var rest = bytes.makeIterator()
  var place = 0
  while true {
    switch parser.parseScalar(from: &rest) {
    case .valid(let character): place += character.count
    case .error: return place
    case .emptyInput: return nil
    }
  }
}
