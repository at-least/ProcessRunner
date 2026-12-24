import Foundation
import ProcessTable
import Synchronization

/// The process groups, but `pid`'s own, of what `pid` started and what those started, as `rows` were read. `swift test`
/// starts the process that holds the tests in a group of its own, so a signal to the group of `swift test` leaves it
/// running. Where `isChosen` is given, those of the processes it is true of and of all these started, but no group that
/// holds another process of `pid`'s too.
func otherGroups(
  startedBy pid: pid_t, among rows: [ProcessRow], where isChosen: (pid_t) -> Bool = { _ in true }
) -> Set<pid_t> {
  // the group is read in the same look as the parent: by the number alone it could be that of a process since given it
  let children = Dictionary(grouping: rows, by: \.parent)
  var chosen: Set<pid_t> = []
  var spared: Set<pid_t> = [pid, getpgrp()]
  var next = [(pid: pid, isChosen: false)]
  while let parent = next.popLast() {
    for child in children[parent.pid] ?? [] {
      let isChosen = parent.isChosen || isChosen(child.pid)
      next.append((child.pid, isChosen))
      if isChosen { chosen.insert(child.group) } else { spared.insert(child.group) }
    }
  }
  return chosen.subtracting(spared).filter { $0 > 1 }
}

/// What `pid` started and what those started, as `rows` were read, each with its group, one after what started it. One whose
/// parent has ended is no longer found: this is asked before the parent is ended.
func processes(startedBy pid: pid_t, among rows: [ProcessRow]) -> [ProcessRow] {
  let children = Dictionary(grouping: rows, by: \.parent)
  var found: [ProcessRow] = []
  var next = children[pid] ?? []
  while !next.isEmpty {
    found += next
    next = next.flatMap { children[$0.pid] ?? [] }
  }
  return found
}

/// The process groups, but the one of `pid`, of what `pid` had started, given as it was then, and of what those started, as
/// `now` was read: since then a signal may have ended `pid`, or one between, at once.
func otherGroupsLeft(by pid: pid_t, of started: [ProcessRow], to now: [ProcessRow]) -> Set<pid_t> {
  groupsLeft(of: started, to: now).subtracting([pid, getpgrp()]).filter { $0 > 1 }
}

func groupsLeft(of started: [ProcessRow], to now: [ProcessRow]) -> Set<pid_t> {
  let running = Dictionary(now.map { ($0.pid, $0) }) { first, _ in first }
  let stillThere = started.compactMap { row in
    // a number is given again once its process has ended
    running[row.pid].flatMap { $0.started == row.started ? $0 : nil }
  }
  let all = stillThere + stillThere.flatMap { processes(startedBy: $0.pid, among: now) }
  return Set(all.map(\.group))
}

/// Whether the system finds a process in the group. It says so also where it lets this process signal none of them (EPERM), as
/// where they run as another user, or, on macOS, where each has ended and is not waited for.
func isThere(_ group: pid_t) -> Bool { kill(-group, 0) == 0 || errno != ESRCH }

/// Whether this process may signal none of the group, as where all of it runs as another user; or, on macOS, where each has ended.
func refusesSignals(_ group: pid_t) -> Bool { kill(-group, 0) == -1 && errno == EPERM }

/// Asks again and again which of some groups have ended, where `isThere` says that each is there. It says so also of a group in
/// which every process has ended, as long as one of them is not waited for: `groupsEnded` tells the two apart. The table is dear
/// to read beside a `kill`, so it is read once in a while, and not at all where a group is gone before the first time, as most
/// are.
struct LooksForGroupsEnded {
  private static let betweenTwo = Duration.milliseconds(100)
  private var next = ContinuousClock.now + betweenTwo

  /// The groups but those found to have ended: all of them where it is not yet time to look again. Where the table cannot be
  /// read all of them too: they are waited for then, and `groupsLeft(of:)` says at the end that it is not known.
  mutating func groupsNotFoundEnded(among groups: Set<pid_t>) -> Set<pid_t> {
    if groups.isEmpty || ContinuousClock.now < next { return groups }
    defer { next = ContinuousClock.now + Self.betweenTwo }
    return (try? groupsThatRun(among: groups)) ?? groups
  }
}

private func groupsThatRun(among groups: Set<pid_t>) throws(ProcessesNotRead) -> Set<pid_t> {
  let first = try processesNow()
  // most run, and one look says so
  let mayHaveEnded = groupsEnded(of: groups, first: first, second: first)
  if mayHaveEnded.isEmpty { return groups }
  return groups.subtracting(groupsEnded(of: mayHaveEnded, first: first, second: try processesNow()))
}

/// What is left of groups that were killed and were to be over by now. Where the processes cannot be read, a group that is there
/// may be one in which nothing runs: then none is given, as it is not known.
func groupsLeft(
  of groups: Set<pid_t>
) -> (known: [MayStillRun.Group], notRead: ProcessesNotRead?) {
  let there = groups.filter(isThere)
  if there.isEmpty { return ([], nil) }
  // asked before the look: macOS refuses a signal to a group in which each process has ended too, and the look finds one ended that
  // was so by then
  let refusing = there.filter(refusesSignals)
  do throws(ProcessesNotRead) {
    let known = try groupsThatRun(among: there).sorted().map { group in
      MayStillRun.Group(number: group, isOfAnotherUser: refusing.contains(group))
    }
    return (known, nil)
  } catch { return ([], error) }
}

/// Those of the groups that hold no process that runs, by two looks at the table, the second begun after the first was over.
///
/// One look does not tell. It reads the processes one after another, so where one starts another in its group and ends
/// meanwhile, it may read the one as ended and hold the other not at all. In a chain of such the second look may do the same
/// at a later link. It then holds, as ended, a process that the first did not hold, unless that one was waited for before
/// its row was read. So a group has ended where every process of it has in both looks, and the second holds none, by number
/// and start, that the first did not. A chain that hands over in the midst of both looks, and whose link in the second is
/// waited for so soon, is still taken for ended while another of the group is not waited for: no row tells of it. A group
/// that a look holds no process of has not ended by that: macOS gives another user's processes to no table.
func groupsEnded(of groups: Set<pid_t>, first: [ProcessRow], second: [ProcessRow]) -> Set<pid_t> {
  let (inFirst, inSecond) = (
    Dictionary(grouping: first, by: \.group), Dictionary(grouping: second, by: \.group)
  )
  return groups.filter { group in
    guard let before = inFirst[group], let after = inSecond[group] else { return false }
    let startOfEach = Dictionary(before.map { ($0.pid, $0.started) }) { first, _ in first }
    return (before + after).allSatisfy { $0.hasEnded == 1 }
      && after.allSatisfy { startOfEach[$0.pid] == $0.started }
  }
}

/// More processes than most machines run, as where there are more they are not read: the memory is the system's to give as
/// it is written to.
private let rowsOfATable = 1 << 18

/// The system refused the processes, which are files on Linux, or there are more of them than `rowsOfATable`; or, on Linux,
/// /proc held none, or a file there did not say what is asked of a process.
struct ProcessesNotRead: Error {
  /// The system's number of it, as `readProcessTable` gives it.
  let error: Int32
  var when = When.atThisCall

  enum When {
    case atThisCall
    /// As `askToEnd()` asked the program, which may have ended at that what links to it what it had started.
    case asItWasAskedToEnd
    /// As the first signal came, by its handler, and not at a call of this process.
    case asTheSignalCame

    fileprivate var inWords: String {
      switch self {
      case .atThisCall: ""
      case .asItWasAskedToEnd: " as the program was asked to end"
      case .asTheSignalCame: " as the signal came"
      }
    }
  }

  private var cause: String {
    switch error {
    case EMFILE: "no file was left to open"
    case EOVERFLOW:
      "more than \(rowsOfATable) processes are there, and this library has room for no more"
    #if os(Linux)
      // `readProcessTable` gives them for this alone, the second where no /proc is there. The system's words of the first,
      // "No such process", would be read as of the program, and those of the second name no file
      case ESRCH, ENOENT: "/proc held no process"
      // of no call to the system, whose words of it, "Bad message", would be read as of one that it refused
      case EBADMSG: "a file of /proc did not say what is asked of a process"
    #endif
    default: unsafe String(cString: strerror(error))
    }
  }
  private var mend: String {
    if let mend = mendOfNoFileLeftToOpen(error) { return mend }
    if error == EOVERFLOW {
      return
        "Look for what started so many: ps -e -o ppid= | sort | uniq -c | sort -n | tail gives the parents with the most, each "
        + "number behind how many it has, and ps -o user,args -p with that number shows whose it is and what it is. Where it is "
        + "a program of yours that you know to have started them, end it and what it started, which runs on where it alone is "
        + "ended. Never end 1, nor on Linux a systemd --user: under these stand also those whose parent has ended, beside "
        + "services. ps -e -o ppid,user,pid,args shows each process behind its parent's number: of those under these two end only "
        + "what is yours and what you know to be too many. This library finds what a program started only where it has room for all"
    }
    #if os(Linux)
      if error == ESRCH || error == ENOENT {
        return
          "This process has no /proc of the system's: where it runs in a container or by chroot, give that the system's "
          + "/proc; else mount it, as by mkdir -p /proc && mount -t proc proc /proc run as root. ps reads the same /proc, "
          + "and finds nothing before that"
      }
      if error == EBADMSG {
        return
          "The /proc of this process is not the kernel's own, or is one of a kernel that writes it otherwise than this library "
          + "reads it. Look at what is mounted there with stat -f -c %T /proc, which gives proc for the kernel's own, and at what "
          + "a file there says with cat /proc/self/stat, which is to give a number, a name in brackets, a letter and 19 numbers or "
          + "more. Where it is not the kernel's own, as in a container that has other files there, give this process that one. "
          + "Where it is, what mends it is not known here. ps reads the same /proc, so until then it may not show what still runs"
      }
    #endif
    return "Look for why the system refuses them to this process: on Linux they are read in /proc"
  }

  /// With no mend where that is of the signal, as `Refused` says.
  var notKnown: MayStillRun.NotKnown {
    MayStillRun.NotKnown(
      why: cause, when: when.inWords, mend: when == .asTheSignalCame ? nil : mend)
  }

  /// `said` is what was not done, which this gives the reason of.
  func refusal(_ said: String) -> Refused {
    Refused(
      "\(said), as the system's processes could not be read (\(cause)): look for it with ps -eo pid,ppid,pgid,args. \(mend)",
      whyTheProcessesWereNotRead: cause)
  }
}

/// That they could not be read is another thing than that nothing runs, so each caller says what it does then.
func processesNow() throws(ProcessesNotRead) -> [ProcessRow] {
  let rows = UnsafeMutablePointer<ProcessRow>.allocate(capacity: rowsOfATable)
  defer { unsafe rows.deallocate() }
  let read = unsafe readProcessTable(rows, Int32(rowsOfATable))
  if read < 0 { throw ProcessesNotRead(error: errno) }
  return unsafe Array(UnsafeBufferPointer(start: rows, count: Int(read)))
}

/// Made once and written once, by the handler of the first signal, which may not allocate.
private nonisolated(unsafe) let rowsAtTheSignal: UnsafeMutablePointer<ProcessRow> =
  .allocate(capacity: rowsOfATable)
/// Below 0 where they could not be read: the system's number of its error, negated.
// one-owner: signal-handler: the handler of the first signal writes it once it has read the processes, which other threads read after
private let countAtTheSignal = Atomic<Int>(0)

/// Then what the programs had started is known no more where they ended at once as they were asked to.
func whyTheProcessesWereNotReadAtTheSignal() -> ProcessesNotRead? {
  let count = countAtTheSignal.load(ordering: .sequentiallyConsistent)
  return count < 0 ? ProcessesNotRead(error: Int32(-count), when: .asTheSignalCame) : nil
}

func makeRoomForTheProcessesAtTheSignal() {
  _ = unsafe rowsAtTheSignal
  _ = countAtTheSignal.load(ordering: .sequentiallyConsistent)
}

/// From the handler of the first signal, before the programs are asked to end.
func readTheProcessesAtTheSignal() {
  let read = unsafe readProcessTable(rowsAtTheSignal, Int32(rowsOfATable))
  countAtTheSignal.store(
    read < 0 ? min(-1, -Int(errno)) : Int(read), ordering: .sequentiallyConsistent)
}

/// The system's processes as the first signal came, none where none came. For a program of the work's alone, for the
/// reasons that `Running.otherGroupsItStarted()` gives.
func processesAtTheSignal() throws(ProcessesNotRead) -> [ProcessRow] {
  guard theWorksProgramsWereAskedToEndAtASignal() else { return [] }
  let read = countAtTheSignal.load(ordering: .sequentiallyConsistent)
  if let notRead = whyTheProcessesWereNotReadAtTheSignal() { throw notRead }
  return unsafe Array(UnsafeBufferPointer(start: rowsAtTheSignal, count: read))
}
