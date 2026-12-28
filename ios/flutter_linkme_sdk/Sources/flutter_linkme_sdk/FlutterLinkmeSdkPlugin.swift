import CoreFoundation
import Flutter
import LinkMeKit
import UIKit

public class FlutterLinkmeSdkPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?
  private var unsubscribe: (() -> Void)?
  private var legacyConfigured = false
  private var scopedForPaste = false
  private var pendingURL: URL?
  private lazy var lifecycle = NativeLifecycleBridge(core: LinkMe.shared as AnyObject as? NSObject)

  public static func register(with registrar: FlutterPluginRegistrar) {
    let methodChannel = FlutterMethodChannel(
      name: "flutter_linkme_sdk", binaryMessenger: registrar.messenger())
    let eventChannel = FlutterEventChannel(
      name: "flutter_linkme_sdk/events", binaryMessenger: registrar.messenger())
    let instance = FlutterLinkmeSdkPlugin()
    registrar.addMethodCallDelegate(instance, channel: methodChannel)
    eventChannel.setStreamHandler(instance)
    registrar.addApplicationDelegate(instance)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    lifecycle.detach()
    legacyConfigured = false
    pendingURL = nil
    unsubscribe?()
    unsubscribe = nil
    eventSink = nil
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "configureInstall" || call.method == "recoverAccount" ||
       (call.method == "handlePastedLink" && (call.arguments as? String)?.count == 40) {
      let configure = call.method == "configureInstall"
      let selector = NSSelectorFromString(configure ? "configureInstall:" : "recoverInstallReference:")
      let core = LinkMe.shared as NSObject
      guard core.responds(to:selector) else { result(false); return }
      let args: NSDictionary
      if configure, let config = call.arguments as? NSDictionary {
        args = config
      } else if call.method == "recoverAccount", let details = call.arguments as? NSDictionary,
                let ref = details["reference"] as? String {
        args = ["reference": ref, "method": "account", "crossDevice": details["crossDevice"] as? Bool == true]
      } else if let ref = call.arguments as? String {
        args = ["reference":ref,"method":call.method == "recoverAccount" ? "account" : "code"]
      } else { result(false); return }
      result((core.perform(selector,with:args)?.takeUnretainedValue() as? NSNumber)?.boolValue ?? false)
      return
    }
    if call.method == "lifecycleVersion"  { result(lifecycle.version()); return }
    if call.method == "lifecycle" || call.method == "lifecycleRead" {
      guard let args = call.arguments as? NSDictionary else {
        result(FlutterError(code: "invalid_args", message: "Lifecycle arguments are required", details: nil)); return
      }
      if call.method == "lifecycleRead" {
        // Never call a legacy core that might inspect the clipboard.
        if args["action"] as? String == "claimDeferredIfAvailable" {
          result(FlutterError(code: "unsupported", message: "Use an explicit paste on iOS", details: nil))
          return
        }
        lifecycle.read(args) { result($0) }
      }
      else {
        let reply = lifecycle.control(args)
        if reply["ok"] as? Bool == true {
          if args["action"] as? String == "configure" {
            legacyConfigured = false
            unsubscribe?(); unsubscribe = nil
            if let url = pendingURL { pendingURL = nil; LinkMe.shared.handle(url: url) }
          }
          if args["action"] as? String == "dispose" { legacyConfigured = false; pendingURL = nil }
        }
        result(reply)
      }
      return
    }
    if lifecycle.isActive && ["configure", "getInitialLink", "claimDeferredIfAvailable", "setUserId",
      "setAdvertisingConsent", "track", "setReady"].contains(call.method) {
      result(FlutterError(code: "lifecycle_required", message: "Use the active lifecycle protocol", details: nil)); return
    }
    switch call.method {
    case "configure":
      guard let args = call.arguments as? [String: Any] else {
        result(FlutterError(code: "invalid_args", message: "Invalid arguments", details: nil))
        return
      }
      let baseUrlString = args["baseUrl"] as? String ?? "https://li-nk.me"
      guard let baseUrl = URL(string: baseUrlString) else {
        result(FlutterError(code: "invalid_args", message: "Invalid baseUrl", details: nil))
        return
      }
      let config = LinkMe.Config(
        baseUrl: baseUrl,
        appId: args["appId"] as? String,
        appKey: args["appKey"] as? String,
        enablePasteboard: false,
        sendDeviceInfo: args["sendDeviceInfo"] as? Bool ?? true,
        includeVendorId: args["includeVendorId"] as? Bool ?? true,
        includeAdvertisingId: args["includeAdvertisingId"] as? Bool ?? false,
        debug: args["debug"] as? Bool ?? false
      )
      LinkMe.shared.configure(config: config)
      scopedForPaste = config.appId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
      legacyConfigured = true
      if let url = pendingURL { pendingURL = nil; LinkMe.shared.handle(url: url) }
      // Keep Flutter behavior aligned with Android bridge: process links
      // immediately after configure unless app explicitly re-gates itself.
      LinkMe.shared.setReady()
      result(nil)
    case "getInitialLink":
      LinkMe.shared.getInitialLink { payload in
        DispatchQueue.main.async {
          result(self.dictionary(from: payload))
        }
      }
    case "claimDeferredIfAvailable":
      result(nil)
    case "handlePastedLink":
      // Use the existing direct-claim path even with the pinned pre-paste API core.
      guard legacyConfigured, scopedForPaste, !lifecycle.isActive,
        let cid = call.arguments as? String, (8...64).contains(cid.utf8.count),
        cid.allSatisfy({ $0.isASCII && $0.isHexDigit }),
        let url = URL(string: "https://li-nk.me/?cid=\(cid)")
      else { result(false); return }
      result(LinkMe.shared.handle(url: url))
    case "setUserId":
      guard let args = call.arguments as? [String: Any], args.keys.contains("userId") else {
        result(FlutterError(code: "invalid_args", message: "userId is required (or null to clear)", details: nil))
        return
      }
      let userId = args["userId"] as? String
      if let userId = args["userId"] as? String,
         userId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        result(FlutterError(code: "invalid_args", message: "userId must not be blank", details: nil))
        return
      }
      LinkMe.shared.setUserId(userId)
      result(nil)
    case "setAdvertisingConsent":
      let granted = (call.arguments as? [String: Any])?["granted"] as? Bool ?? false
      LinkMe.shared.setAdvertisingConsent(granted)
      result(nil)
    case "track":
      guard
        let args = call.arguments as? [String: Any],
        let event = args["event"] as? String,
        !event.isEmpty
      else {
        result(FlutterError(code: "invalid_args", message: "event is required", details: nil))
        return
      }
      let props = args["properties"] as? [String: Any]
      LinkMe.shared.track(event: event, props: props)
      result(nil)
    case "setReady":
      LinkMe.shared.setReady()
      result(nil)
    case "debugVisitUrl":
      guard
        let args = call.arguments as? [String: Any],
        let urlString = args["url"] as? String,
        let url = URL(string: urlString)
      else {
        result(
          FlutterError(code: "invalid_args", message: "url is required", details: nil))
        return
      }
      var request = URLRequest(url: url)
      request.httpMethod = "GET"
      request.timeoutInterval = 5
      request.cachePolicy = .reloadIgnoringLocalCacheData
      if let headers = args["headers"] as? [String: String] {
        headers.forEach { key, value in
          request.setValue(value, forHTTPHeaderField: key)
        }
      }
      let session = URLSession(
        configuration: .default,
        delegate: RedirectBlocker.shared,
        delegateQueue: nil
      )
      session.dataTask(with: request) { _, response, error in
        DispatchQueue.main.async {
          if let error {
            result(
              FlutterError(
                code: "debug_visit_failed", message: error.localizedDescription, details: nil))
            return
          }
          let status = (response as? HTTPURLResponse)?.statusCode ?? -1
          result(status)
        }
      }.resume()
    case "openExternalUrl":
      guard
        let args = call.arguments as? [String: Any],
        let raw = args["url"] as? String,
        !raw.isEmpty,
        let url = URL(string: raw)
      else {
        result(
          FlutterError(code: "invalid_args", message: "url is required", details: nil))
        return
      }
      DispatchQueue.main.async {
        UIApplication.shared.open(url, options: [:]) { success in
          if success {
            result(nil)
          } else {
            result(
              FlutterError(
                code: "open_url_failed",
                message: "Unable to open external URL",
                details: raw
              ))
          }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    unsubscribe?()
    lifecycle.stopListening()
    eventSink = events
    if let arguments {
      guard let args = arguments as? [String: Any], let version = args["contractVersion"] as? NSNumber,
        CFGetTypeID(version) != CFBooleanGetTypeID(), version.stringValue == "1" else {
        return FlutterError(code: "invalid_args", message: "Expected lifecycle contractVersion 1", details: nil)
      }
      guard lifecycle.version()["contractVersion"] as? Int == 1 else {
        return FlutterError(code: "unsupported", message: "Native core does not support lifecycle V1", details: nil)
      }
      lifecycle.listen { frame in events(frame) }
      return nil
    }
    unsubscribe = LinkMe.shared.addListener { [weak self] payload in
      self?.emit(payload)
    }
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    lifecycle.stopListening()
    unsubscribe?()
    unsubscribe = nil
    eventSink = nil
    return nil
  }

  private func emit(_ payload: LinkPayload) {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      let map = self.dictionary(from: payload) ?? [:]
      self.eventSink?(map)
    }
  }

  private func receiveURL(_ url: URL) {
    if lifecycle.ownsContext() || legacyConfigured { LinkMe.shared.handle(url: url) }
    else { pendingURL = url }
  }

  private func dictionary(from payload: LinkPayload?) -> [String: Any]? {
    guard let payload else { return nil }
    var dict: [String: Any] = [:]
    // Read optional attribution fields reflectively so the bridge remains
    // source/binary compatible across native artifact versions.
    if let cid: String = payload.optionalField("cid") { dict["cid"] = cid }
    if let linkId = payload.linkId { dict["linkId"] = linkId }
    if let path = payload.path { dict["path"] = path }
    if let params = payload.params { dict["params"] = params }
    if let utm = payload.utm { dict["utm"] = utm }
    if let custom = payload.custom { dict["custom"] = custom }
    if let url = payload.url { dict["url"] = url }
    if let isLinkMe = payload.isLinkMe { dict["isLinkMe"] = isLinkMe }
    if let duplicate: Bool = payload.optionalField("duplicate") { dict["duplicate"] = duplicate }
    if let value: Bool = payload.optionalField("navigationAllowed") { dict["navigationAllowed"] = value }
    if let value: String = payload.optionalField("claimId") { dict["claimId"] = value }
    if let value: String = payload.optionalField("claimMethod") { dict["claimMethod"] = value }
    if let value: String = payload.optionalField("matchConfidence") { dict["matchConfidence"] = value }
    if let value: String = payload.optionalField("attributionStatus") { dict["attributionStatus"] = value }
    if let value: Int = payload.optionalField("contractVersion") { dict["contractVersion"] = value }
    if let value: Int = payload.optionalField("claimPolicyVersion") { dict["claimPolicyVersion"] = value }

    if let forceRedirectWeb = payload.forceRedirectWeb { dict["forceRedirectWeb"] = forceRedirectWeb }
    if let webFallbackUrl = payload.webFallbackUrl { dict["webFallbackUrl"] = webFallbackUrl }
    return dict
  }
}

private extension LinkPayload {
  func optionalField<T>(_ name: String) -> T? {
    Mirror(reflecting: self).children.first(where: { $0.label == name })?.value as? T
  }
}

extension FlutterLinkmeSdkPlugin {
  public func application(
    _ application: UIApplication, continue userActivity: NSUserActivity,
    restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
  ) -> Bool {
    guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
      let url = userActivity.webpageURL else { return false }
    receiveURL(url)
    return true
  }

  public func application(
    _ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    receiveURL(url)
    return true
  }
}

// Prevent following redirects when performing debugVisitUrl so the original
// response code (e.g., 302) is surfaced to the Dart side.
private class RedirectBlocker: NSObject, URLSessionTaskDelegate {
  static let shared = RedirectBlocker()

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}
