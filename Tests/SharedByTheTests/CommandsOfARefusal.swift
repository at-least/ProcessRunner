import Foundation
import ProcessRunner

// The commands to look at something that the library's texts give, each in the one form that they give it. A command that changes or ends
// something (chmod, kill, mkdir, mknod, mount, rm) has none here, so that no test runs one, and neither has a flag by which a program that
// looks does more than that, as the -k of fuser. Nor have dmesg and journalctl, which the texts give for root alone. A text that gives a
// new one has its form added here.

/// A word in the quotes that a shell needs, with each quote that is a part of it as '\''.
private let quotedWord = #"'[^']*'(?:\\''[^']*')*"#

/// A file or folder, in the quotes that a shell needs or with none, and then with no comma or stop of the sentence that follows.
private let path =
  #"(?:\#(quotedWord)|/(?:[-A-Za-z0-9_/.:,@%=+]*[-A-Za-z0-9_/@%=+])?)"#

private let looks = [
  "cat /proc/self/stat",
  "cat /proc/sys/fs/file-nr",
  "df -[hi] \(path)",
  "file \(path)",
  "fuser -v \(path)",
  "grep oom_kill /proc/vmstat",
  "head -n 1 \(path)",
  "ls -(?:l|ld|lO) \(path)(?: \(path))*",
  "ls -t ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports",
  "lsattr \(path)",
  "lsof \(path)",
  "man 2 execve",
  "ps (?:-eo|-e -o|-o) [a-z]+=?(?:,[a-z]+)*(?: -p [0-9]+)?",
  "stat -f -c %T /proc",
  "sysctl kern.num_files kern.maxfiles",
  "ulimit -[nu]",
]

/// What the texts have one of them give its output to.
private let looksThroughAPipe = [
  #"awk '\$1 == [0-9]+(?: \|\| \$1 == [0-9]+)*'"#,
  "LC_ALL=C cat -v",
  "sort(?: -n)?",
  "tail",
  "uniq -c",
]

/// The commands to look at something that a refusal's text gives, in its order, each as whoever reads it would copy it. Refuses a
/// text that has one of these programs, or a shell, do another thing than a form above says, that gives what one prints to another
/// program, or that has more of a command directly behind one, as a path, a `;` or a `$(`: nothing of it is run, nor left out with
/// nothing said.
public func commandsToLook(in text: String) throws -> [String] {
  func either(_ forms: [String]) -> String { "(?:\(forms.joined(separator: "|")))" }
  let command = #"\b\#(either(looks))(?: \| \#(either(looksThroughAPipe)))*(?![-\w])"#
  let programs = Set((looks + looksThroughAPipe).map { program(of: $0).prefix { $0.isLetter } })
  // a pipe, what follows a command whose form ends before it, and one of the programs or a shell with a flag
  let another =
    #" ?[|<>&]|^ (?:-|\#(path))|^ ?(?:[;`]|\$\()|\b(?:[a-z]*sh|\#(programs.sorted().joined(separator: "|"))) -"#
  let (commands, others): (Regex<Substring>, Regex<Substring>)
  do {
    commands = try Regex(command, as: Substring.self)
    others = try Regex(another, as: Substring.self)
  } catch { fatalError("\(command) or \(another) is no regular expression: \(error)") }
  let found = text.matches(of: commands)
  let ends = [text.startIndex] + found.map(\.range.upperBound)
  let starts = found.map(\.range.lowerBound) + [text.endIndex]
  for (end, start) in zip(ends, starts) {
    let between = String(text[end..<start])
    if let other = between.firstMatch(of: others) {
      throw Refused(
        "a text gives a command that is none of the forms in Tests/SharedByTheTests/CommandsOfARefusal.swift, at "
          + "\"\(between[other.range.lowerBound...].prefix(60))\": add its form there where it does nothing but look. "
          + "None of its commands was run: \(text)")
    }
  }
  return found.map { String($0.output) }
}

/// Behind the variables that are set for it, as LC_ALL=C.
private func program(of command: some StringProtocol) -> String {
  String(command.split(separator: " ").first { !$0.contains("=") } ?? "")
}

/// The shell that a command is run by: the sh of some systems knows no `ulimit -u`, and the text says so beside it.
private func shell(for command: String) -> String { command == "ulimit -u" ? "bash" : "sh" }

/// A locale of UTF-8, which most who read a refusal have, and the machine that runs the tests may not: one program shows
/// other things in it.
private let localeOfAReader: [String: String] = {
  #if canImport(Darwin)
    ["LC_ALL": "en_US.UTF-8"]
  #else
    ["LC_ALL": "C.UTF-8"]
  #endif
}()

/// The first program of the command that this machine lacks, of which its shell knows nothing. The pages of the system's calls are
/// a package of their own on Linux, and are looked for as a program is.
private func whatIsMissing(for command: String) throws -> String? {
  let programs = command.replacing(try Regex(quotedWord), with: "").split(separator: "|").map(
    program(of:))
  for program in [shell(for: command)] + programs
  where try attempt(["sh", "-c", #"command -v "$1""#, "sh", program]).end != .exited(0) {
    return program
  }
  if programs.contains("man"), try attempt(["man", "-w", "2", "intro"]).end != .exited(0) {
    return "manual of the system's calls (manpages-dev in Debian)"
  }
  return nil
}

/// Set, to anything, where the machine is to have every program that a text names: one-gate.Dockerfile sets it for its image.
private let variableOfAMachineThatLacksNone = "PROCESS_RUNNER_TESTS_LACK_NO_PROGRAM"

/// Prints why a case of a test is not run, and cancels it by `cancel`, a call of `Test.cancel`: the package of the tests prints
/// nothing of one case of a test that is cancelled. That package is not imported here, as the test program is linked with this.
public func sayAndCancel(
  _ why: String, inTheCase named: String, by cancel: (String) throws -> Never
) throws -> Never {
  print("\(named): \(why)")
  try cancel(why)
}

/// What came of the commands to look at something that a text gives, each run by the `-c` of a shell as the text has it.
public struct LookByCommands {
  /// Of each that ended with another exit status than 0, or did not show what it is given for, with what it printed; of a text
  /// that gives more or fewer of them than are to show something; and of each that the machine lacks a program for, where it is
  /// to lack none.
  public private(set) var wrong: [String] = []
  /// Of each that this machine lacks a program for, with its name.
  public private(set) var notRun: [String] = []

  /// `shown` has, for each command in the order of the text, the words that what it prints is to hold. Capitals count as
  /// others: the head of a page of the manual is in them on one system and not on another.
  public init(of text: String, toShow shown: [[String]]) throws {
    let commands = try commandsToLook(in: text)
    guard commands.count == shown.count else {
      wrong = ["\(shown.count) commands were to be given, and these are: \(commands), by \(text)"]
      return
    }
    for (command, words) in zip(commands, shown) {
      if let missing = try whatIsMissing(for: command) {
        let said = "this machine has no \(missing), so \(command) was not run"
        if ProcessInfo.processInfo.environment[variableOfAMachineThatLacksNone] == nil {
          notRun.append(said)
        } else {
          wrong.append(
            "\(said), and is to lack none, as \(variableOfAMachineThatLacksNone) is set: look at the packages of "
              + "one-gate.Dockerfile")
        }
        continue
      }
      // fuser prints the most of what it shows as errors
      let (end, log) = try attemptInOneLog(
        [shell(for: command), "-c", command], environment: .ofThisProcess(adding: localeOfAReader))
      let notShown = words.filter { !log.lowercased().contains($0.lowercased()) }
      if end != .exited(0) || !notShown.isEmpty {
        wrong.append(
          "\(command) ended with \(end) and did not show \(notShown), but printed: \(log)")
      }
    }
  }
  /// For a test that has expected `wrong` to be empty: cancels it by `cancel` where a command was not run, but not one in which
  /// another was wrong, which is to fail.
  public func cancelWhereOneWasNotRun(
    inTheCase named: String, by cancel: (String) throws -> Never
  ) throws {
    if !wrong.isEmpty || notRun.isEmpty { return }
    try sayAndCancel(notRun.joined(separator: "; "), inTheCase: named, by: cancel)
  }
}
