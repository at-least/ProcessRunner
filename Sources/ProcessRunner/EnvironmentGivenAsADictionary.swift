// These four are here for their message alone: a dictionary given to `environment:`, as Foundation's Process takes one, is
// refused by the compiler with the words to write. An attribute takes its message as a literal, so it stands four times.

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func run(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  output: OutputDestination, errors: OutputDestination,
  stoppingAfter seconds: Int = programBound, afterASignal: AfterASignal = .isRefused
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
  stoppingAfter seconds: Int = programBound,
  afterASignal: AfterASignal = .isRefused
) throws -> (end: End, text: String) { fatalError("unavailable") }

@available(
  *, unavailable,
  message: """
    a dictionary does not say whether the program has this process's other variables too: write environment: \
    .ofThisProcess(adding: [...]) for these over this process's own, or .only([...]) for these alone
    """
)
public func answer(
  _ words: [String], in folder: String? = nil, environment: [String: String],
  stoppingAfter seconds: Int = programBound,
  afterASignal: AfterASignal = .isRefused
) throws -> String { fatalError("unavailable") }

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
    endingWithin grace: Int = Self.secondsToEnd,
    afterASignal: AfterASignal = .isRefused
  ) throws { fatalError("unavailable") }
}
