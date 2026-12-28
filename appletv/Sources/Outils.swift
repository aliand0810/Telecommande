import SwiftUI
import UIKit

@MainActor
final class Reseau: ObservableObject {
    @Published var etat: Bool?
    @Published var texte = "Vérification d'Internet…"

    func verifie() async {
        var q = URLRequest(url: URL(string: "https://aliand0810.github.io/Telecommande/andtv/version.json")!)
        q.timeoutInterval = 12; q.cachePolicy = .reloadIgnoringLocalCacheData
        let t = Date()
        do {
            let (_, r) = try await URLSession.shared.data(for: q)
            let code = (r as? HTTPURLResponse)?.statusCode ?? 0
            etat = code == 200
            texte = code == 200 ? "Internet fonctionne (réponse en \(Int(Date().timeIntervalSince(t) * 1000)) ms)" : "Le serveur répond avec l'erreur \(code)"
        } catch {
            etat = false; texte = "Pas d'accès à Internet : \(error.localizedDescription)"
        }
    }
}

enum Appareil {
    static var modele: String {
        var s = utsname(); uname(&s)
        let id = withUnsafeBytes(of: &s.machine) { b in String(decoding: b.prefix { $0 != 0 }, as: UTF8.self) }
        switch id {
        case "AppleTV5,3": return "Apple TV HD"
        case "AppleTV6,2": return "Apple TV 4K (1re génération)"
        case "AppleTV11,1": return "Apple TV 4K (2e génération)"
        case "AppleTV14,1": return "Apple TV 4K (3e génération)"
        default: return id
        }
    }
    @MainActor static var resume: String {
        let e = UIScreen.main.nativeBounds
        return "\(modele), tvOS \(UIDevice.current.systemVersion), écran \(Int(e.width)) x \(Int(e.height)), version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")"
    }
}
