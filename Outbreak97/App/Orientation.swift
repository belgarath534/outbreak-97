import UIKit

enum ScreenOrientation: String, CaseIterable {
    case portrait, landscape, auto

    var name: String {
        switch self {
        case .portrait: return "Upright (portrait)"
        case .landscape: return "Sideways (landscape)"
        case .auto: return "Turn with the phone"
        }
    }

    var mask: UIInterfaceOrientationMask {
        switch self {
        case .portrait: return .portrait
        case .landscape: return .landscape
        case .auto: return .allButUpsideDown
        }
    }
}

enum FightOrientation: String, CaseIterable {
    case same, portrait, landscape

    var name: String {
        switch self {
        case .same: return "Same as the rest of the game"
        case .portrait: return "Upright (portrait)"
        case .landscape: return "Sideways (landscape)"
        }
    }
}

/// Keeps the screen in the way the player chose, and turns it when that changes.
enum OrientationLock {
    static var mask: UIInterfaceOrientationMask = .portrait

    static func set(_ new: UIInterfaceOrientationMask) {
        mask = new
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations() }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: new)) { _ in }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationLock.mask
    }
}
