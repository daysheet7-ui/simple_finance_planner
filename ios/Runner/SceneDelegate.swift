import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var privacyOverlayView: UIView?

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    showPrivacyCover()
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    hidePrivacyCover()
  }

  private func showPrivacyCover() {
    guard let window = self.window, privacyOverlayView == nil else { return }

    let cover = UIView(frame: window.bounds)
    cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    cover.backgroundColor = UIColor(red: 0.06, green: 0.64, blue: 0.47, alpha: 1.0)

    let gradient = CAGradientLayer()
    gradient.frame = cover.bounds
    gradient.colors = [
      UIColor(red: 0.08, green: 0.67, blue: 0.50, alpha: 1.0).cgColor,
      UIColor(red: 0.25, green: 0.75, blue: 0.60, alpha: 1.0).cgColor,
      UIColor(red: 0.46, green: 0.85, blue: 0.73, alpha: 1.0).cgColor,
    ]
    gradient.startPoint = CGPoint(x: 0.5, y: 0.0)
    gradient.endPoint = CGPoint(x: 0.5, y: 1.0)
    cover.layer.insertSublayer(gradient, at: 0)

    let stack = UIStackView()
    stack.axis = .vertical
    stack.alignment = .center
    stack.spacing = 4
    stack.translatesAutoresizingMaskIntoConstraints = false

    let titleLabel = UILabel()
    titleLabel.text = "fimo"
    titleLabel.font = UIFont.systemFont(ofSize: 44, weight: .heavy)
    titleLabel.textColor = .white

    let subtitleLabel = UILabel()
    subtitleLabel.text = "by daysheet"
    subtitleLabel.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
    subtitleLabel.textColor = UIColor.white.withAlphaComponent(0.9)

    stack.addArrangedSubview(titleLabel)
    stack.addArrangedSubview(subtitleLabel)
    cover.addSubview(stack)

    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: cover.centerXAnchor),
      stack.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
    ])

    window.addSubview(cover)
    privacyOverlayView = cover
  }

  private func hidePrivacyCover() {
    guard let cover = privacyOverlayView else { return }
    privacyOverlayView = nil
    UIView.animate(
      withDuration: 0.16,
      animations: { cover.alpha = 0 },
      completion: { _ in cover.removeFromSuperview() }
    )
  }
}
