import Foundation

/// The process groups, but `pid`'s own, of what `pid` started and what those started, as they run now. `swift test`
/// starts the process that holds the tests in a group of its own, so a signal to the group of `swift test` leaves it
/// running. Where `isChosen` is given, those of the processes it is true of and of all these started, but no group that
/// holds another process of `pid`'s too.
func otherGroups(startedBy pid: pid_t, where isChosen: (pid_t) -> Bool = { _ in true }) -> Set<
  pid_t
> {
  // the group is read in the same look as the parent: by the number alone it could be that of a process since given it
  let children = childrenByParent()
  var chosen: Set<pid_t> = []
  var left: Set<pid_t> = [pid, getpgrp()]
  var next = [(pid: pid, isChosen: false)]
  while let parent = next.popLast() {
    for child in children[parent.pid] ?? [] {
      let isChosen = parent.isChosen || isChosen(child.pid)
      next.append((child.pid, isChosen))
      if isChosen { chosen.insert(child.group) } else { left.insert(child.group) }
    }
  }
  return chosen.subtracting(left).filter { $0 > 1 }
}

/// What `pid` started and what those started, as they run now, each with its group, one after what started it. One whose
/// parent has ended is no longer found: this is asked before the parent is ended.
func processes(startedBy pid: pid_t) -> [(pid: pid_t, group: pid_t)] {
  // the group is read in the same look as the parent: by the number alone it could be that of a process since given it
  let children = childrenByParent()
  var found: [(pid: pid_t, group: pid_t)] = []
  var next = children[pid] ?? []
  while !next.isEmpty {
    found += next
    next = next.flatMap { children[$0.pid] ?? [] }
  }
  return found
}

#if canImport(Darwin)
  private func childrenByParent() -> [pid_t: [(pid: pid_t, group: pid_t)]] {
    var name = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())]
    var size = 0
    guard unsafe sysctl(&name, u_int(name.count), nil, &size, nil, 0) == 0 else { return [:] }
    // some may start between the two calls
    var listed = unsafe [kinfo_proc](
      repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride + 64)
    size = unsafe listed.count * MemoryLayout<kinfo_proc>.stride
    guard unsafe sysctl(&name, u_int(name.count), &listed, &size, nil, 0) == 0 else { return [:] }
    var children: [pid_t: [(pid: pid_t, group: pid_t)]] = [:]
    for unsafe process in unsafe listed.prefix(size / MemoryLayout<kinfo_proc>.stride) {
      unsafe children[process.kp_eproc.e_ppid, default: []].append(
        (process.kp_proc.p_pid, process.kp_eproc.e_pgid))
    }
    return children
  }
#else
  private func childrenByParent() -> [pid_t: [(pid: pid_t, group: pid_t)]] {
    var children: [pid_t: [(pid: pid_t, group: pid_t)]] = [:]
    for name in (try? FileManager.default.contentsOfDirectory(atPath: "/proc")) ?? [] {
      guard let pid = pid_t(name),
        let bytes = try? Data(contentsOf: URL(fileURLWithPath: "/proc/\(name)/stat")),
        // the name of the program, between brackets, is any bytes: a space, a bracket, no UTF-8, or a character that is
        // one with the bracket after it
        let bracket = bytes.lastIndex(of: UInt8(ascii: ")"))
      else { continue }
      let after = String(decoding: bytes[(bracket + 1)...], as: UTF8.self).split(separator: " ")
      guard after.count > 2, let parent = pid_t(after[1]), let group = pid_t(after[2]) else {
        continue
      }
      children[parent, default: []].append((pid, group))
    }
    return children
  }
#endif
