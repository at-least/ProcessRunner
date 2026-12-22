// swift-tools-version: 6.2
import PackageDescription

let strict: [SwiftSetting] = [
  .treatAllWarnings(as: .error),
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
      name: "ProcessRunner", dependencies: ["ProcessTable", "SignalsAtTheStart"],
      swiftSettings: strict + [.treatWarning("ExplicitSendable", as: .error)]
    ),
    // the signals ignored when the process began, read before main, which no Swift code of a library can be
    .target(name: "SignalsAtTheStart"),
    // the processes that run, read in the signal handler too, where Swift's runtime may allocate or take a lock
    .target(name: "ProcessTable"),
    // README.md's example, which a test compares with it
    .executableTarget(
      name: "example", dependencies: ["ProcessRunner"], path: "Tests/Example",
      swiftSettings: strict),
    // a process the tests end by a signal: one sent to the tests' own would end every test under way
    .executableTarget(
      name: "signalled-program", dependencies: ["ProcessRunner"], path: "Tests/SignalledProgram",
      swiftSettings: strict),
    .testTarget(
      name: "ProcessRunnerAcceptance",
      dependencies: ["ProcessRunner", "example", "signalled-program"], swiftSettings: strict),
    .testTarget(
      name: "ProcessRunnerTests", dependencies: ["ProcessRunner", "ProcessTable"],
      swiftSettings: strict),
  ]
)
