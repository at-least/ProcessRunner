// These are here for their message alone: a dictionary given to `environment:`, as Foundation's Process takes one, is
// refused by the compiler with the words to write. An attribute takes its message as a literal, so each holds it.

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func run(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  input: String = "/dev/null",
  output: OutputDestination, errors: OutputDestination,
  stoppingAfter bound: Duration = programTimeBound
) throws { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func run(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  input: String = "/dev/null",
  output: OutputDestination, errors: OutputDestination,
  stoppingAfter bound: Duration, atASignal: AtASignal
) throws { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func attempt(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration = programTimeBound
) throws -> (end: End, output: String, errors: String) { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func attempt(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration, atASignal: AtASignal
) throws -> (end: End, output: String, errors: String) { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func attemptInBytes(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration = programTimeBound
) throws -> (end: End, output: [UInt8], errors: String) { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func attemptInBytes(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration, atASignal: AtASignal
) throws -> (end: End, output: [UInt8], errors: String) { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func attemptInOneLog(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration = programTimeBound
) throws -> (end: End, log: String) { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func attemptInOneLog(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration, atASignal: AtASignal
) throws -> (end: End, log: String) { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func answer(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration = programTimeBound
) throws -> String { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func answer(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  input: String = "/dev/null",
  outputUpTo bytes: Int = programOutputBound, stoppingAfter bound: Duration, atASignal: AtASignal
) throws -> String { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func programOnPath(
  _ program: String, in folder: String? = nil, environment: [String: String]
) throws(Refused) -> String { fatalError("unavailable") }

extension Running {
  @available(
    *, unavailable,
    message: """
      a dictionary does not say whether the program has this process's other variables too: write environment: \
      .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
      """
  )
  public init(
    _ words: [String], in folder: String? = nil, environment: [String: String],
    input: String = "/dev/null",
    output: OutputDestination, errors: OutputDestination,
    endingWithin grace: Duration = Self.timeToEnd,
    atASignal: AtASignal = .endsAsWork
  ) throws { fatalError("unavailable") }
}
