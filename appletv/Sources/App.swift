import SwiftUI
import AVFoundation

@main
struct ANDTVApp: App {
    init() {
        // le son sort sur la télé même si l'appareil est en mode silencieux
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }
    var body: some Scene { WindowGroup { Accueil() } }
}
