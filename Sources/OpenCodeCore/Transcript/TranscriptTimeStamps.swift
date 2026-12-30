import Foundation
nonisolated enum TranscriptTimeStamps {
  private static let maximumSkew: UInt64 = 24 * 60 * 60 * 1000 * 0x1000

  static func date(ofID id: String, now: Date) -> Date? {
    guard let value = parsedValue(ofID: id) else { return nil }
    return recoveredDate(from: value, now: now)
  }

  /// Whether `id` carries an OpenCode timestamp minted at or before `milliseconds`.
  static func isAtOrBefore(_ milliseconds: Int64, id: String) -> Bool? {
    guard let ahead = ahead(ofID: id, milliseconds: milliseconds) else { return nil }
    return ahead == 0 || ahead > halfRange
  }

  /// Whether `id` carries an OpenCode timestamp minted strictly before `milliseconds`.
  static func isBefore(_ milliseconds: Int64, id: String) -> Bool? {
    guard let ahead = ahead(ofID: id, milliseconds: milliseconds) else { return nil }
    return ahead > halfRange
  }

  /// How far the ID's 48-bit time sits ahead of `milliseconds`, through the
  /// mask's wrap: more than `halfRange` ahead is really behind. Nil when the
  /// ID carries no time.
  private static func ahead(ofID id: String, milliseconds: Int64) -> UInt64? {
    guard milliseconds > 0, let value = parsedValue(ofID: id) else { return nil }
    let itemMS = (value >> 12) & timeMask
    let cutoffMS = UInt64(bitPattern: milliseconds) & timeMask
    return (itemMS &- cutoffMS) & timeMask
  }

  /// The 48 bits of milliseconds an ID carries, and half of them.
  private static let timeMask: UInt64 = 0xF_FFFF_FFFF
  private static let halfRange: UInt64 = timeMask >> 1

  private static func parsedValue(ofID id: String) -> UInt64? {
    if let parsed = id.utf8.withContiguousStorageIfAvailable({ buffer -> UInt64? in
      let n = buffer.count
      var underscore = -1
      for i in 0..<n where buffer[i] == 0x5F {
        underscore = i
        break
      }
      guard underscore >= 0 else { return nil }
      let bodyStart = underscore + 1
      var bodyEnd = bodyStart
      while bodyEnd < n, buffer[bodyEnd] != 0x2D { bodyEnd += 1 }
      guard bodyEnd - bodyStart == 26 else { return nil }
      var value: UInt64 = 0
      for i in bodyStart..<(bodyStart + 12) {
        let b = buffer[i]
        let digit: UInt64
        if b >= 0x30, b <= 0x39 {
          digit = UInt64(b - 0x30)
        } else if b >= 0x61, b <= 0x66 {
          digit = UInt64(b - 0x61 + 10)
        } else {
          return nil
        }
        value = (value << 4) | digit
      }
      for i in (bodyStart + 12)..<bodyEnd {
        let b = buffer[i]
        let isAlnum = (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A)
        if !isAlnum { return nil }
      }
      return value
    }) {
      return parsed
    }
    guard let underscore = id.firstIndex(of: "_") else { return nil }
    let body = id[id.index(after: underscore)...].prefix { $0 != "-" }
    guard body.count == 26 else { return nil }
    let hex = body.prefix(12)
    guard hex.allSatisfy({ $0.isASCII && ($0.isNumber || ("a"..."f").contains($0)) }),
          body.dropFirst(12).allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
          let value = UInt64(hex, radix: 16) else { return nil }
    return value
  }

  private static func recoveredDate(from value: UInt64, now: Date) -> Date {
    let mask: UInt64 = 0xFFFF_FFFF_FFFF
    let nowValue = (UInt64(max(0, now.timeIntervalSince1970) * 1000) &* 0x1000) & mask
    // A server clock ahead of the phone's: its IDs are from the phone's
    // future, by up to a day of skew, and read as now.
    let ahead = (value &- nowValue) & mask
    if ahead <= maximumSkew { return now }
    let distance = (nowValue &- value) & mask
    return now.addingTimeInterval(-Double(distance) / 0x1000 / 1000)
  }

  // MARK: Text

  /// "Today\t2:41 PM", "Yesterday\t…", a weekday within the week, else a
  /// short date; the time alone when `showsDay` is false. Locale-aware.
}
