import Foundation

/// A file that the library has a program print into, to give what it holds.
struct PrintedFile {
  let path: String
  /// Which of the two it holds, or both.
  let holds: [FileOfAStart.Use]
  /// The bytes that it may hold.
  let bound: Int

  /// By its name alone, as this is asked again and again while the program runs. 0 where it is not there or cannot be asked for,
  /// which the read of it says.
  var size: Int { fileStatus(path).map { Int($0.st_size) } ?? 0 }
}

/// The system's number of why a file could not be read.
struct FileNotRead: Error { let error: Int32 }

/// A file that a program printed into, of any size: it is read in parts, by their places.
struct FileToRead: ~Copyable {
  private let descriptor: Int32
  /// As it was opened. What the program started may print on after its end, and none of that is asked for.
  let size: Int

  init(_ path: String) throws(FileNotRead) {
    let descriptor = unsafe open(path, O_RDONLY | O_CLOEXEC)
    guard descriptor >= 0 else { throw FileNotRead(error: errno) }
    var found = stat()
    guard unsafe fstat(descriptor, &found) == 0 else {
      let error = errno
      close(descriptor)
      throw FileNotRead(error: error)
    }
    self.descriptor = descriptor
    size = Int(found.st_size)
  }

  deinit { close(descriptor) }

  /// Fewer where the file has become shorter since.
  func bytes(_ places: Range<Int>) throws(FileNotRead) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: places.count)
    var count = 0
    while count < places.count {
      let read = bytes.withUnsafeMutableBytes {
        let rest = unsafe UnsafeMutableRawBufferPointer(rebasing: $0[count...])
        return unsafe pread(
          descriptor, rest.baseAddress, rest.count, off_t(places.lowerBound + count))
      }
      if read < 0 {
        if errno == EINTR { continue }
        throw FileNotRead(error: errno)
      }
      if read == 0 { break }
      count += read
    }
    bytes.removeLast(places.count - count)
    return bytes
  }

  /// The place behind the last byte that is no line end at the end of the file: 0 where it holds no other. Read backwards in
  /// parts, as nothing bounds how many there are.
  func endOfItsText() throws(FileNotRead) -> Int {
    var end = size
    // whether what stands behind `end` is a "\n", whose "\r" is a part of it
    var isBeforeALineFeed = false
    while end > 0 {
      let start = max(0, end - 65_536)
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
}

/// What a program printed into a file, as far as `size`, with U+FFFD for what is no UTF-8. Read in parts, so that it is held once.
func text(ofFile path: String, upTo size: Int) throws(FileNotRead) -> String {
  let file = try FileToRead(path)
  var text = ""
  text.reserveCapacity(min(size, file.size))
  var start = 0
  while start < size {
    var part = try file.bytes(start..<min(start + 65_536, size))
    if part.isEmpty { break }
    // what may be a character's first bytes alone is read again with the rest of it
    if start + part.count < size,
      let last = part.indices.suffix(3).last(where: { part[$0] >= 0xC0 }),
      last > 0
    {
      part.removeSubrange(last...)
    }
    text += String(decoding: part, as: UTF8.self)
    start += part.count
  }
  return text
}

/// The last lines of a program's output or errors, for a refusal to show: nil where that holds nothing but line ends. The
/// end of the file is read alone, so that neither the refusal nor the memory it takes follows what the program printed, be it one
/// line with no end. What is left out is said first: in bytes, and in lines where they are known, which is where all of it was read.
func lastLines(of use: FileOfAStart.Use, inFile path: String) throws(FileNotRead) -> String? {
  let (linesShown, bytesShown) = (40, 16_384)
  let file = try FileToRead(path)
  let end = try file.endOfItsText()
  if end == 0 { return nil }
  let startOfThoseRead = max(0, end - bytesShown)
  let read = try file.bytes(startOfThoseRead..<end)
  // by bytes: a line may end by "\r\n", which is one character of Swift's and none of "\n", and to compare characters may take
  // the square of the number of marks behind a letter
  let lineFeeds = read.indices.filter { read[$0] == UInt8(ascii: "\n") }
  let shown =
    if lineFeeds.count >= linesShown {
      read[(lineFeeds[lineFeeds.count - linesShown] + 1)...]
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
    ? "which are the first \(lineFeeds.count + 1 - linesShown) of \(lineFeeds.count + 1) lines"
    : "whose lines were not counted"
  return
    "(the first \(left) of the \(file.size) bytes of its \(use.rawValue) are left out, \(itsLines))\n\(text)"
}
