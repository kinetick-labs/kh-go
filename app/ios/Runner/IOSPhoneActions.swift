import Foundation
import UIKit
import EventKit
import EventKitUI
import MessageUI
import UserNotifications

struct IOSPhoneRequest: Decodable {
  struct Owner: Decodable { let sessionId: String; let callId: String }
  struct Action: Decodable {
    let kind: String
    let url: String?
    let title: String?
    let text: String?
    let begin: String?
    let end: String?
    let allDay: Bool?
    let location: String?
    let description: String?
    let number: String?
    let destination: String?
    let mode: String?
    // The browser tools.
    let ref: String?
    let epoch: Int?
    let key: String?
    let direction: String?
    let maxBytes: Int?
    // The phone runner's tools.
    let method: String?
    let params: String?
  }
  let v: Int
  let runId: String
  let id: String
  let owner: Owner
  let action: Action
  let expiresAt: Double
}
struct IOSPhoneOutcome {
  let text: String
  let isError: Bool
  /// A JPEG, for a tool whose answer is a picture.
  var image: Data?
  static func failure(_ text: String) -> Self { Self(text: text, isError: true) }
  static func success(_ text: String) -> Self { Self(text: text, isError: false) }
}

@MainActor
final class IOSPhoneApproval: UIViewController, UIScrollViewDelegate {
  private let heading: String
  private let detail: String
  private let allowTitle: String
  private let denyTitle: String
  private let answer: (Bool) -> Void
  private let preview: Data?
  private let notifications: NotificationCenter
  private let mayReveal: @MainActor () -> Bool
  private var contentStack: UIStackView?
  private var headingView: UILabel?
  private var detailView: UITextView?
  private var previewImageView: UIImageView?
  private var decodedPreview: UIImage?
  private var contentVisible = false
  private var lifecycleAllowsContent = true
  init(heading: String = "Allow this phone action?", detail: String, allow: String = "Allow once", deny: String = "Reject",
       preview: Data? = nil, notifications: NotificationCenter = .default,
       mayReveal: (@MainActor () -> Bool)? = nil, answer: @escaping (Bool) -> Void) {
    self.heading = heading; self.detail = detail; self.allowTitle = allow; self.denyTitle = deny; self.answer = answer
    self.preview = preview
    self.notifications = notifications
    self.mayReveal = mayReveal ?? {
      UIApplication.shared.applicationState == .active && UIApplication.shared.isProtectedDataAvailable
    }
    super.init(nibName: nil, bundle: nil)
    modalPresentationStyle = .pageSheet
    isModalInPresentation = true
    // Selector notifications run synchronously on UIKit's lifecycle thread.
    // Do not enqueue a Task/main.async: the app-switcher snapshot may follow
    // immediately after the lifecycle callback returns.
    for name in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification,
                 UIApplication.protectedDataWillBecomeUnavailableNotification] {
      notifications.addObserver(self, selector: #selector(redactContent(_:)), name: name, object: nil)
    }
    for name in [UIApplication.didBecomeActiveNotification, UIApplication.protectedDataDidBecomeAvailableNotification] {
      notifications.addObserver(self, selector: #selector(restoreContentIfActive(_:)), name: name, object: nil)
    }
    for name in [UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification] {
      notifications.addObserver(self, selector: #selector(redactSceneContent(_:)), name: name, object: nil)
    }
    notifications.addObserver(self, selector: #selector(restoreSceneContentIfActive(_:)),
      name: UIScene.didActivateNotification, object: nil)
    // On iOS 9+, selector registration does not require manual removal after
    // deallocation: NotificationCenter cleans stale entries on later delivery.
    // There is no observer block retaining this controller (iOS 15+ target).
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    let title = UILabel()
    title.text = heading
    title.numberOfLines = 0
    title.font = .preferredFont(forTextStyle: .headline)
    headingView = title
    let text = UITextView()
    text.isEditable = false
    text.isSelectable = true
    text.text = detail
    text.font = .preferredFont(forTextStyle: .body)
    detailView = text
    let deny = UIButton(type: .system)
    deny.setTitle(denyTitle, for: .normal)
    deny.addAction(UIAction { [weak self] _ in self?.choose(false) }, for: .touchUpInside)
    let allow = UIButton(type: .system)
    allow.setTitle(allowTitle, for: .normal)
    allow.addAction(UIAction { [weak self] _ in self?.choose(true) }, for: .touchUpInside)
    let buttons = UIStackView(arrangedSubviews: [deny, allow])
    buttons.distribution = .fillEqually
    var rows: [UIView] = [title]
    if let preview, preview.count <= 880 * 1024, let image = UIImage(data: preview) {
      let zoom = UIScrollView()
      let picture = UIImageView(image: image)
      picture.contentMode = .scaleAspectFit
      picture.frame = CGRect(x: 0, y: 0, width: max(1, view.bounds.width - 40), height: 220)
      zoom.addSubview(picture); zoom.contentSize = picture.bounds.size
      zoom.minimumZoomScale = 1; zoom.maximumZoomScale = 8; zoom.delegate = self
      zoom.heightAnchor.constraint(equalToConstant: 220).isActive = true
      zoom.accessibilityLabel = "Labeled screenshot from the last observation; can be zoomed to verify; not a live view"
      decodedPreview = image
      previewImageView = picture; rows.append(zoom)
    }
    rows += [text, buttons]
    let stack = UIStackView(arrangedSubviews: rows)
    stack.axis = .vertical; stack.spacing = 16
    stack.translatesAutoresizingMaskIntoConstraints = false
    contentStack = stack
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
      stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
      buttons.heightAnchor.constraint(equalToConstant: 48),
    ])
    refreshVisibility()
  }
  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    refreshVisibility()
  }
  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    refreshVisibility()
  }
  private var mayShowContentNow: Bool {
    guard mayReveal() else { return false }
    if let scene = viewIfLoaded?.window?.windowScene {
      return scene.activationState == .foregroundActive
    }
    return true
  }
  private func refreshVisibility() { setContentVisible(lifecycleAllowsContent && mayShowContentNow) }
  private func setContentVisible(_ visible: Bool) {
    contentVisible = visible
    guard isViewLoaded else { return }
    UIView.performWithoutAnimation {
      if !visible { view.endEditing(true) }
      contentStack?.isHidden = !visible
      view.accessibilityElementsHidden = !visible
      view.isUserInteractionEnabled = visible
      // Remove sensitive content from the displayed views as well as hiding
      // their common container. The original approved values remain private
      // in this controller for return to the same sheet; this is not erasure.
      headingView?.text = visible ? heading : nil
      detailView?.isSelectable = visible
      detailView?.text = visible ? detail : nil
      previewImageView?.image = visible ? decodedPreview : nil
    }
  }
  private func choose(_ allowed: Bool) {
    guard contentVisible, mayShowContentNow else { setContentVisible(false); return }
    answer(allowed)
  }
  @objc private func redactContent(_ notification: Notification) {
    lifecycleAllowsContent = false
    setContentVisible(false)
  }
  @objc private func restoreContentIfActive(_ notification: Notification) {
    if mayShowContentNow { lifecycleAllowsContent = true }
    refreshVisibility()
  }
  private func concernsThisScene(_ notification: Notification) -> Bool {
    guard let ownScene = viewIfLoaded?.window?.windowScene else { return true }
    return (notification.object as? UIScene) === ownScene
  }
  @objc private func redactSceneContent(_ notification: Notification) {
    guard concernsThisScene(notification) else { return }
    redactContent(notification)
  }
  @objc private func restoreSceneContentIfActive(_ notification: Notification) {
    guard concernsThisScene(notification) else { return }
    restoreContentIfActive(notification)
  }
  func viewForZooming(in scrollView: UIScrollView) -> UIView? { previewImageView }
}

@MainActor
final class IOSPhoneActions: NSObject, EKEventEditViewDelegate, MFMessageComposeViewControllerDelegate {
  private let presenter: () -> UIViewController?
  private var requestId: String?
  private var confirmationID: UUID?
  private var confirmationAnswered = false
  private var modal: UIViewController?
  private var answer: ((IOSPhoneOutcome) -> Void)?
  private var calendarStore: EKEventStore?
  init(presenter: @escaping () -> UIViewController?) { self.presenter = presenter }

  func cancel(_ id: String) {
    guard requestId == id else { return }
    requestId = nil
    confirmationID = nil
    confirmationAnswered = true
    calendarStore = nil
    finish(.failure("The original task was canceled or the engine was replaced; the old confirmation can no longer be executed."))
  }
  private func finish(_ value: IOSPhoneOutcome) {
    let callback = answer
    answer = nil
    let old = modal; modal = nil
    if let old, old.presentingViewController != nil {
      old.dismiss(animated: true) { callback?(value) }
    } else { callback?(value) }
  }
  private func present(_ controller: UIViewController) async -> IOSPhoneOutcome {
    guard let host = presenter(), host.viewIfLoaded?.window != nil, host.presentedViewController == nil else {
      return .failure("The confirmation UI is currently unavailable; please return to KH Go and have the user start over.")
    }
    return await withCheckedContinuation { continuation in
      modal = controller
      answer = { continuation.resume(returning: $0) }
      host.present(controller, animated: true)
    }
  }
  private var foreground: Bool {
    UIApplication.shared.applicationState == .active && UIApplication.shared.isProtectedDataAvailable
  }
  func run(_ request: IOSPhoneRequest, current: @escaping () -> Bool,
           authorize: @escaping () async -> Bool, validate: @escaping () async -> Bool) async -> IOSPhoneOutcome {
    guard foreground, current(), request.expiresAt > Date().timeIntervalSince1970 * 1000 else {
      return .failure("Please unlock and open KH Go first; background or expired actions are not executed.")
    }
    requestId = request.id
    let confirmation = UUID(); confirmationID = confirmation; confirmationAnswered = false
    defer { if confirmationID == confirmation { confirmationID = nil; requestId = nil; calendarStore = nil } }
    let detail: String
    do { detail = try describe(request.action) } catch { return .failure("Invalid phone action parameters or unsupported on iOS.") }
    let controller = IOSPhoneApproval(detail: detail) { [weak self] allowed in
      guard let self, self.requestId == request.id, self.confirmationID == confirmation,
        !self.confirmationAnswered else { return }
      self.confirmationAnswered = true
      self.finish(allowed ? .success("allowed-once") : .failure("The user rejected this step; do not automatically retry the same action."))
    }
    let expiry = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 30_000_000_000)
      guard !Task.isCancelled, let self, self.requestId == request.id, self.modal === controller else { return }
      self.finish(.failure("The user did not choose within the confirmation time; no action was executed."))
    }
    let choice = await present(controller)
    expiry.cancel()
    guard !choice.isError else { return choice }
    // The Node-side invocation must still own this exact request AFTER the real tap.
    guard requestId == request.id, confirmationID == confirmation, current(), foreground, await authorize(),
      requestId == request.id, confirmationID == confirmation, current(), foreground else {
      return .failure("Confirmed that the corresponding original task has ended; no action was performed.")
    }
    return await perform(request.action, id: request.id, validate: validate)
  }
  /// The same real sheet, for a tool that decides what happens after the answer itself.
  func confirm(
    _ request: IOSPhoneRequest, title: String, detail: String, allow: String = "Allow once", deny: String = "Reject",
    waitsForever: Bool = false, preview: Data? = nil
  ) async -> Bool {
    guard foreground else { return false }
    requestId = request.id
    let confirmation = UUID(); confirmationID = confirmation; confirmationAnswered = false
    defer { if confirmationID == confirmation { confirmationID = nil; requestId = nil } }
    let controller = IOSPhoneApproval(heading: title, detail: detail, allow: allow, deny: deny, preview: preview) { [weak self] allowed in
      guard let self, self.requestId == request.id, self.confirmationID == confirmation,
        !self.confirmationAnswered else { return }
      self.confirmationAnswered = true
      self.finish(allowed ? .success("allowed-once") : .failure("declined"))
    }
    let expiry = Task { [weak self] in
      if waitsForever { return }
      try? await Task.sleep(nanoseconds: 30_000_000_000)
      guard !Task.isCancelled, let self, self.requestId == request.id, self.modal === controller else { return }
      self.finish(.failure("timed-out"))
    }
    let choice = await present(controller)
    expiry.cancel()
    return !choice.isError && requestId == request.id && confirmationID == confirmation && foreground
  }
  private func required(_ value: String?, max: Int = 8192) throws -> String {
    guard let value, !value.isEmpty, value.utf8.count <= max, !value.contains("\0") else { throw CocoaError(.coderInvalidValue) }
    return value
  }
  private func safeURL(_ value: String?) throws -> URL {
    guard let url = URL(string: try required(value, max: 2048)),
      ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil,
      url.user == nil, url.password == nil else { throw CocoaError(.coderInvalidValue) }
    return url
  }
  private func phoneNumber(_ value: String?) throws -> String {
    let value = try required(value, max: 100)
    guard value.range(of: #"^[+0-9 ()-]+$"#, options: .regularExpression) != nil,
      value.range(of: "[0-9]", options: .regularExpression) != nil else { throw CocoaError(.coderInvalidValue) }
    return value
  }
  private func date(_ value: String) -> Date? {
    let value = value.replacingOccurrences(of: " ", with: "T")
    if let instant = ISO8601DateFormatter().date(from: value) { return instant }
    for format in ["yyyy-MM-dd'T'HH:mm:ssXXX", "yyyy-MM-dd'T'HH:mmXXX", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd"] {
      let formatter = DateFormatter()
      formatter.locale = Locale(identifier: "en_US_POSIX")
      formatter.calendar = Calendar(identifier: .gregorian)
      formatter.timeZone = .current
      formatter.dateFormat = format
      formatter.isLenient = false
      if let result = formatter.date(from: value) { return result }
    }
    return nil
  }
  private func calendarDates(_ a: IOSPhoneRequest.Action) throws -> (Date, Date, Bool) {
    let beginText = try required(a.begin, max: 100)
    guard let begin = date(beginText) else { throw CocoaError(.coderInvalidValue) }
    let allDay = a.allDay ?? (beginText.count == 10)
    let end: Date
    if let endText = a.end {
      guard let parsed = date(endText) else { throw CocoaError(.coderInvalidValue) }; end = parsed
    } else { end = begin.addingTimeInterval(allDay ? 86400 : 3600) }
    guard end >= begin else { throw CocoaError(.coderInvalidValue) }
    return (begin, end, allDay)
  }
  private func describe(_ a: IOSPhoneRequest.Action) throws -> String {
    switch a.kind {
    case "open": return "Open URL (only asks the system to open it; this does not mean the operation on the page is complete):\n\(try safeURL(a.url).absoluteString)"
    case "clipboard-get": return "Read the current clipboard text and send it to this model session. The clipboard may contain private information; the system may also ask for paste permission."
    case "clipboard-set":
      guard let value = a.text, value.utf8.count <= 8192, !value.contains("\0") else { throw CocoaError(.coderInvalidValue) }
      return "Replace the clipboard with the following full text:\n\(value)"
    case "notify": return "发布本 App 的本地通知：\n标题：\(try required(a.title, max: 256))\n正文：\(try required(a.text))\n点通知只打开 App，不批准其他操作。"
    case "dial": return "Open system dialer confirmation: \(try phoneNumber(a.number))\nThe system may ask to confirm the call again; it is not confirmed automatically."
    case "sms-draft":
      let recipient = try a.number.map { try phoneNumber($0) } ?? "Chosen by user"
      return "Open an SMS draft; the user taps Send in the end:\nRecipient: \(recipient)\nFull text: \(try required(a.text))"
    case "share": return "Open the system share sheet; the user chooses the target and completes sharing:\n\(try required(a.text))"
    case "settings": return "Open the system settings page for the KH Go app; no settings will be changed."
    case "navigate":
      guard ["drive", "walk", "transit"].contains(a.mode ?? "") else { throw CocoaError(.coderInvalidValue) }
      return "Open the route request in Apple Maps for the user to verify the destination and start navigation:\nDestination:\(try required(a.destination, max: 1024))\nMode:\(a.mode!)"
    case "calendar":
      let (begin, end, allDay) = try calendarDates(a)
      if let location = a.location { _ = try required(location, max: 1024) }
      if let description = a.description { _ = try required(description) }
      return "Open the system calendar editor for the user to review and save:\nTitle: \(try required(a.title, max: 256))\nStart: \(begin)\nEnd: \(end)\nAll day: \(allDay)\nLocation: \(a.location ?? "")\nNote: \(a.description ?? "")"
    default: throw CocoaError(.coderInvalidValue)
    }
  }
  private func open(_ url: URL) async -> IOSPhoneOutcome {
    let accepted = await withCheckedContinuation { continuation in
      UIApplication.shared.open(url, options: [:]) { continuation.resume(returning: $0) }
    }
    return accepted ? .success("The system has accepted the open request; this does not mean the operation in the target app has been completed.") : .failure("The system cannot open that target.")
  }
  private func perform(_ a: IOSPhoneRequest.Action, id: String, validate: () async -> Bool) async -> IOSPhoneOutcome {
    do {
      switch a.kind {
      case "open": return await open(try safeURL(a.url))
      case "settings": return await open(URL(string: UIApplication.openSettingsURLString)!)
      case "dial":
        let value = try phoneNumber(a.number).replacingOccurrences(of: "[ ()-]", with: "", options: .regularExpression)
        return await open(URL(string: "tel:" + value)!)
      case "clipboard-set": UIPasteboard.general.string = a.text!; return .success("Written to clipboard.")
      case "clipboard-get":
        let value = UIPasteboard.general.string ?? ""
        guard value.utf8.count <= 8192 else { return .failure("The clipboard exceeds 8192 UTF-8 bytes; it was not sent to the model this time.") }
        return .success(value)
      case "notify":
        let center = UNUserNotificationCenter.current()
        guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else { return .failure("The user has not granted notification permission.") }
        guard requestId == id, foreground, await validate(), requestId == id, foreground else {
          return .failure("The original task was canceled, expired, or the app has gone to the background.")
        }
        let content = UNMutableNotificationContent(); content.title = a.title!; content.body = a.text!
        // No category/action identifiers: a notification tap is navigation, never authority.
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        return .success("A local notification has been submitted; whether it is shown depends on system notification settings.")
      case "navigate":
        var components = URLComponents(string: "https://maps.apple.com/")!
        let flag = ["drive": "d", "walk": "w", "transit": "r"][a.mode!]!
        components.queryItems = [URLQueryItem(name: "daddr", value: a.destination!), URLQueryItem(name: "dirflg", value: flag)]
        return await open(components.url!)
      case "share":
        let controller = UIActivityViewController(activityItems: [a.text!], applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = presenter()?.view
        controller.completionWithItemsHandler = { [weak self, weak controller] _, completed, _, _ in
          guard let self, let controller, self.modal === controller, self.requestId == id else { return }
          self.finish(completed ? .success("The user has completed the system share action.") : .failure("User canceled sharing."))
        }
        return await present(controller)
      case "sms-draft":
        guard MFMessageComposeViewController.canSendText() else { return .failure("This device cannot send text messages right now.") }
        let controller = MFMessageComposeViewController()
        controller.messageComposeDelegate = self; controller.body = a.text!
        controller.recipients = a.number.map { [$0] }
        return await present(controller)
      case "calendar":
        let store = EKEventStore(); calendarStore = store
        if #available(iOS 17.0, *) {
          // iOS 17+ EventKitUI's editor requires no broad calendar access.
        } else {
          let granted = await withCheckedContinuation { continuation in
            store.requestAccess(to: .event) { allowed, _ in continuation.resume(returning: allowed) }
          }
          guard granted else { return .failure("The user didn't grant the calendar permission required by older iOS versions.") }
        }
        guard requestId == id, foreground, await validate(), requestId == id, foreground else {
          return .failure("The original task was canceled, expired, or the app has gone to the background.")
        }
        let (begin, end, allDay) = try calendarDates(a)
        let event = EKEvent(eventStore: store)
        event.title = a.title!; event.startDate = begin; event.endDate = end; event.isAllDay = allDay
        event.location = a.location; event.notes = a.description
        let controller = EKEventEditViewController()
        controller.eventStore = store; controller.event = event; controller.editViewDelegate = self
        return await present(controller)
      default: return .failure("iOS does not support this phone action.")
      }
    } catch { return .failure("The system did not complete the phone action; ask the user to check and do not retry automatically.") }
  }
  func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
    guard modal === controller else { return }
    finish(action == .saved ? .success("The user has saved the event in the system editor.") : .failure("The user canceled the schedule edit."))
  }
  func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
    guard modal === controller else { return }
    finish(result == .sent ? .success("The system reports that the SMS has been sent; delivery is not guaranteed.") : .failure("SMS draft was canceled or sending failed."))
  }
}
