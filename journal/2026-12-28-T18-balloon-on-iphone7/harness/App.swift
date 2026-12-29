import UIKit

/// A light app with two fields: one asks for a dark keyboard, one takes the iPhone's look.
@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  var window: UIWindow?

  func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    let root = UIViewController()
    root.view.backgroundColor = .systemBackground
    for (i, name) in ["Dark keyboard", "Default keyboard"].enumerated() {
      let field = UITextField(frame: CGRect(x: 20, y: 60 + i * 60, width: 335, height: 44))
      field.borderStyle = .roundedRect
      field.placeholder = name
      field.autocorrectionType = .no
      field.keyboardAppearance = i == 0 ? .dark : .default
      root.view.addSubview(field)
    }
    window = UIWindow(frame: UIScreen.main.bounds)
    window?.rootViewController = root
    window?.makeKeyAndVisible()
    return true
  }
}
