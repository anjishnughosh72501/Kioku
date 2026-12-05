import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var privacyOverlay: UIView?

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    guard let window = window, privacyOverlay == nil else { return }

    let blurEffect = UIBlurEffect(style: .systemThickMaterial)
    let blurView = UIVisualEffectView(effect: blurEffect)
    blurView.frame = window.bounds
    blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]

    let label = UILabel()
    label.text = "Kioku"
    label.font = UIFont.preferredFont(forTextStyle: .title2)
    label.textColor = .secondaryLabel
    label.translatesAutoresizingMaskIntoConstraints = false
    blurView.contentView.addSubview(label)
    NSLayoutConstraint.activate([
      label.centerXAnchor.constraint(equalTo: blurView.contentView.centerXAnchor),
      label.centerYAnchor.constraint(equalTo: blurView.contentView.centerYAnchor),
    ])

    window.addSubview(blurView)
    privacyOverlay = blurView
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    privacyOverlay?.removeFromSuperview()
    privacyOverlay = nil
  }
}
