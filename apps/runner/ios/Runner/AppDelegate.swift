import Flutter
import GoogleMaps
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var kernelHost: KernelHost?
  private var keyBridge: KeyBridge?
  private var windowObserver: NSObjectProtocol?

  /// Gives the window the appearance saved last time, Light or Dark, as soon as it exists. The
  /// layers iOS draws before Flutter's first frame, the launch image and the background behind
  /// the app, then match the app and are not in the phone's own mode and switched a moment later
  /// (a black flash on a dark phone with the app set to Light). The Flutter side saves the choice
  /// in a small file; no file or "system" leaves the phone's own appearance.
  private func followSavedAppearance() {
    windowObserver = NotificationCenter.default.addObserver(
      forName: UIWindow.didBecomeKeyNotification, object: nil, queue: .main
    ) { [weak self] note in
      guard let self, let window = note.object as? UIWindow else { return }
      if let token = self.windowObserver { NotificationCenter.default.removeObserver(token) }
      self.windowObserver = nil
      window.overrideUserInterfaceStyle = AppDelegate.savedAppearance()
      window.backgroundColor = .systemBackground
      window.rootViewController?.view.backgroundColor = .systemBackground
    }
  }

  private static func savedAppearance() -> UIUserInterfaceStyle {
    guard
      let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
      let text = try? String(contentsOf: directory.appendingPathComponent("appearance"), encoding: .utf8)
    else { return .unspecified }
    switch text.trimmingCharacters(in: .whitespacesAndNewlines) {
    case "light": return .light
    case "dark": return .dark
    default: return .unspecified
    }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    followSavedAppearance()
    // Lets a project's local notifications show while Zapbird is open.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Decides whether a notification shows while Zapbird is open.
  ///
  /// Flutter hands this question to every plugin with the same answer callback,
  /// and the first answer wins. The runner bundles several notification plugins,
  /// so one that answers "hide" for a notification it did not post would hide a
  /// project's local notification. Every answer given now is collected and the
  /// notification shows if any plugin wants it. A local notification nobody
  /// answers shows as a banner; a push keeps its plugins' choice.
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    var collecting = true
    var answered = false
    var finished = false
    var options: UNNotificationPresentationOptions = []
    let finish: (UNNotificationPresentationOptions) -> Void = { value in
      guard !finished else { return }
      finished = true
      completionHandler(value)
    }
    super.userNotificationCenter(center, willPresent: notification) { value in
      DispatchQueue.main.async {
        if collecting {
          options.formUnion(value)
          answered = true
        } else {
          finish(value)
        }
      }
    }
    // Plugins answer on the main thread; the answers given during this pass
    // are in once the queue has run them.
    DispatchQueue.main.async {
      collecting = false
      if answered {
        finish(options)
        return
      }
      let pushed = notification.request.trigger is UNPushNotificationTrigger
      if pushed {
        // A push plugin may still answer, after its Dart handler ran.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { finish([]) }
      } else {
        finish([.banner, .list, .sound, .badge])
      }
    }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "KernelHost") {
      kernelHost = KernelHost(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "KeyBridge") {
      keyBridge = KeyBridge(messenger: registrar.messenger())
    }
  }
}

/// Lets a project hand the runner a key that a native SDK reads itself.
///
/// Google Maps wants its key from native code, before the first map is made. A project
/// sends it over a channel when it starts, so the key lives in the project and is
/// never part of the app. The runner keeps it only in the SDK's memory.
final class KeyBridge {
  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "dev.zapbird/keys", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "googleMaps" else {
        result(FlutterMethodNotImplemented)
        return
      }
      // Google API keys are letters, digits, "_" and "-" only.
      guard let key = call.arguments as? String,
        key.count >= 20, key.count <= 128,
        key.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil
      else {
        result(FlutterError(code: "invalid_key", message: "Not a Google Maps API key", details: nil))
        return
      }
      result(GMSServices.provideAPIKey(key))
    }
  }
}
