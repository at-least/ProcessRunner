import Foundation
import ProcessRunner

/// A limit of the system's for this process, which a test lowers and puts back. Each call to the system for it is checked, so
/// that one which is refused says so itself, and not what fails for it later.
public enum LimitOfThisProcess: Sendable {
  case ofProcesses
  case ofOpenFiles
  /// The seconds of the processor that it has used since it began, and not those that a busy machine held it. The system ends it by
  /// SIGXCPU once they are used up: for a test in a process of its own of what a fault would have go on without an end.
  case ofSecondsOfTheProcessor

  /// Lowers the limit that holds, the soft one, and gives what puts it back.
  ///
  /// The soft one alone is put back, beside the hard one as it is read then: macOS lowers the hard limit of processes too as the soft
  /// one is lowered by a process of no root, from 6000 to 4000 on one machine, and refuses to such a process (EPERM) the hard
  /// one that was there before. Where the hard one is below the old soft one by then, that is refused as well, and the hard one is
  /// what is put back: the most that the process may have.
  public func lower(to few: Int) throws -> @Sendable () throws -> Void {
    let before = try read().rlim_cur
    try set(rlim_t(few))
    return { try set(min(before, try read().rlim_max)) }
  }

  /// Does the work under the lowered limit, and puts it back also where the work throws.
  public func whileLowered<Made>(to few: Int, _ work: () throws -> Made) throws -> Made {
    let putBack = try lower(to: few)
    let made = Result { try work() }
    try putBack()
    return try made.get()
  }

  /// The limit that holds, as the `ulimit` of a shell prints it.
  public func asAShellPrintsIt() throws -> String {
    // no limit is a number here: RLIM_INFINITY is -1 in Glibc, which rlim_t does not hold, and an expression with a cast on macOS
    #if canImport(Darwin)
      let noLimit = rlim_t(Int64.max)
    #else
      let noLimit = rlim_t.max
    #endif
    let limit = try read().rlim_cur
    return limit == noLimit ? "unlimited" : "\(limit)"
  }

  private func read() throws -> rlimit {
    var limit = rlimit()
    guard unsafe getrlimit(number, &limit) == 0 else {
      let why = unsafe String(cString: strerror(errno))
      throw Refused("cannot read the limit \(self): \(why)")
    }
    return limit
  }

  private func set(_ soft: rlim_t) throws {
    var limit = try read()
    limit.rlim_cur = soft
    guard unsafe setrlimit(number, &limit) == 0 else {
      let why = unsafe String(cString: strerror(errno))
      throw Refused(
        "cannot set the limit \(self) to \(soft), with the hard one at \(limit.rlim_max): \(why)")
    }
  }

  #if canImport(Darwin)
    private var number: Int32 {
      switch self {
      case .ofProcesses: RLIMIT_NPROC
      case .ofOpenFiles: RLIMIT_NOFILE
      case .ofSecondsOfTheProcessor: RLIMIT_CPU
      }
    }
  #else
    private var number: __rlimit_resource_t {
      switch self {
      case .ofProcesses: __rlimit_resource_t(__RLIMIT_NPROC.rawValue)
      case .ofOpenFiles: __rlimit_resource_t(RLIMIT_NOFILE.rawValue)
      case .ofSecondsOfTheProcessor: __rlimit_resource_t(RLIMIT_CPU.rawValue)
      }
    }
  #endif
}
