import SharedByTheTests
import Testing

private let wantedOfAPlace =
  #", and wants one word, a case of Place with its values as JSON, as {"duringAStart":{"file":"/tmp/file","signal":"INT"}}: "#

/// Whoever starts the test program by hand has them from there: a word that is none of a few is told with the few, and one
/// that is missing by its name.
@Test(arguments: [
  ([], "0 words were given"),
  (["before-a-wait", "/tmp/file"], "2 words were given"),
  (
    [#"{"twice":{"file":"/tmp/file","first":"INT","second":"USR1"}}"#],
    "USR1 is given, and one of INT, TERM, HUP, PIPE is wanted"
  ),
  ([#"{"twice":{"file":"/tmp/file","first":"INT"}}"#], "second"),
  ([#"{"thrice":{"file":"/tmp/file"}}"#], "Place"),
])
func wordsThatNameNoPlaceOfTheTestProgramAreRefusedWithThoseItTookAndWhatItWanted(
  words: [String], why: String
) throws {
  let refused = #expect(throws: (any Error).self) { try Place(words: words) }
  let said = "\(try #require(refused))"
  #expect(said.hasPrefix("the test program was started with \(words)\(wantedOfAPlace)"), "\(said)")
  let its = said.dropFirst("the test program was started with \(words)\(wantedOfAPlace)".count)
  let whereTheyStand =
    ". The cases and what each takes stand in Tests/SharedByTheTests/Place.swift"
  #expect(its.hasSuffix(whereTheyStand), "\(said)")
  #expect(its.dropLast(whereTheyStand.count).contains(why), "\(said)")
}
