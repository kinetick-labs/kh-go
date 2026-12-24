import SwiftUI
import WidgetKit

/// The extension's live activity bundle (iOS 16.2+).
@main
enum DSHWidgets {
  @MainActor
  static func main() {
    if #available(iOS 16.2, *) {
      DSHWidgetsWithLiveActivity.main()
    }
  }
}

@available(iOS 16.2, *)
struct DSHWidgetsWithLiveActivity: WidgetBundle {
  var body: some Widget {
    DSHLiveActivityWidget()
  }
}
