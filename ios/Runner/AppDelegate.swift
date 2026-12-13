import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Notifikasi HP dari flutter_local_notifications juga tampil saat app terbuka.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Kalender bawaan iOS untuk memilih tanggal (lib/core/widgets/date_picker.dart).
    FlutterMethodChannel(
      name: "yukbadmin/pemilih_tanggal",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      guard call.method == "pilih", let args = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      YbDatePickerSheet.present(args, result: result)
    }
  }
}

/// Lembar bawah berisi `UIDatePicker` gaya inline, dengan "Batal" di kiri dan
/// "Selesai" di kanan. Hasilnya [tahun, bulan, tanggal], atau nil kalau batal.
final class YbDatePickerSheet: UIViewController, UIAdaptivePresentationControllerDelegate {
  private let picker = UIDatePicker()
  private var result: FlutterResult?
  private var tint: UIColor?
  private static let calendar = Calendar(identifier: .gregorian)

  static func present(_ args: [String: Any], result: @escaping FlutterResult) {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    guard var top = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
    else {
      result(FlutterError(code: "tanpa_layar", message: "Layar app tidak ditemukan.", details: nil))
      return
    }
    while let next = top.presentedViewController { top = next }

    let content = YbDatePickerSheet()
    content.result = result
    content.title = args["title"] as? String

    func date(_ key: String) -> Date {
      let p = args[key] as? [Int] ?? []
      guard p.count == 3 else { return Date() }
      // Jam 12 siang: aman dari pergeseran hari.
      return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
        ?? Date()
    }
    let picker = content.picker
    picker.datePickerMode = .date
    picker.preferredDatePickerStyle = .inline
    picker.calendar = calendar
    picker.locale = Locale(identifier: "id_ID")
    picker.minimumDate = calendar.startOfDay(for: date("first"))
    picker.maximumDate = date("last")
    picker.date = date("initial")
    if let argb = args["tint"] as? Int {
      let tint = UIColor(
        red: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255,
        blue: CGFloat(argb & 0xFF) / 255, alpha: 1)
      picker.tintColor = tint
      content.tint = tint
    }

    content.navigationItem.leftBarButtonItem = UIBarButtonItem(
      title: "Batal", style: .plain, target: content, action: #selector(cancel))
    content.navigationItem.rightBarButtonItem = UIBarButtonItem(
      title: "Selesai", style: .done, target: content, action: #selector(done))

    let nav = UINavigationController(rootViewController: content)
    // Tombol "Selesai" ikut warna utama app, bukan biru bawaan.
    if let tint = content.tint { nav.view.tintColor = tint }
    nav.overrideUserInterfaceStyle = (args["dark"] as? Bool ?? false) ? .dark : .light
    nav.modalPresentationStyle = .pageSheet
    if let sheet = nav.sheetPresentationController {
      if #available(iOS 16.0, *) {
        sheet.detents = [.custom { min(500, $0.maximumDetentValue) }]
      } else {
        sheet.detents = [.large()]
      }
      sheet.prefersGrabberVisible = true
    }
    nav.presentationController?.delegate = content
    top.present(nav, animated: true)
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    // Digulir kalau layarnya pendek (misalnya HP direbahkan).
    let scroll = UIScrollView()
    scroll.translatesAutoresizingMaskIntoConstraints = false
    picker.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(scroll)
    scroll.addSubview(picker)
    NSLayoutConstraint.activate([
      scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      picker.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
      picker.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
      picker.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
      picker.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
    ])
  }

  private func finish(_ value: Any?) {
    result?(value)
    result = nil
  }

  @objc private func cancel() {
    finish(nil)
    dismiss(animated: true)
  }

  @objc private func done() {
    let c = Self.calendar.dateComponents([.year, .month, .day], from: picker.date)
    finish([c.year!, c.month!, c.day!])
    dismiss(animated: true)
  }

  // Lembar digeser turun sama dengan "Batal".
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish(nil)
  }
}
