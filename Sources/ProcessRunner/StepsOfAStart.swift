import Foundation

/// What the system does in the program's place before it runs it, one after another: the first that fails ends the start
/// with its error. The start and the look for the cause of a refused one are both made of these.
enum StepOfAStart {
  case opens(FileOfAStart)
  case enters(folder: String)

  /// In the order in which the start does them. `scratch` is the folder that holds the files that this library made for the start.
  static func all(
    input: String, output: OutputDestination, errors: OutputDestination, folder: String?,
    scratch: String? = nil
  ) -> [Self] {
    let written = [(FileOfAStart.Use.output, output), (.errors, errors)].compactMap {
      use, destination -> FileOfAStart? in
      guard case .file(let path) = destination else { return nil }
      let isOfThisLibrary = scratch.map { path.bytesBegin(with: "\($0)/") } ?? false
      return FileOfAStart(use: use, path: path, isOfThisLibrary: isOfThisLibrary)
    }
    return ([FileOfAStart(use: .input, path: input, isOfThisLibrary: false)] + written).map {
      .opens($0)
    }
      + (folder.map { [.enters(folder: $0)] } ?? [])
  }
}

/// The files that the steps open, each with the path by which this process finds the one that the program has. A path that names
/// a descriptor, as /dev/stdin does, is opened in the program, which has there by then what the start opened before.
func filesAsTheProgramHasThem(_ steps: [StepOfAStart]) -> [(file: FileOfAStart, path: String)] {
  var opened: [Int32: String] = [:]
  return steps.compactMap { step in
    guard case .opens(let file) = step else { return nil }
    let path = file.path.descriptorItNames.flatMap { opened[$0] } ?? file.path
    opened[file.use.descriptor] = path
    return (file, path)
  }
}

/// Those that the start comes to. It opens none behind one that names a descriptor which is closed by then: the system refuses
/// that one itself.
func filesThatTheStartOpens(_ steps: [StepOfAStart]) -> [(file: FileOfAStart, path: String)] {
  Array(filesAsTheProgramHasThem(steps).prefix { !$0.file.namesAClosedDescriptor })
}

/// A file that a program is given as it is started.
struct FileOfAStart {
  /// Each named as the argument of the start is.
  enum Use: String {
    case input, output, errors

    var descriptor: Int32 {
      switch self {
      case .input: 0
      case .output: 1
      case .errors: 2
      }
    }
  }

  let use: Use
  let path: String
  /// Made by this library before the start, which reads what the program prints there by the descriptor that it has of it.
  let isOfThisLibrary: Bool

  /// One written to is emptied first, as what an earlier program left there would be read as this one's; and appended to,
  /// so a program's output and its errors can share a file. One of this library's is not made where it is gone: the program
  /// would print into another than the one that is read.
  var flags: Int32 {
    if use == .input { return O_RDONLY }
    return O_WRONLY | O_TRUNC | O_APPEND | (isOfThisLibrary ? 0 : O_CREAT)
  }

  /// Whether a start empties it, as `flags` ask. macOS does not by a path that names a descriptor: it opens that descriptor
  /// again, and leaves what its file holds.
  var isEmptied: Bool {
    #if canImport(Darwin)
      use != .input && path.descriptorItNames == nil
    #else
      use != .input
    #endif
  }

  /// Whether its path names a descriptor that is closed in the program as the file is opened: any from 3 up is closed before the
  /// first, and the one that the file is to be just before it. Of 0, 1 and 2 the program has those of this process, or what the
  /// start opened in their place before. False on macOS, which opens the descriptor again before it closes it.
  var namesAClosedDescriptor: Bool {
    #if canImport(Darwin)
      false
    #else
      path.descriptorItNames.map { $0 == use.descriptor || $0 > 2 } ?? false
    #endif
  }

  /// For the look for the cause of a refused start, which gives no program the file. It empties none, as another program may
  /// have written there since the start emptied it. And it waits for no pipe with a name, as who had its other end may be
  /// gone by now.
  var flagsOfALook: Int32 { flags & ~O_TRUNC | O_NONBLOCK | O_NOCTTY }

  /// After a refused start, of a regular file that is written to: whether it holds something though the start was to empty it. A
  /// path that names a descriptor is of another file in the program than in this process, which finds nothing out about that one.
  fileprivate var holdsSomethingThoughItWasToBeEmptied: Bool {
    path.descriptorItNames == nil && (fileStatus(path)?.st_size ?? 0) > 0
  }
}

#if canImport(Darwin)
  typealias FileActions = posix_spawn_file_actions_t?
#else
  typealias FileActions = posix_spawn_file_actions_t
#endif

/// For `prepare` to fill. macOS takes nil for none, which a variable of the type gets by itself only where that is written
/// with its question mark.
func emptyFileActions() -> FileActions {
  #if canImport(Darwin)
    nil
  #else
    unsafe FileActions()
  #endif
}

/// Has a start do the steps, each file opened with its `flags`. Gives the system's number of its first error, or 0. The
/// caller destroys the actions, also after an error.
func prepare(
  _ actions: inout FileActions, toDo steps: [StepOfAStart],
  openingWith flags: KeyPath<FileOfAStart, Int32> = \.flags
) -> Int32 {
  var results = unsafe [posix_spawn_file_actions_init(&actions)]
  // a descriptor this process opened without close-on-exec (a lock, a library's file) is not the program's: on macOS by
  // the flag of the start's attributes, which closes every one the actions do not open or name
  #if !canImport(Darwin)
    unsafe results.append(posix_spawn_file_actions_addclosefrom_np(&actions, 3))
  #endif
  for step in steps {
    switch step {
    case .opens(let file):
      unsafe results.append(
        posix_spawn_file_actions_addopen(
          &actions, file.use.descriptor, file.path, file[keyPath: flags], 0o644))
    case .enters(let folder):
      #if canImport(Darwin)
        if #available(macOS 26.0, *) {
          unsafe results.append(posix_spawn_file_actions_addchdir(&actions, folder))
        } else {
          unsafe results.append(posix_spawn_file_actions_addchdir_np(&actions, folder))
        }
      #else
        unsafe results.append(posix_spawn_file_actions_addchdir_np(&actions, folder))
      #endif
    }
  }
  return results.first { $0 != 0 } ?? 0
}

/// What a look finds after a refused start.
enum CauseOfARefusedStart {
  case step(StepOfAStart)
  /// The file may be opened, and holds something though the start was to empty it. Either it may not be emptied, or the
  /// system refused the program, and something has written to the file since the start emptied it: both are refused with
  /// EPERM, and look the same afterwards. It is the first such file: one behind it that may not be emptied is not told of where
  /// something has written to this one since. A file that may not be emptied and holds nothing is not seen.
  case emptyingItOrTheProgram(FileOfAStart)
  /// No step was refused as the start was, so that it is most likely the program or what the system runs it by. With EPERM the
  /// look may have stopped before a file that is not there, and says nothing of that one then, nor of whether the file before
  /// it may be emptied.
  case theProgram
}

/// Which of them a start was refused for, by starts of a program that cannot be: each does one step more than the one before,
/// and the first that is refused as the start was names the step.
///
/// The files are opened together, as the program has them, and by a process of the system's own: were it this one, it
/// would lose its locks (fcntl, lockf) of each file as it closes it.
func causeOfAStartRefused(with error: Int32, of steps: [StepOfAStart]) -> CauseOfARefusedStart {
  // what such a start is refused with once all its steps are done, which has to be another error than the one looked for
  let tooLong = "/" + String(repeating: "a", count: Int(PATH_MAX))
  let (program, errorOfThePath) = error == ENAMETOOLONG ? ("", ENOENT) : (tooLong, ENAMETOOLONG)
  func errorOfAStart(doing steps: [StepOfAStart]) -> Int32 {
    var actions = unsafe emptyFileActions()
    let failed = unsafe prepare(&actions, toDo: steps, openingWith: \.flagsOfALook)
    defer { unsafe posix_spawn_file_actions_destroy(&actions) }
    if failed != 0 { return failed }
    let name = unsafe strdup(program)
    defer { unsafe free(name) }
    var started = pid_t()
    return unsafe posix_spawn(&started, program, &actions, nil, [name, nil], [nil])
  }
  var done: [StepOfAStart] = []
  var notEmptied: FileOfAStart?
  // whether a regular file that is written to was opened, at which the start may have been refused, as at one that may not be
  // emptied: the look empties none, and so is not refused there. A device, as /dev/null or a terminal, has nothing to empty
  var mayHaveStopped = false
  for step in steps {
    // the start may not have come to this one, and the look would make it
    if mayHaveStopped, case .opens(let file) = step, fileStatus(file.path) == nil { break }
    switch errorOfAStart(doing: done + [step]) {
    case error: return .step(step)
    case errorOfThePath:
      done.append(step)
      if error == EPERM, case .opens(let file) = step, file.isEmptied, isRegularFile(file.path) {
        mayHaveStopped = true
        if notEmptied == nil, file.holdsSomethingThoughItWasToBeEmptied { notEmptied = file }
      }
    // one that fails otherwise by now, as a pipe that nobody reads any more, would hide those after it
    default: break
    }
  }
  return notEmptied.map { .emptyingItOrTheProgram($0) } ?? .theProgram
}
