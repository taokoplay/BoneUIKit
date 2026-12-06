import BoneUIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        UISceneConfiguration(name: "Reader", sessionRole: session.role)
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = Self.makeRoot()
        self.window = window
        window.makeKeyAndVisible()
    }

    static func makeRoot() -> BoneTabBarController {
        let shelf = BoneNavigationController(rootViewController: ShelfController())
        let covers = BoneNavigationController(rootViewController: CoverController())
        return BoneTabBarController(tabs: [
            ShellTab(id: "shelf", title: "书架", symbol: "books.vertical", root: shelf),
            ShellTab(id: "art", title: "封面", symbol: "photo", root: covers)
        ])
    }
}
