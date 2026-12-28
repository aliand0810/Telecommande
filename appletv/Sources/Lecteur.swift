import SwiftUI
import AVKit

/// Lecteur du système : pause, avance et retour avec la télécommande Apple.
struct Lecteur: View {
    let essai: Essai
    @Environment(\.dismiss) private var fermer
    @StateObject private var m = Moteur()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VideoPlayer(player: m.player).ignoresSafeArea()
            if let e = m.erreur {
                VStack(spacing: 22) {
                    Text("Lecture impossible").font(.system(size: 48, weight: .bold))
                    Text(e).font(.system(size: 30)).multilineTextAlignment(.center)
                    Button("Fermer") { fermer() }
                }.padding(60).background(.black.opacity(0.85)).clipShape(RoundedRectangle(cornerRadius: 30))
            }
        }
        .onAppear { m.lance(essai.url) }
        .onDisappear { m.arrete() }
        .onExitCommand { fermer() }
    }
}

@MainActor
final class Moteur: ObservableObject {
    let player = AVPlayer()
    @Published var erreur: String?
    private var suivi: NSKeyValueObservation?

    func lance(_ u: URL) {
        let item = AVPlayerItem(url: u)
        suivi = item.observe(\.status) { [weak self] i, _ in
            guard i.status == .failed else { return }
            let t = i.error?.localizedDescription ?? "Erreur inconnue"
            Task { @MainActor in self?.erreur = t }
        }
        player.replaceCurrentItem(with: item)
        player.play()
    }
    func arrete() { suivi = nil; player.pause(); player.replaceCurrentItem(with: nil) }
}
