import ProcessRunner

/// The programs that a refusal names to look at something. Those that change or end something (chmod, kill, mkdir, mknod, mount, rm)
/// are none of them: `commandsToLook(in:)` gives no such command, so that no test runs one by it. A program that a refusal names
/// for a look from now on is added here: without that no test runs its command.
private let programsThatLook = [
  "bash", "cat", "df", "file", "fuser", "head", "ls", "lsattr", "lsof", "man", "ps",
  "stat",
  "ulimit",
]

/// The commands to look at something that a refusal's text gives, in its order, each as whoever reads it would copy it: the
/// prose around it holds no flag, number, path, quoted word or list of columns, which is what a command goes on by.
public func commandsToLook(in text: String) -> [String] {
  // a path that needs no quotes, and no comma or stop of the sentence that follows it
  let path = #"/(?:[-A-Za-z0-9_/.:,@%=+]*[-A-Za-z0-9_/@%=+])?"#
  let quotedWord = #"'[^']*'(?:\\''[^']*')*"#
  let columns = #"-e?o [a-z]+=?(?:,[a-z]+)*"#
  let word = "(?: (?:\(columns)|-[A-Za-z]+|%T|[0-9]+(?: execve)?|\(quotedWord)|\(path)))"
  let command =
    #"\b(?:"# + programsThatLook.joined(separator: "|") + ")\(word)+(?: \\| [a-z]+\(word)*)*"
  do {
    return text.matches(of: try Regex(command, as: Substring.self)).map { String($0.output) }
  } catch { fatalError("\(command) is no regular expression: \(error)") }
}

/// The first program of the command that this machine lacks, of which its shell knows nothing. The pages of the system's calls are
/// a package of their own on Linux, and are looked for as a program is.
private func whatIsMissing(for command: String) throws -> String? {
  let programs = command.replacing(/'[^']*'/, with: "").split(separator: "|").compactMap {
    $0.split(separator: " ").first
  }
  for program in programs
  where try attempt(["sh", "-c", #"command -v "$1""#, "sh", String(program)]).end != .exited(0) {
    return "\(program)"
  }
  if programs.contains("man"), try attempt(["man", "-w", "2", "intro"]).end != .exited(0) {
    return "manual of the system's calls (manpages-dev in Debian)"
  }
  return nil
}

/// What came of the commands to look at something that a text gives, each run by `sh -c` as the text has it.
public struct LookByCommands {
  /// Of each that ended with another exit status than 0, or did not show what it is given for, with what it printed; and of a
  /// text that gives more or fewer of them than are to show something.
  public private(set) var wrong: [String] = []
  /// Of each that this machine lacks a program for, with its name.
  public private(set) var notRun: [String] = []

  /// `shown` has, for each command in the order of the text, the words that what it prints is to hold. Capitals count as
  /// others: the head of a page of the manual is in them on one system and not on another.
  public init(of text: String, toShow shown: [[String]]) throws {
    let commands = commandsToLook(in: text)
    guard commands.count == shown.count else {
      wrong = ["\(shown.count) commands were to be given, and these are: \(commands), by \(text)"]
      return
    }
    for (command, words) in zip(commands, shown) {
      if let missing = try whatIsMissing(for: command) {
        notRun.append("this machine has no \(missing), so \(command) was not run")
        continue
      }
      // fuser prints the most of what it shows as errors
      let (end, log) = try attemptInOneLog(["sh", "-c", command])
      let notShown = words.filter { !log.lowercased().contains($0.lowercased()) }
      if end != .exited(0) || !notShown.isEmpty {
        wrong.append(
          "\(command) ended with \(end) and did not show \(notShown), but printed: \(log)")
      }
    }
  }
}
