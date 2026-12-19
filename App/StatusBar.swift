import UIKit

/// The clock and the battery at the top of the screen belong to the phone, and take their color
/// from light or dark mode. Under the sky that is wrong: light letters on orange cannot be read.
/// So a see-through window lies over the app. It takes no touches and shows nothing; it only says
/// which color the clock should have, or that it should step aside.
@MainActor
enum StatusBar {
    private static var window: UIWindow?

    /// A style, or nil for no clock at all.
    static func set(_ style: UIStatusBarStyle?) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return }
        if window?.windowScene !== scene {
            let over = UIWindow(windowScene: scene)
            over.rootViewController = Holder()
            over.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 1)
            over.backgroundColor = .clear
            over.isUserInteractionEnabled = false
            over.accessibilityElementsHidden = true
            over.isHidden = false
            window = over
        }
        (window?.rootViewController as? Holder)?.show(style)
    }

    private final class Holder: UIViewController {
        private var style = UIStatusBarStyle.default, gone = false

        func show(_ new: UIStatusBarStyle?) {
            guard new != style || gone != (new == nil) else { return }
            gone = new == nil
            if let new { style = new }
            UIView.animate(withDuration: 0.25) { self.setNeedsStatusBarAppearanceUpdate() }
        }

        override func loadView() {
            view = UIView()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }

        override var preferredStatusBarStyle: UIStatusBarStyle { style }
        override var prefersStatusBarHidden: Bool { gone }
        override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .fade }
        override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .all }
    }
}
