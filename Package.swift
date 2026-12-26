// swift-tools-version: 6.2
import PackageDescription

// An older compiler warns otherwise: 6.3 wants an `unsafe` where 6.4 refuses one as unneeded, and 6.2 does not know the group
// ExplicitSendable. The sources are written for 6.4, so with an older one a warning stays a warning.
#if compiler(>=6.4)
  let warningsAreErrors: [SwiftSetting] = [.treatAllWarnings(as: .error)]
  let missingSendableIsAnError: [SwiftSetting] = [.treatWarning("ExplicitSendable", as: .error)]
#else
  let warningsAreErrors: [SwiftSetting] = []
  let missingSendableIsAnError: [SwiftSetting] = []
#endif

let strict: [SwiftSetting] =
  warningsAreErrors + [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .strictMemorySafety(),
  ]

let package = Package(
  name: "ProcessRunner",
  // the lowest that has Synchronization's Mutex
  platforms: [.macOS(.v15)],
  products: [.library(name: "ProcessRunner", targets: ["ProcessRunner"])],
  targets: [
    .target(
      name: "ProcessRunner",
      dependencies: ["ProcessTable", "SignalsAtTheStart", "VariablesOfThisProcess"],
      swiftSettings: strict + missingSendableIsAnError
    ),
    // the signals ignored when the process began, read before main, whether one is ignored now, whether the ends of
    // programs are lost by that, and the flush of the process's standard output and errors
    .target(name: "SignalsAtTheStart"),
    // the processes that run, read in the signal handler too, where Swift's runtime may allocate or take a lock, how a child
    // ended, which Swift names otherwise on macOS than on Linux, and what else the signal handler calls of the system
    .target(name: "ProcessTable"),
    // the variables of this process as the system holds them: Foundation changes those that are no UTF-8, gives one of each
    // name and leaves out those with no "="
    .target(name: "VariablesOfThisProcess"),
    // README.md's first example, which a test compares with it
    .executableTarget(
      name: "example", dependencies: ["ProcessRunner"], path: "Tests/Example",
      swiftSettings: strict),
    // what the test program below and both kinds of tests share: the times that hang together, whether a
    // process runs, the wait for a file that a program is to write, what the program does, by the one word that it
    // is started with, the run of the commands that a refusal gives, what says the error of a test in a process of its own,
    // a folder of a test's own, and the words that have the compiler build the library's sources
    .target(
      name: "SharedByTheTests", dependencies: ["ProcessRunner"], path: "Tests/SharedByTheTests",
      swiftSettings: strict),
    // a process of its own for what would reach every test in the process they share: a signal sent to it, a signal
    // it ignores itself, the lock of one of its C streams, its errors made to be held in their buffer, its
    // output and its errors sent to files, its limit of open files lowered, a folder of its own that it runs in.
    // It holds README.md's cleanup, ReadmesCleanup.swift, which a test compares with it and runs after a signal.
    // It asks SignalsAtTheStart whether the signal a place needs was ignored as it began, which no public name of
    // ProcessRunner says.
    .executableTarget(
      name: "signalled-program",
      dependencies: ["ProcessRunner", "SharedByTheTests", "SignalsAtTheStart"],
      path: "Tests/SignalledProgram",
      swiftSettings: strict),
    .testTarget(
      name: "ProcessRunnerAcceptance",
      dependencies: ["ProcessRunner", "SharedByTheTests", "example", "signalled-program"],
      swiftSettings: strict),
    .testTarget(
      name: "ProcessRunnerTests",
      dependencies: ["ProcessRunner", "ProcessTable", "SharedByTheTests"],
      swiftSettings: strict),
  ]
)
