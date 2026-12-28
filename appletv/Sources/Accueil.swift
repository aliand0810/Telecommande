import SwiftUI

struct Essai: Identifiable, Hashable {
    let id: String
    let titre: String
    let detail: String
    let icone: String
    let url: URL
}

/// Vidéos d'essai : un fichier et un flux découpé, les deux formats qu'utilisera la vraie application.
let essais: [Essai] = [
    Essai(id: "fichier", titre: "Vidéo AND TV", detail: "Fichier MP4, comme un film", icone: "film",
          url: URL(string: "https://aliand0810.github.io/Telecommande/essai/intro.mp4")!),
    Essai(id: "flux", titre: "Flux de test", detail: "Flux HLS, comme une chaîne", icone: "antenna.radiowaves.left.and.right",
          url: URL(string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8")!)
]

struct Accueil: View {
    @StateObject private var reseau = Reseau()
    @State private var lecture: Essai?
    @State private var telecommande = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.07, green: 0.10, blue: 0.15), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 44) {
                HStack(spacing: 26) {
                    Text("A").font(.system(size: 64, weight: .heavy)).foregroundColor(.white)
                        .frame(width: 104, height: 104)
                        .background(LinearGradient(colors: [Color(red: 1, green: 0.21, blue: 0.34), Color(red: 0.76, green: 0, blue: 0.1)], startPoint: .top, endPoint: .bottom))
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("AND TV").font(.system(size: 60, weight: .bold))
                        Text("Application d'essai pour Apple TV").font(.system(size: 30)).foregroundColor(.secondary)
                    }
                }
                HStack(alignment: .top, spacing: 44) {
                    ForEach(essais) { e in
                        Button { lecture = e } label: { Carte(icone: e.icone, titre: e.titre, detail: e.detail) }
                            .buttonStyle(.card)
                    }
                    Button { telecommande = true } label: { Carte(icone: "appletvremote.gen4", titre: "Télécommande", detail: "Essayer chaque touche") }
                        .buttonStyle(.card)
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("Diagnostic").font(.system(size: 34, weight: .semibold))
                    Ligne(ok: true, texte: "L'application est installée et démarre")
                    Ligne(ok: reseau.etat, texte: reseau.texte)
                    Text(Appareil.resume).font(.system(size: 27)).foregroundColor(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task { await reseau.verifie(); lanceAutomatique() }
        .fullScreenCover(item: $lecture) { Lecteur(essai: $0) }
        .fullScreenCover(isPresented: $telecommande) { Touches() }
    }

    /// Sert à la vérification automatique : l'écran demandé s'ouvre tout seul.
    private func lanceAutomatique() {
        let a = ProcessInfo.processInfo.arguments
        if a.contains("-fichier") { lecture = essais[0] }
        if a.contains("-flux") { lecture = essais[1] }
        if a.contains("-touches") { telecommande = true }
    }
}

struct Carte: View {
    let icone: String, titre: String, detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icone).font(.system(size: 70)).foregroundColor(Color(red: 0.56, green: 0.89, blue: 1)).frame(height: 110)
            Text(titre).font(.system(size: 36, weight: .semibold))
            Text(detail).font(.system(size: 26)).foregroundColor(.secondary)
        }
        .padding(32)
        .frame(width: 500, height: 270, alignment: .leading)
    }
}

struct Ligne: View {
    let ok: Bool?
    let texte: String
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: ok == nil ? "clock" : ok! ? "checkmark.circle.fill" : "xmark.octagon.fill")
                .foregroundColor(ok == nil ? .secondary : ok! ? .green : .red)
            Text(texte)
        }.font(.system(size: 30))
    }
}
