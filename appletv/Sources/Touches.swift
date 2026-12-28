import SwiftUI

/// Chaque touche reçue s'allume : on sait tout de suite ce que la télécommande envoie à l'application.
struct Touches: View {
    @Environment(\.dismiss) private var fermer
    @FocusState private var pret: Bool
    @State private var vues: Set<String> = []
    @State private var derniere = "Appuie sur une touche"
    private let toutes = ["Haut", "Bas", "Gauche", "Droite", "OK", "Lecture"]

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.07, blue: 0.10).ignoresSafeArea()
            VStack(spacing: 50) {
                Text(derniere).font(.system(size: 64, weight: .bold))
                HStack(spacing: 24) {
                    ForEach(toutes, id: \.self) { t in
                        Text(t).font(.system(size: 32, weight: .semibold))
                            .foregroundColor(vues.contains(t) ? .black : .white)
                            .frame(width: 210, height: 100)
                            .background(vues.contains(t) ? Color.green : Color.white.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                    }
                }
                Text(vues.count == toutes.count ? "Toutes les touches fonctionnent. Retour pour fermer." : "Retour : fermer")
                    .font(.system(size: 30)).foregroundColor(.secondary)
            }
        }
        .focusable()
        .focused($pret)
        .onAppear { pret = true }
        .onMoveCommand { d in
            switch d {
            case .up: note("Haut")
            case .down: note("Bas")
            case .left: note("Gauche")
            case .right: note("Droite")
            @unknown default: break
            }
        }
        .onTapGesture { note("OK") }
        .onPlayPauseCommand { note("Lecture") }
        .onExitCommand { fermer() }
    }
    private func note(_ t: String) { vues.insert(t); derniere = t }
}
