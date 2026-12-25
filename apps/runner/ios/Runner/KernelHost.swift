import Flutter
import UIKit

/// Runs a compiled Flutter project, downloaded by the Dart side, in its own
/// Flutter engine and shows it full screen above the runner.
///
/// The project's asset directory holds `kernel_blob.bin`, so this needs a
/// Flutter engine built for debug (JIT). Plugins the runner was built with are
/// registered on the project's engine, so the project can use them.
final class KernelHost: NSObject {
  private let channel: FlutterMethodChannel
  private var engine: FlutterEngine?
  private var controller: FlutterViewController?
  private var currentPath: String?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "dev.zapbird/kernel_host",
      binaryMessenger: messenger
    )
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "launch":
      guard let args = call.arguments as? [String: Any],
        let path = args["path"] as? String
      else {
        result(FlutterError(code: "bad_arguments", message: "path is required", details: nil))
        return
      }
      let present = (args["present"] as? Bool) ?? true
      let force = (args["force"] as? Bool) ?? false
      launch(path: path, present: present, force: force, result: result)
    case "show":
      show(result: result)
    case "close":
      destroy { result(nil) }
    case "showError":
      if let args = call.arguments as? [String: Any], let message = args["message"] as? String {
        showError(message)
      }
      result(nil)
    case "hideError":
      hideError()
      result(nil)
    case "notify":
      if let args = call.arguments as? [String: Any], let message = args["message"] as? String {
        showBanner(message)
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Starts the project in [path]. Asking for the one that already runs does
  /// not restart it unless [force] is set, so leaving and coming back keeps its state. A different
  /// bundle replaces the running project. With [present] false the project
  /// starts without taking over the screen.
  private func launch(path: String, present: Bool, force: Bool, result: @escaping FlutterResult) {
    if !force, engine != nil, controller != nil, currentPath == path {
      if present { show(result: result) } else { result(nil) }
      return
    }
    guard let bundle = Bundle(path: path) else {
      result(FlutterError(code: "no_bundle", message: "Bundle directory missing", details: nil))
      return
    }
    destroy { [weak self] in
      guard let self = self else { return }
      let project = FlutterDartProject(precompiledDartBundle: bundle)
      let engine = FlutterEngine(
        name: "dev.zapbird.project",
        project: project,
        allowHeadlessExecution: true
      )
      guard engine.run() else {
        result(FlutterError(code: "engine_failed", message: "The engine did not start", details: nil))
        return
      }
      GeneratedPluginRegistrant.register(with: engine)
      let controller = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
      controller.modalPresentationStyle = .fullScreen
      self.addCloseButton(to: controller)
      self.engine = engine
      self.controller = controller
      self.currentPath = path
      if present { self.show(result: result) } else { result(nil) }
    }
  }

  /// Brings the running project back on screen.
  private func show(result: @escaping FlutterResult) {
    guard let controller = controller else {
      result(FlutterError(code: "no_project", message: "No project is running", details: nil))
      return
    }
    if controller.presentingViewController != nil || controller.isBeingPresented {
      result(nil)
      return
    }
    guard let presenter = Self.topViewController() else {
      result(FlutterError(code: "no_presenter", message: "No screen to present on", details: nil))
      return
    }
    presenter.present(controller, animated: true) { result(nil) }
  }

  /// Takes the project off screen. It keeps running, so its state and hot
  /// reload continue, and [show] brings it back as it was.
  private func hide() {
    guard let controller = controller, controller.presentingViewController != nil else { return }
    controller.dismiss(animated: true) {
      guard self.controller === controller else { return }
      self.channel.invokeMethod("closed", arguments: nil)
    }
  }

  /// Stops the project and frees its engine.
  private func destroy(completion: @escaping () -> Void) {
    guard let controller = controller else {
      completion()
      return
    }
    let engine = self.engine
    self.controller = nil
    self.engine = nil
    self.currentPath = nil
    self.errorOverlay = nil
    self.banner = nil
    let finish = {
      engine?.destroyContext()
      completion()
    }
    if controller.presentingViewController != nil {
      controller.dismiss(animated: false, completion: finish)
    } else {
      finish()
    }
  }

  private var errorOverlay: UIView?

  /// The compiler's message over the project, until the error is fixed or the
  /// person dismisses it. The project keeps running underneath.
  private func showError(_ message: String) {
    guard let view = controller?.view else { return }
    errorOverlay?.removeFromSuperview()
    let card = UIView()
    card.backgroundColor = UIColor(red: 0.12, green: 0.03, blue: 0.03, alpha: 0.96)
    card.layer.cornerRadius = 12
    card.translatesAutoresizingMaskIntoConstraints = false
    let title = UILabel()
    title.text = "Build failed"
    title.font = UIFont.systemFont(ofSize: 15, weight: .bold)
    title.textColor = UIColor(red: 1.0, green: 0.55, blue: 0.55, alpha: 1)
    title.translatesAutoresizingMaskIntoConstraints = false
    let text = UITextView()
    text.text = message
    text.isEditable = false
    text.backgroundColor = .clear
    text.textColor = .white
    text.font = UIFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    text.translatesAutoresizingMaskIntoConstraints = false
    let hint = UILabel()
    hint.text = "Fix it and save. The app keeps running."
    hint.font = UIFont.systemFont(ofSize: 11)
    hint.textColor = UIColor.white.withAlphaComponent(0.7)
    hint.translatesAutoresizingMaskIntoConstraints = false
    let dismiss = UIButton(type: .system)
    dismiss.setImage(UIImage(systemName: "xmark"), for: .normal)
    dismiss.tintColor = .white
    dismiss.translatesAutoresizingMaskIntoConstraints = false
    dismiss.accessibilityLabel = "Dismiss error"
    dismiss.addAction(UIAction { [weak self] _ in self?.hideError() }, for: .touchUpInside)
    for subview in [title, text, hint, dismiss] { card.addSubview(subview) }
    view.addSubview(card)
    let guide = view.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
      card.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 8),
      card.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -8),
      card.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -8),
      card.heightAnchor.constraint(lessThanOrEqualTo: view.heightAnchor, multiplier: 0.5),
      title.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
      title.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
      dismiss.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
      dismiss.centerYAnchor.constraint(equalTo: title.centerYAnchor),
      dismiss.widthAnchor.constraint(equalToConstant: 28),
      dismiss.heightAnchor.constraint(equalToConstant: 28),
      text.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
      text.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
      text.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
      text.heightAnchor.constraint(greaterThanOrEqualToConstant: 60),
      hint.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
      hint.topAnchor.constraint(equalTo: text.bottomAnchor, constant: 4),
      hint.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10),
    ])
    errorOverlay = card
  }

  private func hideError() {
    errorOverlay?.removeFromSuperview()
    errorOverlay = nil
  }

  private var banner: UILabel?

  /// A short message at the top of the project, gone after a moment.
  private func showBanner(_ message: String) {
    guard let view = controller?.view else { return }
    banner?.removeFromSuperview()
    let label = UILabel()
    label.text = message
    label.numberOfLines = 4
    label.textAlignment = .center
    label.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
    label.textColor = .white
    label.backgroundColor = UIColor.black.withAlphaComponent(0.7)
    label.layer.cornerRadius = 10
    label.layer.masksToBounds = true
    // Failures carry a reason, so leave them up long enough to read.
    let seconds: TimeInterval = message.hasPrefix("Could not") ? 8.0 : 2.0
    label.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(label)
    NSLayoutConstraint.activate([
      label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      label.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
      label.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.92),
    ])
    banner = label
    UIView.animate(withDuration: 0.3, delay: seconds, options: [], animations: {
      label.alpha = 0
    }) { _ in
      label.removeFromSuperview()
      if self.banner === label { self.banner = nil }
    }
  }

  /// A small control to get back to the runner, since the project owns the
  /// whole screen.
  private func addCloseButton(to controller: FlutterViewController) {
    let button = UIButton(type: .system)
    button.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
    button.tintColor = UIColor.white.withAlphaComponent(0.85)
    button.backgroundColor = UIColor.black.withAlphaComponent(0.35)
    button.layer.cornerRadius = 15
    button.translatesAutoresizingMaskIntoConstraints = false
    button.accessibilityLabel = "Close project"
    button.addAction(
      UIAction { [weak self] _ in self?.hide() },
      for: .touchUpInside
    )
    controller.view.addSubview(button)
    NSLayoutConstraint.activate([
      button.widthAnchor.constraint(equalToConstant: 30),
      button.heightAnchor.constraint(equalToConstant: 30),
      button.leadingAnchor.constraint(
        equalTo: controller.view.safeAreaLayoutGuide.leadingAnchor, constant: 8),
      button.topAnchor.constraint(
        equalTo: controller.view.safeAreaLayoutGuide.topAnchor, constant: 4),
    ])
    // Starts the project again from its bundle, losing its state.
    let restart = UIButton(type: .system)
    restart.setImage(UIImage(systemName: "arrow.clockwise.circle.fill"), for: .normal)
    restart.tintColor = UIColor.white.withAlphaComponent(0.85)
    restart.backgroundColor = UIColor.black.withAlphaComponent(0.35)
    restart.layer.cornerRadius = 15
    restart.translatesAutoresizingMaskIntoConstraints = false
    restart.accessibilityLabel = "Restart project"
    restart.addAction(
      UIAction { [weak self] _ in self?.channel.invokeMethod("restart", arguments: nil) },
      for: .touchUpInside
    )
    controller.view.addSubview(restart)
    NSLayoutConstraint.activate([
      restart.widthAnchor.constraint(equalToConstant: 30),
      restart.heightAnchor.constraint(equalToConstant: 30),
      restart.leadingAnchor.constraint(equalTo: button.trailingAnchor, constant: 8),
      restart.topAnchor.constraint(equalTo: button.topAnchor),
    ])
  }

  private static func topViewController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
    var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }
}
