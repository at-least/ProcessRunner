import Foundation

/// A signal as every text of this library says one: "signal 9 (SIGKILL)". One that has no name, as a real-time one of Linux's, by its
/// number alone.
func signalInWords(_ number: Int32) -> String {
  "signal \(number)\(namesOfSignals[number].map { " (\($0))" } ?? "")"
}

/// By the number that each has on this system: many have another on macOS than on Linux.
let namesOfSignals: [Int32: String] = {
  let onEachSystem = [
    SIGHUP: "SIGHUP", SIGINT: "SIGINT", SIGQUIT: "SIGQUIT", SIGILL: "SIGILL", SIGTRAP: "SIGTRAP",
    SIGABRT: "SIGABRT", SIGBUS: "SIGBUS", SIGFPE: "SIGFPE", SIGKILL: "SIGKILL", SIGUSR1: "SIGUSR1",
    SIGSEGV: "SIGSEGV", SIGUSR2: "SIGUSR2", SIGPIPE: "SIGPIPE", SIGALRM: "SIGALRM",
    SIGTERM: "SIGTERM", SIGCHLD: "SIGCHLD", SIGCONT: "SIGCONT", SIGSTOP: "SIGSTOP",
    SIGTSTP: "SIGTSTP", SIGTTIN: "SIGTTIN", SIGTTOU: "SIGTTOU", SIGURG: "SIGURG",
    SIGXCPU: "SIGXCPU", SIGXFSZ: "SIGXFSZ", SIGVTALRM: "SIGVTALRM", SIGPROF: "SIGPROF",
    SIGWINCH: "SIGWINCH", SIGIO: "SIGIO", SIGSYS: "SIGSYS",
  ]
  #if canImport(Darwin)
    let onThisOne = [SIGEMT: "SIGEMT", SIGINFO: "SIGINFO"]
  #else
    let onThisOne = [SIGSTKFLT: "SIGSTKFLT", SIGPWR: "SIGPWR"]
  #endif
  return onEachSystem.merging(onThisOne) { each, _ in each }
}()
