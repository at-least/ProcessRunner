import Foundation

/// What the system does in the program's place before it runs it, one after another: the first that fails ends the start
/// with its error. The start and the look for the cause of a refused one are both made of these.
enum StepOfAStart {
  case opens(FileOfAStart)
  case enters(folder: String)

  /// In the order in which the start does them.
  static func all(
    input: String, output: OutputDestination, errors: OutputDestination, folder: String?
  ) -> [Self] {
    let written = [(FileOfAStart.Use.output, output), (.errors, errors)].compactMap {
      use, destination in
      if case .file(let path) = destination { FileOfAStart(use: use, path: path) } else { nil }
    }
    return ([FileOfAStart(use: .input, path: input)] + written).map { .opens($0) }
      + (folder.map { [.enters(folder: $0)] } ?? [])
  }
}

extension StepOfAStart {
  /// After a refused start: whether it is of a file that the start was to empty and that holds something. A file that may be
  /// opened and not be emptied, as one that may only be appended to, is refused with EPERM. So are a few programs, as one
  /// with capabilities that a container does not give, but the start has emptied the file by then. One that may only be
  /// appended to and is empty is not told from an emptied one.
  fileprivate var isOfAFileNotEmptied: Bool {
    guard case .opens(let file) = self, file.use != .input, let status = fileStatus(file.path)
    else {
      return false
    }
    return status.st_mode & S_IFMT == S_IFREG && status.st_size > 0
  }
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

  /// One written to is emptied first, as what an earlier program left there would be read as this one's; and appended to,
  /// so a program's output and its errors can share a file.
  var flags: Int32 { use == .input ? O_RDONLY : O_WRONLY | O_CREAT | O_TRUNC | O_APPEND }

  /// For the look for the cause of a refused start, which gives no program the file. It empties none: the start has done so,
  /// and what the file holds by now another program has written since. And it waits for no pipe with a name, as who had its
  /// other end may be gone by now.
  var flagsOfALook: Int32 { flags & ~O_TRUNC | O_NONBLOCK | O_NOCTTY }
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

/// Which step a start was refused for, or nil where it was none, by starts of a program that cannot be: each does one
/// step more than the one before, and the first that is refused as the start was names the step.
///
/// The files are opened together, as the program has them, and by a process of the system's own: were it this one, it
/// would lose its locks (fcntl, lockf) of each file as it closes it.
func stepRefused(with error: Int32, of steps: [StepOfAStart]) -> StepOfAStart? {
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
  for step in steps {
    switch errorOfAStart(doing: done + [step]) {
    case error: return step
    case errorOfThePath:
      if error == EPERM, step.isOfAFileNotEmptied { return step }
      done.append(step)
    // one that fails otherwise by now, as a pipe that nobody reads any more, would hide those after it
    default: break
    }
  }
  return nil
}
