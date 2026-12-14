import Foundation

@main
enum AppCatalogTests {
  static func main() {
    precondition(PhoneRunnerAppCatalog.bundleID(for: "Settings") == "com.apple.Preferences")
    precondition(PhoneRunnerAppCatalog.bundleID(for: "System settings") == "com.apple.Preferences")
    precondition(PhoneRunnerAppCatalog.bundleID(for: "System Settings") == "com.apple.Preferences")
    precondition(PhoneRunnerAppCatalog.bundleID(for: " Settings ") == "com.apple.Preferences")
    precondition(PhoneRunnerAppCatalog.bundleID(for: "com.apple.Preferences") == "com.apple.Preferences")
    let catalog = [["name": "Shopping app", "id": "com.example.shop"]]
    precondition(PhoneRunnerAppCatalog.bundleID(for: "Shopping app", apps: catalog) == "com.example.shop")
    precondition(PhoneRunnerAppCatalog.bundleID(for: "Shopping", apps: catalog) == nil)
    precondition(PhoneRunnerAppCatalog.bundleID(for: "Nonexistent app", apps: catalog) == nil)
    precondition(PhoneRunnerAppCatalog.bundleID(for: "com.example/app") == nil)
    print("9 app-name resolution checks passed")
  }
}
