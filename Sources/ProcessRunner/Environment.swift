import Foundation
import VariablesOfThisProcess

/// Whether a program starts with the variables of this process, changed where the call says so, or with those that the call names and
/// no other: the first for one that needs what the user has set (HOME, LANG, a proxy), the second for one that is to do the same
/// wherever it runs, or is not to see a secret that this process has.
public enum ProgramEnvironment: Equatable, Sendable {
  /// This process's own, as they are at the start, with the variables of `adding` over them and without those
  /// `leavingOut` names: a name in both is left out. Names are one where their bytes are, as they are to the system: a letter
  /// that Unicode has in two spellings makes two. Each that neither names reaches the program byte for byte as this process
  /// has it, also one that is no UTF-8, one that stands there twice and an entry with no "=", which has no name.
  ///
  /// A name in `leavingOut` that holds "=" or a NUL is one that no variable has, and refuses the start. One that is empty leaves out what
  /// has no name before its "=", and one that no variable of this process has leaves out nothing.
  ///
  /// A dictionary of Swift's holds one key for both spellings of a letter: of two such names in `adding` or in `.only` one is
  /// gone before this library sees them, and the other may have the value of the one that is gone. So it is with
  /// `.only(ProcessInfo.processInfo.environment)`, which also has those that are no UTF-8 as Foundation changed them:
  /// `.ofThisProcess()` hands on each as it is.
  case ofThisProcess(adding: [String: String] = [:], leavingOut: [String] = [])
  /// These variables, and no other.
  case only([String: String])

  /// Whether the two were given the same, by the bytes of each name and value, which are what a program is given: two spellings of
  /// one letter are not the same. `leavingOut` is compared in its order.
  public static func == (one: Self, other: Self) -> Bool {
    func bytes(_ variables: [String: String]) -> [[UInt8]: [UInt8]] {
      // no two names of a dictionary are of the same bytes, as those are one name to Swift too
      Dictionary(uniqueKeysWithValues: variables.map { (Array($0.key.utf8), Array($0.value.utf8)) })
    }
    switch (one, other) {
    case (.ofThisProcess(let added, let leftOut), .ofThisProcess(let otherAdded, let otherLeftOut)):
      return leftOut.elementsEqual(otherLeftOut) { $0.bytesAre($1) }
        && bytes(added) == bytes(otherAdded)
    case (.only(let variables), .only(let others)): return bytes(variables) == bytes(others)
    case (.ofThisProcess, .only), (.only, .ofThisProcess): return false
    }
  }

  /// Those that the caller of a start wrote, but what it leaves out itself, sorted by the bytes of their names.
  var given: [(name: String, value: String)] {
    let given: [(name: String, value: String)]
    switch self {
    case .ofThisProcess(let added, let leftOut):
      let leftOut = Set(leftOut.map { Array($0.utf8) })
      given = added.filter { !leftOut.contains(Array($0.key.utf8)) }.map { ($0.key, $0.value) }
    case .only(let variables): given = variables.map { ($0.key, $0.value) }
    }
    return given.sorted { $0.name.utf8.lexicographicallyPrecedes($1.name.utf8) }
  }

  /// The names that the caller of a start wrote to be left out.
  var leftOut: [String] {
    switch self {
    case .ofThisProcess(_, let leftOut): leftOut
    case .only: []
    }
  }

  /// Of variables that hold no PATH: whether that is so as this process has none, and not as the caller of the start left it out or
  /// named each that there is.
  var hasNoPATHAsThisProcessHasNone: Bool {
    guard case .ofThisProcess(_, let leftOut) = self else { return false }
    return !leftOut.contains { $0.bytesAre("PATH") }
  }

  /// This process's are read anew at each start, so that a variable it sets or unsets reaches the programs started after.
  /// Sorted, as a dictionary has another order in each process: a program that goes by the order of its variables does the
  /// same at each run. By the bytes of their names, and those of one name in the order that this process has them in, as the
  /// C library's getenv gives the first of them.
  var variables: [Variable] {
    let given = given.map { Variable(entry: Array("\($0.name)=\($0.value)".utf8)) }
    guard case .ofThisProcess(let added, let leftOut) = self else { return given }
    let notOfThisProcess = Set((added.keys + leftOut).map { Array($0.utf8) })
    let own = variablesOfThisProcess().filter { variable in
      variable.name.map { !notOfThisProcess.contains(Array($0)) } ?? true
    }
    return (own + given).enumerated().sorted { first, second in
      let (its, other) = (first.element.sortedBy, second.element.sortedBy)
      return its == other ? first.offset < second.offset : its.lexicographicallyPrecedes(other)
    }.map(\.element)
  }
}

/// As the system holds it and hands it to a program: any bytes but a NUL.
struct Variable {
  let entry: [UInt8]

  private var equals: Int? { entry.firstIndex(of: UInt8(ascii: "=")) }

  /// What stands before the first "=", which may be nothing. Nil for an entry with none.
  var name: ArraySlice<UInt8>? { equals.map { entry[..<$0] } }

  /// What stands behind it, with U+FFFD for what is no UTF-8.
  var value: String? { equals.map { String(decoding: entry[($0 + 1)...], as: UTF8.self) } }

  fileprivate var sortedBy: ArraySlice<UInt8> { name ?? entry[...] }
}

extension [Variable] {
  /// The first of that name, as the C library's getenv gives it.
  func value(of name: String) -> String? {
    first { $0.name?.elementsEqual(name.utf8) == true }?.value
  }
}

/// All that the system holds, as it holds them.
func variablesOfThisProcess() -> [Variable] {
  var size = 0
  guard let copy = unsafe copyOfTheVariablesOfThisProcess(&size) else {
    // as Swift itself ends the process where it finds no memory for an array of these
    fatalError("no memory is left to copy the variables of this process")
  }
  defer { unsafe free(copy) }
  let bytes = unsafe UnsafeRawBufferPointer(start: copy, count: size)
  return unsafe bytes.split(separator: 0, omittingEmptySubsequences: false)
    // a NUL stands behind the last too
    .dropLast().map { unsafe Variable(entry: Array($0)) }
}
