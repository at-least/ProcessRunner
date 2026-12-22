import Foundation

/// The variables a program starts with.
public enum ProgramEnvironment: Equatable, Sendable {
  /// This process's own, as they are at the start, with the variables of `adding` over them and without those
  /// `leavingOut` names: a name in both is left out.
  case ofThisProcess(adding: [String: String] = [:], leavingOut: [String] = [])
  /// These variables, and no other.
  case only([String: String])

  /// Read anew at each start, so that a variable this process sets or unsets reaches the programs started after.
  var variables: [String: String] {
    switch self {
    case .ofThisProcess(let added, let leftOut):
      var variables = environmentOfThisProcess.merging(added) { $1 }
      for name in leftOut { variables[name] = nil }
      return variables
    case .only(let variables): return variables
    }
  }
}

var environmentOfThisProcess: [String: String] { ProcessInfo.processInfo.environment }
