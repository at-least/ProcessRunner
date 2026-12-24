extension Duration {
  /// As a person writes it, in seconds: "60 s", "0.5 s". To the thousandth of one, as a time that was measured has digits which say
  /// nothing; but whole where it is shorter than that, as it would read as none.
  var inWords: String {
    let inASecond: Int128 = 1_000_000_000_000_000_000
    let (whole, rest) = components
    let all = Int128(whole) * inASecond + Int128(rest)
    let thousandth = inASecond / 1000
    let step = all.magnitude < Int128.Magnitude(thousandth) ? 1 : Int128.Magnitude(thousandth)
    let shown = (all.magnitude + step / 2) / step * step
    let (seconds, parts) = shown.quotientAndRemainder(dividingBy: Int128.Magnitude(inASecond))
    let digits = String(parts)
    var decimals = Substring(String(repeating: "0", count: 18 - digits.count) + digits)
    while decimals.last == "0" { decimals.removeLast() }
    return "\(all < 0 ? "-" : "")\(seconds)\(decimals.isEmpty ? "" : ".\(decimals)") s"
  }
}
