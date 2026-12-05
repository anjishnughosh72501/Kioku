import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    excludeVaultFromBackup()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }

  private func excludeVaultFromBackup() {
    let fm = FileManager.default
    guard let docsUrl = fm.urls(for: .documentDirectory, in: .userDomainMask).first else {
      return
    }
    let kiokuUrl = docsUrl.appendingPathComponent("Kioku", isDirectory: true)
    if !fm.fileExists(atPath: kiokuUrl.path) {
      try? fm.createDirectory(at: kiokuUrl, withIntermediateDirectories: true)
    }
    var mutableUrl = kiokuUrl
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? mutableUrl.setResourceValues(values)
  }
}
