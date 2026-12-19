import Foundation
import CoreFoundation

// Fixed consent tables below are derived from Unicode 17/18 data.
// Unicode data copyright 2025 and 2026 Unicode, Inc.; Unicode-3.0.
// The full notice is shipped as the UnicodeData-LICENSE.txt app resource.

struct IOSPhoneOperationError: Error {
  let message: String
}

/// An immutable, completely validated plan shared by consent and execution.
/// Backend selection is absent from the tool arguments by construction.
struct IOSPhoneOperation {
  enum Method: String { case apps, open, screen, collect, tap, tapXY = "tap_xy", type, scroll, key }
  let method: Method
  let parameters: [String: Any]

  init(_ request: IOSPhoneRequest) throws {
    guard request.action.kind == "runner-call", let name = request.action.method,
      let method = Method(rawValue: name), let raw = request.action.params,
      raw.utf8.count <= 16_384,
      let parameters = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any] else {
      throw IOSPhoneOperationError(message: "Invalid phone action parameters; nothing was executed.")
    }
    self.method = method; self.parameters = parameters
    let allowed: Set<String>
    switch method {
    case .apps:
      allowed = ["query"]; try optionalString("query", limit: 256)
    case .open:
      allowed = ["app", "background"]
      _ = try requiredString("app", limit: 256); try optionalBool("background")
    case .screen:
      allowed = ["image", "detail", "background"]
      try optionalBool("image"); try optionalBool("detail"); try optionalBool("background")
    case .tap:
      allowed = ["screen", "id", "long"]
      _ = try requiredString("screen", limit: 96); _ = try integer("id", in: 1...400); try optionalBool("long")
    case .tapXY:
      allowed = ["observation", "x", "y"]
      _ = try requiredString("observation", limit: 96)
      _ = try integer("x", in: 0...32767); _ = try integer("y", in: 0...32767)
    case .type:
      allowed = ["screen", "id", "text", "submit"]
      _ = try requiredString("screen", limit: 96); _ = try integer("id", in: 1...400)
      let text = try requiredString("text", limit: 4096)
      // Both native ASCII and XCTest typeText can turn LF/TAB into keys. A
      // literal text argument cannot authorize Enter or move focus implicitly.
      guard !text.unicodeScalars.contains(where: Self.isConsentControl) else {
        throw IOSPhoneOperationError(message: "Input contains unsupported control or invisible characters; no key events were dispatched.")
      }
      if text.utf8.allSatisfy({ $0 < 128 }), text.utf8.count > 1024 {
        throw IOSPhoneOperationError(message: "The ASCII input exceeds 1024 bytes; it was not truncated or sent in batches.")
      }
      // Short all-digit strings commonly represent OTP/PIN/CVV. Refuse this
      // conservative class even if OCR failed to recognize the nearby label.
      let numeric = text.unicodeScalars.filter { !Self.isNumericSeparator($0) }
      if (3...8).contains(numeric.count), numeric.allSatisfy({ CharacterSet.decimalDigits.contains($0) }) {
        throw IOSPhoneOperationError(message: "This input may be a verification code or security code; use handoff to give it to the user.")
      }
      try optionalBool("submit")
    case .scroll:
      allowed = ["screen", "id", "direction"]
      _ = try requiredString("screen", limit: 96)
      if parameters["id"] != nil { _ = try integer("id", in: 1...400) }
      guard ["up", "down", "left", "right"].contains(try requiredString("direction", limit: 16)) else {
        throw IOSPhoneOperationError(message: "Invalid scroll direction.")
      }
    case .collect:
      allowed = ["screen", "list", "max_pages", "until"]
      _ = try requiredString("screen", limit: 96); _ = try integer("list", in: 1...400)
      if parameters["max_pages"] != nil { _ = try integer("max_pages", in: 1...30) }
      try optionalString("until", limit: 1024)
    case .key:
      allowed = ["key", "screen"]; try optionalString("screen", limit: 96)
      guard ["home", "back", "notifications"].contains(try requiredString("key", limit: 32)) else {
        throw IOSPhoneOperationError(message: "iOS only supports back, home, notifications; to switch apps, use open.")
      }
    }
    guard Set(parameters.keys).isSubset(of: allowed), parameters["background"] as? Bool != true else {
      throw IOSPhoneOperationError(message: "The parameter contains an unsupported option; iOS does not provide hidden background screen control.")
    }
  }

  var needsTarget: Bool { ![.apps, .open].contains(method) }
  var requiresObservation: Bool { ![.apps, .open, .screen].contains(method) }
  var wantsImage: Bool { parameters["image"] as? Bool == true }
  var detail: Bool { parameters["detail"] as? Bool == true }
  var screen: String? { (parameters["screen"] ?? parameters["observation"]) as? String }
  var text: String? { parameters["text"] as? String }
  var usesClipboard: Bool { method == .type && text?.utf8.contains(where: { $0 >= 128 }) == true }
  var submits: Bool { parameters["submit"] as? Bool == true }
  var pages: Int { parameters["max_pages"] as? Int ?? 10 }

  /// Only the conservative numeric-code heuristic ignores these separators.
  /// The immutable execution text is never normalized or rewritten.
  private static func isNumericSeparator(_ scalar: UnicodeScalar) -> Bool {
    switch scalar.value {
    case 0x002d, 0x2010, 0x2011, 0x2013, 0x2212: return true
    default: return CharacterSet.whitespacesAndNewlines.contains(scalar)
    }
  }

  /// Identifiers are quoted and bounded; input has a complete visible rendering.
  /// Clipboard contents and pairing data are never consulted to build this text.
  func consentDescription(targetLabel: String?) -> String {
    let target = targetLabel.map { "\nTarget from the last observation: \(Self.quotedDisplay($0))" } ?? ""
    switch method {
    case .apps: return "Read the names and package names of launchable apps and send them to this session." + ((parameters["query"] as? String).map { "\nFilter: \(Self.quotedDisplay($0))" } ?? "")
    case .open: return "Open app: \(Self.quotedDisplay(parameters["app"] as? String ?? "")).\nA screen control channel may be established and the screen read after opening; the system accepting a launch does not mean the app is in the foreground."
    case .screen: return "Establish the screen control channel for this task (the system may show a sharing prompt), read one screen, and recognize text on-device. The recognized text" + (wantsImage ? "and labeled screenshot" : "") + " will be sent to this session."
    case .tap: return (parameters["long"] as? Bool == true ? "Long press" : "Tap") + " Screen \(Self.quotedDisplay(screen ?? "")) number \(parameters["id"] as? Int ?? 0)." + target
    case .tapXY: return "Tap screenshot \(Self.quotedDisplay(screen ?? "")) at pixel coordinates (\(parameters["x"] as? Int ?? 0), \(parameters["y"] as? Int ?? 0))."
    case .type:
      let displayedText = Self.quotedDisplay(text ?? "", scalarLimit: nil)
      var message = "On screen \(Self.quotedDisplay(screen ?? "")) number \(parameters["id"] as? Int ?? 0): enter the following full text and replace the original content:\n\(displayedText)" + target
      message += "\n\nDisplay note: consecutive whitespace is shown as a single space; backslash escapes denote raw special characters. Actual input preserves the original text."
      if usesClipboard {
        message += "\n\nWhen using the CoreDevice route to enter non-ASCII text, the clipboard is used temporarily: the original content is kept only in this app's memory and is not sent to the model. After pasting, return to KH Go to restore the original content; if this app terminates before restoration, the saved content will be lost. Restored content is available only on this device."
        message += "\nCoreDevice's background paste cannot verify the source and may paste other content; this time only a fixed status is returned, and the screen-reader text or image after pasting is not sent back. Please verify."
      }
      if submits {
        if usesClipboard {
          message += "\n\nIt also requests pressing Enter/Send. The CoreDevice clipboard path cannot verify the source of the full input text, so it will not automatically dispatch the Enter/Send key; please verify and complete it yourself; the XCTest route still must verify the full focus value before it can continue."
        } else {
          message += "\n\nAlso request pressing Enter/Send. Continue only if a fresh screen read can verify the complete input text; if it can't, hand it off to you."
        }
      }
      return message
    case .scroll:
      return "Scroll once in the \(parameters["direction"] as? String ?? "down") direction, then read the new screen. CoreDevice's numbering represents OCR text boxes; it cannot prove that it is a list." + target
    case .collect:
      return "Around number \(parameters["list"] as? Int ?? 0)'s horizontal position; read at most \(pages) pages and scroll down \(max(0, pages - 1)) times; collect the text and send it to this session. Scrolling changes the interface." + target
    case .key:
      return "Perform one system operation: \(parameters["key"] as? String ?? ""), then read the new screen."
    }
  }

  private func requiredString(_ key: String, limit: Int) throws -> String {
    guard let value = parameters[key] as? String, !value.isEmpty, value.utf8.count <= limit,
      !value.contains("\0") else { throw IOSPhoneOperationError(message: "Parameter \(key) is invalid.") }
    // Non-text strings also reach native consent. They must not inject lines,
    // directional controls or paragraph separators into trusted explanation.
    // The text branch uses the same predicate and preserves its specific error.
    guard key == "text" || !value.unicodeScalars.contains(where: Self.isConsentControl) else {
      throw IOSPhoneOperationError(message: "Parameter \(key) is invalid.")
    }
    return value
  }

  private static func isConsentControl(_ scalar: UnicodeScalar) -> Bool {
    let value = scalar.value
    if isInvisibleConsentScalar(scalar) { return true }
    return value < 0x20 || (0x7f...0x9f).contains(value)
      || [0x061c, 0x200e, 0x200f, 0x2028, 0x2029].contains(value)
      || (0x202a...0x202e).contains(value) || (0x2066...0x2069).contains(value)
  }

  /// Refuse format controls and the explicitly listed blank/annotation ranges
  /// in model arguments. Do not silently remove them from execution values.
  private static func isInvisibleConsentScalar(_ scalar: UnicodeScalar) -> Bool {
    if scalar.properties.generalCategory == .format { return true }
    // Fixed Unicode 17 Cf table plus explicit blank/annotation ranges so older
    // system Unicode tables never turn an invisible format scalar into plain text.
    switch scalar.value {
    case 0x00ad, 0x0600...0x0605, 0x061c, 0x06dd: return true
    case 0x070f, 0x0890...0x0891, 0x08e2, 0x180e: return true
    case 0x200b...0x200f, 0x202a...0x202e, 0x2060...0x2064, 0x2066...0x206f: return true
    case 0x2800, 0x3164, 0xfeff, 0xfff9...0xfffb: return true
    case 0x110bd, 0x110cd, 0x13430...0x1343f, 0x1bca0...0x1bca3: return true
    case 0x1d173...0x1d17a, 0xe0000...0xe007f: return true
    default: return false
    }
  }

  private static func isConsentQuotation(_ scalar: UnicodeScalar) -> Bool {
    if scalar.properties.isQuotationMark { return true }
    // Unicode 17/18 quotation marks, quote-only confusables and ornaments.
    // This is a finite display rule, not a proof about every font or glyph.
    switch scalar.value {
    case 0x0022, 0x0027, 0x0060, 0x00ab: return true
    case 0x00b4, 0x00bb, 0x02b9...0x02be, 0x02c8: return true
    case 0x02ca...0x02cb, 0x02dd, 0x02ee, 0x02f4: return true
    case 0x02f6, 0x0374, 0x0384, 0x055a: return true
    case 0x055d, 0x05d9, 0x05f2...0x05f4, 0x07f4...0x07f5: return true
    case 0x144a, 0x16cc, 0x1cd3, 0x1fbd: return true
    case 0x1fbf, 0x1fef, 0x1ffd...0x1ffe, 0x2018...0x201f: return true
    case 0x2032...0x2037, 0x2039...0x203a, 0x2057, 0x275b...0x2760: return true
    case 0x276e...0x276f, 0x2e42, 0x3003, 0x300c...0x300f: return true
    case 0x301d...0x301f, 0xa78c, 0xfe41...0xfe44, 0xff02: return true
    case 0xff07, 0xff40, 0xff62...0xff63, 0x16f51...0x16f52: return true
    case 0x1f676...0x1f678: return true
    // Retain the 17 set and add the four new quote-only mappings in 18.
    case 0x055b, 0x2cff, 0xa78b, 0x1e94b: return true
    default: return false
    }
  }

  private static func isDefaultIgnorableForDisplay(_ scalar: UnicodeScalar) -> Bool {
    if scalar.properties.isDefaultIgnorableCodePoint { return true }
    switch scalar.value {
    case 0x00ad, 0x034f, 0x061c, 0x115f...0x1160: return true
    case 0x17b4...0x17b5, 0x180b...0x180f, 0x200b...0x200f, 0x202a...0x202e: return true
    case 0x2060...0x206f, 0x3164, 0xfe00...0xfe0f, 0xfeff: return true
    case 0xffa0, 0xfff0...0xfff8, 0x1bca0...0x1bca3, 0x1d173...0x1d17a: return true
    case 0xe0000...0xe0fff: return true
    default: return false
    }
  }

  private static func visibleScalarEscape(_ scalar: UnicodeScalar) -> String {
    let digits = String(scalar.value, radix: 16, uppercase: true)
    if scalar.value <= 0xffff {
      return "\\u" + String(repeating: "0", count: 4 - digits.count) + digits
    }
    return "\\u{" + digits + "}"
  }

  /// Presentation only: the immutable plan retains the full validated value.
  /// OCR may still supply rejected controls: escape them instead of rendering
  /// their layout effects. Ordinary Unicode whitespace is folded for display.
  /// The scalar budget applies to identifiers only; input text is never cut.
  private static func quotedDisplay(_ value: String, scalarLimit: Int? = 80) -> String {
    let scalars = value.unicodeScalars
    var rendered = "\""
    var previousWasWhitespace = false
    for scalar in scalars.prefix(scalarLimit ?? scalars.count) {
      if isConsentControl(scalar) || isDefaultIgnorableForDisplay(scalar) {
        rendered += visibleScalarEscape(scalar)
        previousWasWhitespace = false
        continue
      }
      if scalar.properties.isWhitespace {
        if !previousWasWhitespace { rendered += " " }
        previousWasWhitespace = true
        continue
      }
      previousWasWhitespace = false
      switch scalar.value {
      case 0x22, 0x27, 0x60, 0x5c: rendered += "\\" + String(scalar)
      default:
        if isConsentQuotation(scalar) {
          rendered += visibleScalarEscape(scalar)
        } else {
          rendered += String(scalar)
        }
      }
    }
    if let scalarLimit, scalars.count > scalarLimit { rendered += "…" }
    return rendered + "\""
  }
  private func optionalString(_ key: String, limit: Int) throws {
    if parameters[key] != nil { _ = try requiredString(key, limit: limit) }
  }
  private func optionalBool(_ key: String) throws {
    guard let value = parameters[key] else { return }
    guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
      throw IOSPhoneOperationError(message: "Parameter \(key) must be a boolean.")
    }
  }
  private func integer(_ key: String, in range: ClosedRange<Int>) throws -> Int {
    guard let number = parameters[key] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
      number.doubleValue.isFinite, number.doubleValue.rounded() == number.doubleValue,
      number.doubleValue >= Double(range.lowerBound), number.doubleValue <= Double(range.upperBound) else {
      throw IOSPhoneOperationError(message: "Parameter \(key) must be an integer within range.")
    }
    return number.intValue
  }
}
