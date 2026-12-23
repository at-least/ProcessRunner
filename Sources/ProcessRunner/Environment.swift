import Foundation

/// The variables a program starts with.
public enum ProgramEnvironment: Equatable, Sendable {
  /// This process's own, as they are at the start, with the variables of `adding` over them and without those
  /// `leavingOut` names: a name in both is left out. Names are one where their bytes are, as they are to the system: a letter
  /// that Unicode has in two spellings makes two. A dictionary of Swift's holds one key for both, though: of two such names in
  /// `adding`, in `.only` or among this process's own variables, one is gone before this library sees them, and the other may
  /// have the value of the one that is gone.
  case ofThisProcess(adding: [String: String] = [:], leavingOut: [String] = [])
  /// These variables, and no other.
  case only([String: String])

  /// Read anew at each start, so that a variable this process sets or unsets reaches the programs started after. Sorted, as
  /// a dictionary has another order in each process: a program that goes by the order of its variables does the same at each
  /// run. By the bytes of their names, as one letter in two spellings names two variables to the system, and is one key of a
  /// dictionary of Swift's.
  var variables: [(key: String, value: String)] {
    let variables: [(key: String, value: String)]
    switch self {
    case .ofThisProcess(let added, let leftOut):
      let notOfThisProcess = Set((added.keys + leftOut).map { Array($0.utf8) })
      let leftOut = Set(leftOut.map { Array($0.utf8) })
      variables =
        environmentOfThisProcess.filter { !notOfThisProcess.contains(Array($0.key.utf8)) }
        + added.filter { !leftOut.contains(Array($0.key.utf8)) }
    case .only(let given): variables = Array(given)
    }
    return variables.sorted { $0.key.utf8.lexicographicallyPrecedes($1.key.utf8) }
  }
}

var environmentOfThisProcess: [String: String] { ProcessInfo.processInfo.environment }
