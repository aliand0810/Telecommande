import UIKit
import AVFoundation

@main
final class App: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { Reserve.menage();
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = Ecran()
        w.makeKeyAndVisible()
        window = w
        return true
    }
}

enum Appareil {
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    static var modele: String {
        var s = utsname(); uname(&s)
        let id = withUnsafeBytes(of: &s.machine) { b in String(decoding: b.prefix { $0 != 0 }, as: UTF8.self) }
        return ["AppleTV5,3": "Apple TV HD", "AppleTV6,2": "Apple TV 4K (1re génération)", "AppleTV11,1": "Apple TV 4K (2e génération)", "AppleTV14,1": "Apple TV 4K (3e génération)"][id] ?? id
    }
}

/// Texte JavaScript sûr à partir d'une valeur quelconque.
func enJS(_ v: Any) -> String {
    guard let d = try? JSONSerialization.data(withJSONObject: [v], options: [.fragmentsAllowed]), let s = String(data: d, encoding: .utf8) else { return "null" }
    return String(s.dropFirst().dropLast())
}
