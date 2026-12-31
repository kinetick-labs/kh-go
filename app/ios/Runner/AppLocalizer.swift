import Foundation

enum AppLocalizer {
  private static func lprojName(for code: String) -> String? {
    let lower = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if lower.hasPrefix("zh") { return "zh-Hans" }
    if lower.hasPrefix("ja") { return "ja" }
    if lower.hasPrefix("ru") { return "ru" }
    if lower.hasPrefix("es") { return "es" }
    if lower.hasPrefix("ko") { return "ko" }
    if lower.hasPrefix("en") { return "en" }
    return nil
  }

  private static func loadBundle(_ lproj: String) -> Bundle? {
    guard let path = Bundle.main.path(forResource: lproj, ofType: "lproj") else { return nil }
    return Bundle(path: path)
  }

  private static func bundle(for explicitLocale: String?, followSystem: Bool) -> Bundle? {
    let candidate: String? = explicitLocale
      ?? (followSystem ? nil : UserDefaults.standard.string(forKey: "flutter.app_language"))
    if let candidate, !candidate.isEmpty, candidate != "system" {
      return loadBundle(lprojName(for: candidate) ?? "en")
    }
    for preferred in Locale.preferredLanguages {
      if let lproj = lprojName(for: preferred) {
        return loadBundle(lproj)
      }
    }
    return loadBundle("en")
  }

  static func string(_ key: String, locale: String? = nil, followSystem: Bool = false) -> String {
    guard let bundle = bundle(for: locale, followSystem: followSystem) else { return key }
    return bundle.localizedString(forKey: key, value: key, table: nil)
  }
}
