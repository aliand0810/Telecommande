import UIKit
import AVFoundation
#if canImport(TVVLCKit)
import TVVLCKit
#endif

private final class VueAV: UIView { override class var layerClass: AnyClass { AVPlayerLayer.self }; var couche: AVPlayerLayer { layer as! AVPlayerLayer } }

func trace(_ s: String) { NSLog("%@", "ANDTV " + s) }
struct Piste { let nom: String; let choisie: Bool; let prend: () -> Void }

/// Une vidéo : le lecteur d'Apple d'abord (HLS, MP4), VLC pour le reste (MKV, TS, AVI…) ou si Apple refuse.
@MainActor final class Moteur: NSObject {
    let vue = UIView()
    var etat: ((Etat) -> Void)?
    enum Etat { case charge, joue, pause, fini, rate(String) }
    private let av = VueAV(), dessin = UIView()
    private var player: AVPlayer?, obs: [NSKeyValueObservation] = [], fin: NSObjectProtocol?, garde: Task<Void, Never>?
    private enum Voie { case av(URL), vlc(URL), reserve(URL) }
    private var essais: [Voie] = [], tour = 0, depart = 0.0, parti = false, raison = ""
    private(set) var parVLC = false
    #if canImport(TVVLCKit)
    private var vlc: VLCMediaPlayer?
    #endif
    var enPause = false
    /// prépare une suite sans qu'on l'entende
    var muet = false { didSet { player?.isMuted = muet
        #if canImport(TVVLCKit)
        vlc?.audio?.isMuted = muet
        #endif
    } }
    /// son de la vidéo seule, en pour cent : tvOS ne laisse pas une application régler celui du téléviseur
    var volume = 100 { didSet { volume = max(0, min(100, volume)); player?.volume = Float(volume) / 100
        #if canImport(TVVLCKit)
        vlc?.audio?.volume = Int32(volume)
        #endif
    } }
    var rempli = false { didSet { av.couche.videoGravity = rempli ? .resizeAspectFill : .resizeAspect } }

    override init() {
        super.init(); vue.backgroundColor = .black; vue.clipsToBounds = true
        for v in [av, dessin] { v.frame = vue.bounds; v.autoresizingMask = [.flexibleWidth, .flexibleHeight]; vue.addSubview(v) }
        av.couche.videoGravity = .resizeAspect
    }

    /// les adresses à essayer, dans l'ordre ; vrai = VLC
    static func adresses(_ s: String) -> [(URL, Bool)] {
        var L: [(String, Bool)] = []; let nu = s.components(separatedBy: "?")[0], ext = (nu as NSString).pathExtension.lowercased()
        func remplace(_ p: String, _ t: String) -> String? { let r = nu.replacingOccurrences(of: p, with: t, options: .regularExpression); return r == nu ? nil : r }
        if nu.range(of: "/timeshift/[^/]+/[^/]+/\\d+/[^/]+/\\d+\\.(ts|m3u8)$", options: .regularExpression) != nil {
            let b = (nu as NSString).deletingPathExtension
            L = [(b + ".m3u8", false), (b + ".ts", true)]
            if let r = remplace("^(https?://[^/]+)/timeshift/([^/]+)/([^/]+)/(\\d+)/([^/]+)/(\\d+)\\.\\w+$", "$1/streaming/timeshift.php?username=$2&password=$3&stream=$6&start=$5&duration=$4") { L.append((r, true)) }
        } else if nu.contains("/live/") {
            let b = nu.replacingOccurrences(of: "\\.(m3u8|ts)$", with: "", options: .regularExpression); L = [(b + ".m3u8", false), (b + ".ts", true), (b, true)]
        } else if ["mkv", "avi", "ts", "flv", "wmv", "mpg", "mpeg", "webm", "mpd"].contains(ext) || !s.hasPrefix("http") { L = [(s, true)] }
        else { L = [(s, false), (s, true)] }
        return L.compactMap { x in Pont.adresse(x.0).map { ($0, x.1) } }
    }

    func joue(_ liens: [String], depart d: Double, direct: Bool = false, avance a: Double = 60, presse p: Bool = false, reserve r: Reserve? = nil) {
        arrete(); depart = d; raison = ""; avance = a; presse = p; pretee = r
        let simples = liens.flatMap(Moteur.adresses).map { $0.1 ? Voie.vlc($0.0) : .av($0.0) }
        essais = direct ? liens.filter { $0.hasPrefix("http") }.compactMap { Pont.adresse($0).map { Voie.reserve($0) } } + simples : simples; suivant()
    }

    /* ---- le direct : enregistré d'un côté, rejoué de l'autre avec de l'avance ---- */
    private(set) var direct: Reserve?
    private var pretee: Reserve?, avance = 60.0, presse = false, veille: Task<Void, Never>?, phase = Phase.remplit, depuis = Date(), base = 0.0, repere: Double?, dernier = -1.0, fige = Date(), chutes = 0, refaits: [Date] = []
    private enum Phase { case remplit, joue, reprend }
    /// chaînes qui ont déjà manqué d'images : elles partent avec plus d'avance
    private static var fragiles: Set<String> = []

    /// l'aperçu donne sa réserve au plein écran : même connexion, et l'avance est déjà là
    func cede(pour u: String) -> Reserve? {
        guard let r = direct, r.erreur == nil, Pont.adresse(u) == r.adresse else { return nil }; direct = nil; veille?.cancel(); return r
    }
    private func lanceReserve(_ u: URL) {
        let r: Reserve; if let p = pretee, p.adresse == u { r = p } else { pretee?.arrete(); r = Reserve(u, avance: avance); r.demarre() }; r.secours(essais.compactMap { if case .reserve(let x) = $0 { return x }; return nil }); bouts = []; recT = .distantPast; chT = .distantPast; haut = 0; pretee = nil; direct = r; phase = .remplit; depuis = Date(); chutes = 0; refaits = []; let t = tour
        veille = Task { [weak self] in while !Task.isCancelled { guard let s = self, s.tour == t, s.direct === r else { return }; s.regarde(r); try? await Task.sleep(nanoseconds: 200_000_000) } }
    }
    /// ce qu'il faut d'avance avant de montrer l'image
    private var seuil: Double {
        if avance < 5 { return phase == .remplit ? 2 : 3 }
        if phase == .reprend { return [5.0, 8, 12][min(max(chutes, 1), 3) - 1] }
        return presse ? 3 : min(avance, Moteur.fragiles.contains(direct?.adresse.absoluteString ?? "") ? 16 : 10)
    }
    private func regarde(_ r: Reserve) {
        if let e = r.erreur { raison = e == "non" ? "Format non reconnu" : e; return suivant() }
        let attendu = -depuis.timeIntervalSinceNow, reste = r.total - (phase == .remplit ? r.debut : position)
        switch phase {
        case .remplit:
            if reste >= seuil || attendu > (presse ? 4 : 9) && reste >= 4 { lit(r, de: max(r.debut, r.total - max(avance, 6))) } else if attendu > 30 { raison = "La source met trop de temps à répondre"; suivant() }
        case .joue:
            let p = position; if abs(p - dernier) > 0.05 || enPause { dernier = p; fige = Date(); if !enPause, p > base + 0.1 { commence() } }; r.purge(p - 40)
            /* 1.3 : un autre format commence ici, le lecteur repart dessus */
            if let k = r.rupture(apres: r.numero(base)), p >= r.debut(de: k) - 0.25 || p >= r.debut(de: k) - 1.5 && -fige.timeIntervalSinceNow > 0.4, r.total > r.debut(de: k) + 1 { trace("nouveau format au morceau \(k)"); return lit(r, de: r.debut(de: k) + 0.01) }
            guard !enPause else { bouts = []; return }; veilleSur(r, reste); if p < r.debut - 1 { return refait(r, r.debut) }
            let arret = -fige.timeIntervalSinceNow
            if arret > 0.6, reste < 1.5 { phase = .reprend; depuis = Date(); chutes += 1; Moteur.fragiles.insert(r.adresse.absoluteString); tiens(true); etat?(.charge); trace("réserve vide, chute \(chutes)") }
            else if arret > (parti ? 6 : 12) { refait(r, parti ? p + 0.5 : p) }
        case .reprend:
            if reste >= seuil || attendu > 10 && reste >= 3 { phase = .joue; dernier = -1; fige = Date(); tiens(false); if !enPause { etat?(.joue) } } else if r.silence > 25 { raison = "La chaîne ne répond plus"; suivant() }
        }
    }
    /// La coupure est évitée avant d'arriver : sous 10 s la connexion est rechargée, à 5 s la source suivante prend le relais. L'image, elle, continue sur la réserve.
    private var bouts: [Double] = [], recT = Date.distantPast, chT = Date.distantPast, haut = 0.0
    private func veilleSur(_ r: Reserve, _ reste: Double) {
        let n = Date(), avant = bouts.count >= 20 ? bouts[bouts.count - 20] : reste; bouts.append(reste); if bouts.count > 24 { bouts.removeFirst() }; haut = max(haut, reste)
        guard haut >= 6, avance >= 5 else { return }; let muet = r.silence, pas = max(3.5, Double(r.pas) * 1.4)
        let ch = n.timeIntervalSince(chT); if reste <= 5, muet > pas && ch > 2.8 || avant - reste > 1 && ch > 6, n.timeIntervalSince(recT) > 1.8 || reste < 3.5 { chT = n; if r.bouge(change: true) { trace("réserve \(Int(reste)) s : source suivante"); return } }
        if reste <= (r.pas > 4 ? 14 : 10), muet > pas, n.timeIntervalSince(recT) > 6, n.timeIntervalSince(chT) > 5 { recT = n; r.bouge(change: false); trace("réserve \(Int(reste)) s : connexion rechargée") }
        #if canImport(TVVLCKit)
        if parVLC { return }
        #endif
        /* un léger ralenti, inaudible, laisse le temps à la nouvelle connexion */
        if let q = player, q.rate > 0 { let v: Float = reste < 6 ? 0.95 : reste > 9 ? 1 : q.rate; if abs(q.rate - v) > 0.01 { q.rate = v } }
    }
    private func tiens(_ b: Bool) {
        #if canImport(TVVLCKit)
        if parVLC { if b { vlc?.pause() } else { vlc?.play() }; return }
        #endif
        if b { player?.pause() } else { player?.play() }
    }
    /// le lecteur s'est arrêté alors que la réserve est pleine : on le remplace au même endroit
    private func refait(_ r: Reserve, _ p: Double) {
        refaits = refaits.filter { $0.timeIntervalSinceNow > -60 } + [Date()]; trace("lecteur relancé à \(Int(p)) s"); if refaits.count > 4 { raison = "Image illisible"; return suivant() }; lit(r, de: p, vlc: refaits.count > 2)
    }
    /// l'Apple TV décode H.264 avec AAC ou Dolby ; HEVC en flux continu, MPEG-2 et MP2 passent par VLC
    private func lit(_ r: Reserve, de p: Double, vlc force: Bool = false) {
        coupeLecteurs(); let k = r.numero(p); base = r.debut(de: k); repere = nil; dernier = -1; fige = Date(); phase = .joue; let T = r.types(k); var v = force || T.0 == 0x24 || T.0 != 0 && T.0 != 0x1b || [3, 4, 0x11].contains(T.1); if T.0 == 0, T.1 == 0 { v = false }
        #if !canImport(TVVLCKit)
        v = false
        #endif
        parVLC = v; av.isHidden = v; dessin.isHidden = !v; trace("direct : réserve \(Int(r.total - base)) s, \(v ? "VLC" : "Apple"), image \(r.video), son \(r.son)"); if v { lanceVLC(r.flux(k)) } else { lanceAV(r.liste(k)) }; if enPause { tiens(true) }
    }

    private func suivant() {
        coupe(); guard !essais.isEmpty else { etat?(.rate(raison.isEmpty ? "La source ne répond pas" : raison)); return }
        tour += 1; let t = tour; parti = false; enPause = false; etat?(.charge); let u: URL, v: Bool
        switch essais.removeFirst() { case .reserve(let x): return lanceReserve(x); case .av(let x): (u, v) = (x, false); case .vlc(let x): (u, v) = (x, true) }; pretee?.arrete(); pretee = nil; parVLC = v; av.isHidden = v; dessin.isHidden = !v
        if v { lanceVLC(u) } else { lanceAV(u) }
        garde = Task { [weak self] in try? await Task.sleep(nanoseconds: v ? 25_000_000_000 : 14_000_000_000); guard let s = self, !Task.isCancelled, s.tour == t, !s.parti else { return }; s.raison = "La source met trop de temps à répondre"; s.suivant() }
    }
    private func commence() { guard !parti else { return }; parti = true; garde?.cancel(); etat?(.joue)
        #if canImport(TVVLCKit)
        if parVLC, volume < 100 { vlc?.audio?.volume = Int32(volume) }
        #endif
    }

    private func lanceAV(_ u: URL) {
        let a = AVURLAsset(url: u, options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": "VLC/3.0.20 LibVLC/3.0.20"]]), i = AVPlayerItem(asset: a), p = AVPlayer(playerItem: i), t = tour
        p.isMuted = muet; p.volume = Float(volume) / 100; player = p; av.couche.player = p; if direct != nil { i.preferredForwardBufferDuration = 15; i.automaticallyPreservesTimeOffsetFromLive = false } else if depart > 1 { i.seek(to: CMTime(seconds: depart, preferredTimescale: 600), completionHandler: nil) }
        obs = [i.observe(\.status) { [weak self] i, _ in let f = i.status == .failed, e = i.error?.localizedDescription ?? ""; Task { @MainActor in guard let s = self, s.tour == t, f, s.player === p else { return }; s.raison = e; trace("lecteur Apple : \(e)"); if let r = s.direct { s.refait(r, max(s.base, s.dernier)) } else { s.suivant() } } },
               p.observe(\.timeControlStatus) { [weak self] p, _ in let c = p.timeControlStatus; Task { @MainActor in guard let s = self, s.tour == t else { return }; if s.direct != nil { if c == .playing, s.player === p, s.parti { s.etat?(.joue) } } else if c == .playing { s.commence(); s.etat?(.joue) } else if c == .waitingToPlayAtSpecifiedRate, !s.enPause { s.etat?(.charge) } } }]
        fin = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: i, queue: .main) { [weak self] _ in Task { @MainActor in self?.etat?(.fini) } }
        p.play()
    }
    private func lanceVLC(_ u: URL) {
        #if canImport(TVVLCKit)
        let p = VLCMediaPlayer(); vlc = p; p.drawable = dessin; p.delegate = self
        let m = VLCMedia(url: u); m.addOption(":network-caching=\(direct == nil ? 2500 : 1200)"); m.addOption(":http-user-agent=VLC/3.0.20 LibVLC/3.0.20"); if depart > 1 { m.addOption(":start-time=\(Int(depart))") }
        p.media = m; p.play()
        #else
        raison = "Format non pris en charge"; suivant()
        #endif
    }
    private func coupe() { veille?.cancel(); veille = nil; direct?.arrete(); direct = nil; coupeLecteurs() }
    private func coupeLecteurs() {
        finImage()
        garde?.cancel(); obs = []; if let f = fin { NotificationCenter.default.removeObserver(f); fin = nil }
        player?.pause(); player?.replaceCurrentItem(with: nil); player = nil; av.couche.player = nil
        #if canImport(TVVLCKit)
        if let v = vlc { v.delegate = nil; v.stop(); vlc = nil }
        #endif
    }
    /* ---- mesures, une fois par seconde ---- */
    private(set) var mesure = Mesure(); private var mesT = -1, piste: (tour: Int, debit: Double, video: String, son: String) = (-1, 0, "", "")
    func mesureUneSeconde() {
        if mesT != tour { mesT = tour; mesure = Mesure() }; var m = mesure; defer { mesure = m }
        let i = player?.currentItem, J = i?.accessLog()?.events ?? [], h = Int(hauteur); m.reserve = reserve.map { $0.rounded(.down) } ?? -1; m.but = 0; m.mo = -1; m.appareil = false; m.perdues = -1; m.montrees = 0; m.coupures = -1; var im = "", so = "", ips = 0.0
        if let r = direct { m.ajoute(r.recus); m.besoin = r.debit / 1e6; m.but = max(30, avance); m.mo = Double(r.garde) / 1_048_576; m.coupures = chutes; im = Mesure.ts(r.video); so = Mesure.ts(r.son) }
        #if canImport(TVVLCKit)
        if parVLC, let x = vlc?.media { if direct == nil { m.ajoute(Double(x.numberOfReadBytesOnInput)) }; m.perdues = Int(x.numberOfLostPictures); m.montrees = Int(x.numberOfDisplayedPictures) + m.perdues
            for t in x.tracksInformation as? [[String: Any]] ?? [] { let y = t["type"] as? String ?? "", c = Mesure.code(((t["codec"] as? NSNumber)?.uint32Value ?? 0).byteSwapped); if y == "video", im.isEmpty { im = c } else if y == "audio", so.isEmpty { so = c } } }
        #endif
        if !parVLC, let i {
            if direct == nil { m.appareil = true; m.ajoute(Mesure.recus); m.coupures = J.reduce(0) { $0 + max(0, $1.numberOfStalls) } }
            if !J.isEmpty { m.perdues = J.reduce(0) { $0 + max(0, $1.numberOfDroppedVideoFrames) } }
            ips = Double(i.tracks.map { $0.currentVideoFrameRate }.max() ?? 0)
            if direct == nil { if piste.tour != tour { piste = (tour, 0, "", ""); let t = tour, a = i.asset; Task { [weak self] in var b = 0.0, v = "", s = ""; for p in (try? await a.load(.tracks)) ?? [] { b += Double((try? await p.load(.estimatedDataRate)) ?? 0); let c = ((try? await p.load(.formatDescriptions)) ?? []).first.map { Mesure.code(CMFormatDescriptionGetMediaSubType($0)) } ?? ""; if p.mediaType == .video { v = c } else if p.mediaType == .audio, s.isEmpty { s = c } }; if let z = self, z.tour == t { z.piste = (t, b, v, s) } } }
                m.besoin = (piste.debit > 0 ? piste.debit : max(0, J.last?.indicatedBitrate ?? 0)) / 1e6; im = piste.video; so = piste.son }
        }
        m.puces = [h >= 2000 ? "4K" : h > 0 ? "\(h)p" : "", im, ips > 1 ? Mesure.un(ips).replacingOccurrences(of: ",0", with: "") + " i/s" : "", so].filter { !$0.isEmpty }
        let e = UIScreen.main, R = AVAudioSession.sharedInstance(); var L = [("Moteur", parVLC ? "VLC" : "Lecteur Apple"), ("Écran", "\(Int(e.nativeBounds.width)) × \(Int(e.nativeBounds.height)), \(e.maximumFramesPerSecond) Hz")]
        if let r = direct { L.insert(("Source", r.source.host ?? ""), at: 0); if r.recharges + r.changes > 0 { L.append(("Coupures évitées", "\(r.recharges) recharge\(r.recharges > 1 ? "s" : ""), \(r.changes) source\(r.changes > 1 ? "s" : "")")) } else { L.append(("Reconnexions", "\(r.reprises)")) } }; if let o = R.currentRoute.outputs.first { L.append(("Son", o.portName + (R.outputNumberOfChannels > 0 ? ", \(R.outputNumberOfChannels) canaux" : ""))) }; m.lignes = L
    }

    func arrete() { tour += 1; essais = []; pretee?.arrete(); pretee = nil; coupe() }

    var position: Double {
        if direct != nil {
            #if canImport(TVVLCKit)
            if parVLC { let x = Double(vlc?.time.intValue ?? 0) / 1000; guard x > 0 else { return base }; if let a = repere, abs(x - a - (dernier < 0 ? 0 : dernier - base)) < 30 { return base + x - a }; repere = x - (dernier < 0 ? 0 : dernier - base); return max(base, dernier) }
            #endif
            guard let d = player?.currentItem?.currentDate() else { return dernier < 0 ? base : dernier }; return max(base, d.timeIntervalSince(Reserve.base))
        }
        #if canImport(TVVLCKit)
        if parVLC { return Double(vlc?.time.intValue ?? 0) / 1000 }
        #endif
        let t = player?.currentTime().seconds ?? 0; return t.isFinite ? t : 0
    }
    var duree: Double {
        #if canImport(TVVLCKit)
        if parVLC { return Double(vlc?.media?.length.intValue ?? 0) / 1000 }
        #endif
        let t = player?.currentItem?.duration.seconds ?? 0; return t.isFinite ? t : 0
    }
    /// hauteur réelle de l'image, 0 si inconnue
    var hauteur: CGFloat {
        #if canImport(TVVLCKit)
        if parVLC { return vlc?.videoSize.height ?? 0 }
        #endif
        return player?.currentItem?.presentationSize.height ?? 0
    }
    /* ---- une image de la vidéo, pour y lire le chrono du match ---- */
    private var sortie: AVPlayerItemVideoOutput?, sortieDe: AVPlayerItem?
    #if canImport(TVVLCKit)
    private var photo: (URL, Bool, ([Int]?) -> Void)?
    #endif
    func finImage() { if let o = sortie { sortieDe?.remove(o) }; sortie = nil; sortieDe = nil }
    /// rend les chronos lus, [] s'il n'y en a pas, nil si l'image n'est pas accessible
    func lisImage(bas: Bool, _ fin: @escaping @MainActor ([Int]?) -> Void) {
        #if canImport(TVVLCKit)
        if parVLC { guard let v = vlc, photo == nil else { return fin(nil) }; let u = FileManager.default.temporaryDirectory.appendingPathComponent("chrono-\(Int(Date().timeIntervalSince1970 * 1000)).png"); photo = (u, bas, fin); v.saveVideoSnapshot(at: u.path, withWidth: 1920, andHeight: 1080)
            Task { [weak self] in try? await Task.sleep(nanoseconds: 3_000_000_000); if let s = self, let p = s.photo, p.0 == u { s.photo = nil; try? FileManager.default.removeItem(at: u); p.2(nil) } }; return }
        #endif
        guard let i = player?.currentItem else { return fin(nil) }
        if sortieDe !== i { finImage(); let o = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelBufferWidthKey as String: 1920, kCVPixelBufferHeightKey as String: 1080]); i.add(o); sortie = o; sortieDe = i; return fin([]) }
        guard let b = sortie?.copyPixelBuffer(forItemTime: i.currentTime(), itemTimeForDisplay: nil) else { return fin(nil) }
        DispatchQueue.global(qos: .utility).async { let L = Bande.lis(b, bas: bas); Task { @MainActor in fin(L) } }
    }
    #if canImport(TVVLCKit)
    fileprivate func photoPrise() { guard let (u, bas, fin) = photo else { return }; photo = nil; DispatchQueue.global(qos: .utility).async { let i = UIImage(contentsOfFile: u.path); try? FileManager.default.removeItem(at: u); let L = i.flatMap { Bande.lis($0, bas: bas) }; Task { @MainActor in fin(L) } } }
    #endif
    /// secondes d'image déjà en réserve
    var reserve: Double? { if let r = direct { return max(0, r.total - (phase == .remplit ? r.debut : position)) }; guard !parVLC, let i = player?.currentItem, let r = i.loadedTimeRanges.last?.timeRangeValue else { return nil }; return max(0, r.end.seconds - position) }
    func pause(_ b: Bool) {
        enPause = b
        #if canImport(TVVLCKit)
        if parVLC { if b { vlc?.pause() } else { vlc?.play() }; etat?(b ? .pause : .joue); return }
        #endif
        if b { player?.pause() } else { player?.play() }; etat?(b ? .pause : .joue)
    }
    func va(_ s: Double) {
        #if canImport(TVVLCKit)
        if parVLC { vlc?.time = VLCTime(int: Int32(s * 1000)); return }
        #endif
        player?.seek(to: CMTime(seconds: s, preferredTimescale: 600), toleranceBefore: .init(seconds: 2, preferredTimescale: 600), toleranceAfter: .init(seconds: 2, preferredTimescale: 600))
    }
    func pistes(sousTitres st: Bool) async -> [Piste] {
        #if canImport(TVVLCKit)
        if parVLC, let v = vlc {
            let n = (st ? v.videoSubTitlesNames : v.audioTrackNames) as? [String] ?? [], i = (st ? v.videoSubTitlesIndexes : v.audioTrackIndexes) as? [NSNumber] ?? [], c = st ? v.currentVideoSubTitleIndex : v.currentAudioTrackIndex
            return zip(n, i).map { a, b in Piste(nom: a == "Disable" ? "Aucun" : a, choisie: b.int32Value == c, prend: { [weak v] in if st { v?.currentVideoSubTitleIndex = b.int32Value } else { v?.currentAudioTrackIndex = b.int32Value } }) }
        }
        #endif
        guard let i = player?.currentItem, let g = try? await i.asset.loadMediaSelectionGroup(for: st ? .legible : .audible) else { return [] }
        let c = i.currentMediaSelection.selectedMediaOption(in: g)
        var L = g.options.filter { !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) }.map { o in Piste(nom: o.displayName, choisie: o == c, prend: { [weak i] in i?.select(o, in: g) }) }
        if st { L.insert(Piste(nom: "Aucun", choisie: c == nil, prend: { [weak i] in i?.select(nil, in: g) }), at: 0) }
        return L
    }
}
#if canImport(TVVLCKit)
extension Moteur: VLCMediaPlayerDelegate {
    nonisolated func mediaPlayerStateChanged(_ n: Notification) {
        Task { @MainActor in guard let v = self.vlc, (n.object as? VLCMediaPlayer) === v else { return }
            switch v.state {
            case .error: if let r = self.direct { self.refait(r, self.position); return }; self.raison = "Format illisible ou source fermée"; self.suivant()
            case .ended, .stopped: if let r = self.direct { if self.phase == .joue { self.refait(r, self.position) } } else if self.parti { self.etat?(.fini) } else { self.suivant() }
            default: break } }
    }
    nonisolated func mediaPlayerSnapshot(_ n: Notification) { Task { @MainActor in self.photoPrise() } }
    nonisolated func mediaPlayerTimeChanged(_ n: Notification) { Task { @MainActor in guard let v = self.vlc, (n.object as? VLCMediaPlayer) === v, v.time.intValue > 0, self.direct == nil else { return }; self.commence() } }
}
#endif

/// Le lecteur plein écran, avec son bandeau.
@MainActor final class Lecteur: UIView {
    private(set) var moteur = Moteur()
    var versPage: ((String) -> Void)?, dire: ((String) -> Void)?, ferme: (() -> Void)?, menu: ((Bool) -> Void)?, ordonne: ((String) -> Void)?
    private(set) var info: [String: Any] = [:]
    private let bas = Fondu(), titre = UILabel(), sous = UILabel(), heure = UILabel(), cockpit = Cockpit(), roue = UIActivityIndicatorView(style: .large), alerte = UILabel(), qualite = Plaque(), attente = UILabel()
    private var cache: Task<Void, Never>?, tic: Timer?, prog: [[String: Any]] = [], vise: Double?, saute: Task<Void, Never>?, pas = 0, compte = 0, panne = false, vignette: UIImage?, partie = false, tenu = 0.0, pauseA: Date?, retardP = 0.0
    var direct: Bool { info["dir"] as? Bool ?? false }
    var adresse: String { info["u"] as? String ?? "" }

    override init(frame: CGRect) {
        super.init(frame: frame); backgroundColor = .black
        moteur.vue.frame = bounds; addSubview(moteur.vue); addSubview(bas); addSubview(cockpit); bas.alpha = 0; cockpit.alpha = 0
        for v in [titre, sous, heure, qualite] { bas.addSubview(v) }; addSubview(roue); addSubview(attente)
        attente.font = .monospacedDigitSystemFont(ofSize: 26, weight: .medium); attente.textColor = UIColor(white: 1, alpha: 0.8); attente.textAlignment = .center; addSubview(alerte)
        titre.font = .systemFont(ofSize: 46, weight: .bold); sous.font = .systemFont(ofSize: 29); sous.textColor = UIColor(white: 1, alpha: 0.75); heure.font = .monospacedDigitSystemFont(ofSize: 32, weight: .medium); heure.textAlignment = .right
        for l in [titre, heure] { l.textColor = .white }; roue.color = .white
        alerte.numberOfLines = 0; alerte.textAlignment = .center; alerte.textColor = .white; alerte.font = .systemFont(ofSize: 34, weight: .medium); alerte.backgroundColor = UIColor(white: 0, alpha: 0.75); alerte.layer.cornerRadius = 28; alerte.clipsToBounds = true; alerte.isHidden = true
        moteur.etat = { [weak self] e in self?.change(e) }; bas.insertSubview(tableau, at: 0); tableau.isHidden = true; tableau.contentScaleFactor = min(UIScreen.main.scale, 1.5)
        calage.cale = { [weak self] d, s, dem in self?.cale(d, s, dem) ?? false }; calage.rate = { [weak self] in guard let s = self else { return }; s.dire?(s.calage.pannes > 8 ? "Impossible de lire l'image de cette vidéo : règle le score à la main dans le menu" : "Aucun chrono lisible à l'image pour l'instant") }
    }
    required init?(coder: NSCoder) { nil }
    override func layoutSubviews() {
        super.layoutSubviews(); let w = bounds.width, h = bounds.height
        cockpit.frame = bounds; bas.frame = bounds; cockpit.ech = ech; tableau.ech = ech; roue.center = CGPoint(x: w / 2, y: h / 2); attente.frame = CGRect(x: w / 2 - 250, y: h / 2 + 60, width: 500, height: 36); alerte.frame = CGRect(x: w / 2 - 460, y: h / 2 - 130, width: 920, height: 260)
        /* un match enregistré : le tableau du score prend tout le bas ; sinon, l'écran de lecture */
        tableau.isHidden = !surMatch; if surMatch, cockpit.alpha > 0 { cockpit.alpha = 0; cockpit.dort(); bas.alpha = 1 } else if !surMatch, bas.alpha > 0 { bas.alpha = 0; tableau.dort(); cockpit.alpha = 1; cockpit.ouvre() }; guard surMatch else { return }
        titre.frame = CGRect(x: 96, y: 60, width: w - 560, height: 58); sous.frame = CGRect(x: 96, y: 120, width: w - 560, height: 40); heure.frame = CGRect(x: w - 336, y: 66, width: 240, height: 44); qualite.frame.origin = CGPoint(x: 96, y: 172); tableau.frame = CGRect(x: 0, y: h - tableau.haute, width: w, height: tableau.haute)
    }

    func joue(_ o: [String: Any], reserve r: Reserve? = nil) {
        info = o; prog = []; attente.text = nil; vise = nil; partie = false; pauseA = nil; retardP = 0; panne = false; alerte.isHidden = true; titre.text = (o["no"] as? Int).flatMap { $0 > 0 ? "\($0)   " : nil }.map { $0 + (o["n"] as? String ?? "") } ?? o["n"] as? String; sous.text = nil; vignette = nil; setNeedsLayout()
        if let s = o["logo"] as? String, let u = Pont.adresse(s) { let a = adresse; Task { if let (x, _) = try? await Pont.images.data(from: u), self.adresse == a { self.vignette = UIImage(data: x); self.peint() } } }
        suite?.arrete(); suite?.vue.removeFromSuperview(); suite = nil; decal = 0; rates = 0; rateA = -99; filmT = 0; ruban?.removeFromSuperview(); ruban = nil; film = nil; film0 = nil; tableau.film = nil; dec = []; tout = false; calage.neuf(); dernierF = -1; fixe = (0, Date()); 
        let p = (o["pos"] as? NSNumber)?.doubleValue ?? 0
        if rediff, p / 1000 > 60, relance(p / 1000) { sous.text = "Reprise à \(temps(place))" } else { lance(o, p / 1000, r) }
        montre(); tic?.invalidate(); tic = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.seconde() } }
        UIApplication.shared.isIdleTimerDisabled = true
    }
    private func lance(_ o: [String: Any], _ p: Double, _ r: Reserve?) {
        moteur.joue([adresse] + (o["a"] as? [String] ?? []).filter { $0 != adresse }, depart: p, direct: direct, avance: (o["av"] as? NSNumber)?.doubleValue ?? 60, reserve: r); if p > 1 { sous.text = "Reprise à \(temps(p))" }
    }

    /* ---- rediffusion : elle va jusqu'au bout, même si le serveur coupe en route ---- */
    private var decal = 0.0, suite: Moteur?, suiteDecal = 0.0, suitePrete = false, rates = 0, rateA = -99.0, fixe = (0.0, Date())
    private func nb(_ k: String) -> Double { (info[k] as? NSNumber)?.doubleValue ?? 0 }
    /// un programme enregistré dont on connaît le début et la fin
    var rediff: Bool { !direct && nb("rs") > 0 && nb("re") > nb("rs") }
    /// place et durée dans le programme (ou dans le film)
    var place: Double { rediff ? nb("ro") / 1000 + decal + moteur.position : moteur.position }
    var total: Double { rediff ? (nb("re") - nb("rs")) / 1000 : moteur.duree }
    private var longueur: Double { let t = total - nb("ro") / 1000, d = nb("rd") / 1000; return d > 0 ? min(d, t) : t }
    private func manque(_ s: Double) -> Bool { rediff && longueur - s > 90 && !(nb("re") > Date().timeIntervalSince1970 * 1000 && nb("rd") == 0) }
    /// redemande l'enregistrement à partir de la minute s
    private func relance(_ s: Double) -> Bool { let m = max(Int(-nb("ro") / 60000), Int(s / 60)); guard let u = Rediff.decale(adresse, m) else { return false }; suite?.arrete(); suite?.vue.removeFromSuperview(); suite = nil; decal = Double(m) * 60; let r = s - decal; fixe = (0, Date()); moteur.joue([u], depart: r > 2 ? r : 0); trace("rediffusion reprise à \(Int(s)) s"); return true }
    private func reprend() -> Bool {
        let s = decal + max(moteur.position, fixe.0); guard manque(s) else { return false }; if abs(s - rateA) > 45 { rates = 0 }; rateA = s; rates += 1; guard rates < 6 else { return false }
        let n = rates; roue.startAnimating(); if n == 1 { return relance(max(0, s - 2)) }; Task { try? await Task.sleep(nanoseconds: UInt64(n) * 1_200_000_000); if self.rates == n, !self.relance(max(0, s - 2)) { self.panne = true } }; return true
    }
    /// la suite est prête derrière l'image avant que le morceau reçu ne se termine
    private func prepare() {
        guard rediff, !moteur.enPause else { return }; let t = moteur.duree, p = moteur.position
        if let q = suite { if suitePrete, t > 0, t - p < 0.6 { bascule(q) }; return }
        guard t > 60, t - p < 25, t - p > 4, manque(decal + t), let u = Rediff.decale(adresse, Int((decal + t) / 60)) else { return }
        let q = Moteur(), r = (decal + t).truncatingRemainder(dividingBy: 60); suite = q; suiteDecal = decal + t - r; suitePrete = false; q.volume = moteur.volume; q.muet = true; q.vue.frame = moteur.vue.frame; insertSubview(q.vue, at: 0)
        q.etat = { [weak self, weak q] e in guard let s = self, let q, s.suite === q else { return }; switch e { case .joue: if !s.suitePrete { s.suitePrete = true; q.pause(true) }; case .rate, .fini: q.arrete(); q.vue.removeFromSuperview(); s.suite = nil; default: break } }; q.joue([u], depart: r > 1 ? r : 0)
    }
    private func bascule(_ q: Moteur) {
        let v = moteur; v.etat = nil; q.vue.frame = v.vue.frame; q.rempli = v.rempli; moteur = q; suite = nil; decal = suiteDecal; fixe = (0, Date()); q.etat = { [weak self] e in self?.change(e) }; q.muet = false; q.pause(false); v.arrete(); v.vue.removeFromSuperview(); trace("rediffusion : suite enchaînée")
    }

    /* ---- le score suit l'image ---- */
    private let tableau = Tableau(), calage = Calage(); private var film: FilmMatch?, film0: FilmMatch?, dec: [Double?] = [], filmT = 0, dernierF = -1.0
    private(set) var tout = false
    /// taille des textes du match : 0 normale, 1 grande, 2 très grande
    private(set) var texte = UserDefaults.standard.integer(forKey: "matchTexte")
    private var ech: CGFloat { film == nil ? 1 : texte == 2 ? 1.4 : texte == 1 ? 1.2 : 1 }
    func regleTexte(_ n: Int) { texte = max(0, min(2, n)); UserDefaults.standard.set(texte, forKey: "matchTexte"); setNeedsLayout(); layoutIfNeeded(); montre(8) }
    /// un film de match est là : en direct il n'apparaît qu'une fois réglé sur l'image
    var surMatch: Bool { film != nil && !direct }
    var filmLa: Bool { film != nil }
    var filmJson: [String: Any]? { film?.json }
    private var regle: Bool { dec.contains { $0 != nil } }
    /// place de l'image dans le film ; en direct, l'heure qu'il est
    private var placeF: Double { direct ? Date().timeIntervalSince1970 : place }
    func film(_ j: String) {
        guard let f = FilmMatch(j) else { if j.contains("\"fin\":1") { filmT = 99999 }; return }; guard f.cle == adresse, f.vif == direct else { return }; let neuf = film0 == nil; film0 = f; if dec.count != f.periodes.count { dec = (0..<f.periodes.count).map { $0 < dec.count ? dec[$0] : nil } }; pose(); if neuf { dernierF = -1; dis(); setNeedsLayout(); layoutIfNeeded(); if la { tableau.ouvre() }; peint() }
        for u in [f.a.logo, f.b.logo] where !u.isEmpty && tableau.logos[u] == nil { if let x = Pont.adresse(u) { Task { if let (d, _) = try? await Pont.images.data(from: x), let i = UIImage(data: d) { self.tableau.logos[u] = i; self.peint() } } } }
    }
    private func pose() { film = film0?.applique(dec); tableau.film = film }
    /// la fiche du match suit les mêmes réglages
    private func dis() { let d = dec.map { $0.map { String(Int($0 * 1000)) } ?? "null" }.joined(separator: ","); versPage?("window.__filmCale&&__filmCale(\(enJS(adresse)),[\(d)],\(tout ? 1 : 0))") }
    private func cale(_ d: Double, _ sec: Int, _ demande: Bool) -> Bool {
        guard let f0 = film0, let f = film, let r = f0.trouve(d, sec, regle: f), r.i < dec.count else { return false }; let demande = demande || ruban != nil; ruban?.removeFromSuperview(); ruban = nil; dec[r.i] = r.d; pose(); dernierF = -1; dis(); let s = Int(abs(r.saut)); trace("chrono lu \(sec / 60):\(String(format: "%02d", sec % 60)), score recalé de \(s) s")
        if demande || s >= 5 { dire?("Chrono de l'image : \(sec / 60):\(String(format: "%02d", sec % 60))" + (s < 2 ? ", déjà bien réglé" : ". Score recalé de " + (s >= 60 ? "\(s / 60) min \(s % 60) s" : "\(s) s"))) }; peint(); return true
    }
    func chercheChrono() { guard film != nil else { return }; dire?("Lecture du chrono à l'image…"); calage.force() }
    /* ---- la bande à faire glisser ---- */
    private var ruban: Ruban?, rubanI = 0, avantR: [Double?] = [], crans = 0
    var rubanLa: Bool { ruban != nil }
    private var periodeR: Int { guard let f = film else { return 0 }; let L = f.periodes.indices.filter { f.periodes[$0].m0 != -2 }; return L.last { f.periodes[$0].t <= placeF } ?? L.first ?? 0 }
    /// ce que devrait indiquer le chrono de l'image, en secondes
    var chrono: Double? { guard let f = film, !f.periodes.isEmpty else { return nil }; let p = f.periodes[ruban == nil ? periodeR : rubanI]; return p.m0 >= 0 ? Double(p.m0 * 60) + placeF - p.t : nil }
    func ouvreRuban() {
        guard let f = film, !f.periodes.isEmpty, ruban == nil else { return }; rubanI = periodeR; avantR = dec; crans = 0; calage.force(demande: false); cacheBandeau(); let r = Ruban(.init(x: placeF, film: f, i: rubanI), large: bounds.width, y: bounds.height - Ruban.H); addSubview(r); ruban = r; r.alpha = 0; UIView.animate(withDuration: 0.25) { r.alpha = 1 }
        Task { [weak self, weak r] in while let s = self, let r, s.ruban === r { s.peintRuban(); try? await Task.sleep(nanoseconds: 200_000_000) } }
    }
    private func peintRuban() { guard let r = ruban, let f = film, rubanI < f.periodes.count, rubanI < dec.count else { return }; r.vue = .init(x: placeF, film: f, i: rubanI, deca: -(dec[rubanI] ?? 0), lu: calage.vu, tout: tout) }
    func fermeRuban(garde: Bool) { guard let r = ruban else { return }; ruban = nil; r.removeFromSuperview(); if !garde { dec = avantR; pose() }; dernierF = -1; dis(); peint(); dire?(garde && regle ? "Score calé sur l'image" : "Réglage annulé") }
    /// s > 0 : le chrono avance. La période en cours et les suivantes bougent ensemble.
    func glisse(_ s: Double) {
        guard film0 != nil, !dec.isEmpty else { return }; let i = min(ruban == nil ? periodeR : rubanI, dec.count - 1); var der = dec.compactMap { $0 }.first ?? 0, un = dec.contains { $0 != nil }; let plein = dec.map { x -> Double in if let x { der = x }; return der }
        for k in dec.indices { if k >= i || !un { dec[k] = plein[k] - s } }; un = true; pose(); dernierF = -1; ruban?.bouge(s > 0 ? 1 : -1); peintRuban(); if ruban == nil { dis(); peint() }
    }
    func changePeriode(_ s: Int) {
        guard let f0 = film0, let f = film else { return }; let i = ruban == nil ? periodeR : rubanI; var k = i + s; while k >= 0, k < f0.periodes.count { if f0.periodes[k].m0 != -2 { let e = max(0, min(placeF - f.periodes[i].t, 3600)), n = placeF - e - f0.periodes[k].t; for q in k..<dec.count { dec[q] = n }; rubanI = k; pose(); dernierF = -1; peintRuban(); if ruban == nil { dis(); peint() }; return }; k += s }
    }
    func montreResultat(_ b: Bool, barre: Bool = true) { guard surMatch else { return }; tout = b; dis(); if barre { montre() }; dire?(b ? "Résultat affiché" : "Le score suit l'image") }
    private func suisFilm() {
        guard rediff || direct else { return }; if direct { if filmT % 25 == 6 { versPage?("window.__filmTv&&__filmTv()") }; filmT += filmT < 90000 ? 1 : 0 } else if film == nil { if filmT % 20 == 2, filmT < 130 { versPage?("window.__filmTv&&__filmTv()") }; filmT += 1 }; guard let f = film else { return }
        let x = placeF; if dernierF >= 0, abs(x - dernierF) > 8 { calage.saut() }; if !roue.isAnimating, !panne { calage.regarde(moteur) { [weak self] in self?.placeF ?? 0 } }
        if !tout, !direct || regle, dernierF >= 0, x > dernierF, x - dernierF < 4, let q = f.faits.last(where: { $0.t > dernierF && $0.t <= x && ["but", "ro", "per"].contains($0.genre) }), moteur.vue.frame.width > bounds.width * 0.9 { subviews.filter { $0 is CarteBut }.forEach { $0.removeFromSuperview() }; addSubview(CarteBut(f, q, tableau.logos, large: bounds.width, y: la ? (ech > 1 ? 168 : 210) : bounds.height - 100 - 170 * ech, ech: la ? 1 : ech)) }; dernierF = x
    }
    func arrete() { note(); tic?.invalidate(); tic = nil; cache?.cancel(); saute?.cancel(); suite?.arrete(); moteur.arrete(); UIApplication.shared.isIdleTimerDisabled = false; versPage?("__lecteur('ferme')") }
    func programme(_ u: String, _ L: [[String: Any]]) { guard u == adresse else { return }; prog = L; peint() }
    /// pour le téléphone
    var resume: [String: Any] {
        var o: [String: Any] = ["n": info["n"] as? String ?? "", "logo": info["logo"] as? String ?? "", "dir": direct, "pause": moteur.enPause, "pos": Int(place), "dur": Int(total), "h": Int(moteur.hauteur), "charge": roue.isAnimating, "panne": panne, "texte": texte]
        if let f = film, !direct || regle { let s = f.a(tout ? total : placeF); o["film"] = ["a": f.a.nom, "b": f.b.nom, "la": f.a.logo, "lb": f.b.logo, "s": s.periode == "Avant-match" ? "–" : "\(s.a) – \(s.b)", "m": tout ? "Résultat final" : [s.minute, s.periode].filter { !$0.isEmpty }.joined(separator: ", "), "tout": tout] }; o["match"] = film != nil; if let f = film { o["fv"] = f.marque; o["x"] = Int(placeF * 1000) }; if let c = chrono { o["chrono"] = Int(c) }; if let v = calage.vu { o["lu"] = v }; o["cale"] = regle
        if let r = moteur.reserve, moteur.direct != nil { o["reserve"] = Int(r) }; if direct { o["pos"] = 0; o["dur"] = 0; o["prog"] = prog.prefix(2).map { ["s": $0["s"] ?? 0, "e": $0["e"] ?? 0, "t": $0["t"] ?? ""] } }; return o
    }
    /// depuis la fiche du match : le saut se fait sans ramener la barre par-dessus
    func moment(_ s: Double) { vaA(s); cacheBandeau() }
    func vaA(_ s: Double) {
        guard !direct, total > 0 else { return }; let x = min(total - 5, max(0, s)); dernierF = -1
        if rediff { let l = x - nb("ro") / 1000 - decal, d = moteur.duree; if l < 0 || d <= 0 || l > d - 3 || moteur.parVLC { rates = 0; if relance(x - nb("ro") / 1000) { montre(); return } }; moteur.va(max(0, l)) } else { moteur.va(x) }; montre()
    }
    func refuse(_ s: String) { alerte.text = "Ce titre n'est pas permis pour ce profil\n\(s)"; alerte.isHidden = false; roue.stopAnimating() }

    private func change(_ e: Moteur.Etat) {
        switch e {
        case .charge: roue.startAnimating()
        case .joue: roue.stopAnimating(); attente.text = nil; alerte.isHidden = true; if let p = pauseA { if moteur.direct == nil { retardP += -p.timeIntervalSinceNow }; pauseA = nil }; if !partie || la { montre() }; partie = true
        case .pause: roue.stopAnimating(); if pauseA == nil { pauseA = Date() }; montre()
        case .fini: if let q = suite, suitePrete { bascule(q); return }; if reprend() { return }; note(fin: true); if direct { moteur.joue([adresse] + (info["a"] as? [String] ?? []).filter { $0 != adresse }, depart: 0, direct: true, avance: (info["av"] as? NSNumber)?.doubleValue ?? 60) } else { versPage?("__lecteur('fin')") }
        case .rate(let s): if reprend() { return }; roue.stopAnimating(); attente.text = nil; panne = true; alerte.text = "Lecture impossible\n\(s)\nOK : réessayer    Retour : fermer"; alerte.isHidden = false
        }
        peint()
    }
    /* ---- panneau des mesures ---- */
    private var mesures: PanneauMesures?
    var mesuresLa: Bool { mesures != nil }
    func montreMesures(_ b: Bool) {
        if !b { let p = mesures; mesures = nil; UIView.animate(withDuration: 0.2, animations: { p?.alpha = 0 }) { _ in p?.removeFromSuperview() }; return }
        guard mesures == nil else { return }; let p = PanneauMesures(hauteur: bounds.height, largeur: bounds.width); addSubview(p); mesures = p; p.maj(moteur.mesure)
    }
    private func seconde() { moteur.mesureUneSeconde(); mesures?.maj(moteur.mesure); compte += 1; prepare(); suisFilm(); fige(); peint(); if compte % 5 == 0 { note() } else if !moteur.enPause { versPage?("__lecteur('pos',\(Int((rediff ? decal + moteur.position : moteur.position) * 1000)),0)") } }
    private func note(fin: Bool = false) { let t = rediff ? longueur : moteur.duree, p = rediff ? decal + moteur.position : moteur.position; guard !direct, t > 60, p > 0 || fin else { return }; versPage?("__lecteur('pos',\(Int((fin ? t : p) * 1000)),\(Int(t * 1000)))") }
    /// une rediffusion muette depuis 12 s : on redemande la suite
    private func fige() { guard rediff, !moteur.enPause, !panne else { fixe.1 = Date(); return }; let p = moteur.position; if abs(p - fixe.0) > 0.2 { fixe = (p, Date()) } else if p > 1, fixe.1.timeIntervalSinceNow < -12 { fixe.1 = Date(); _ = reprend() } }

    private func temps(_ s: Double) -> String { let n = max(0, Int(s)); return n >= 3600 ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) : String(format: "%d:%02d", n / 60, n % 60) }
    private static let hm: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
    private func peint() {
        if surMatch { let t = total; heure.text = Lecteur.hm.string(from: Date()); var n = [String](); if let r = moteur.reserve { n.append(r >= 60 ? "Réserve \(Int(r) / 60) min" : "Réserve \(Int(r)) s") }; tableau.maj(.init(x: place, dur: t, vise: vise, tout: tout, pause: moteur.enPause, charge: roue.isAnimating, tech: n.joined(), logos: tableau.logos.count)); qualite.montre(moteur.hauteur); return }
        if direct { attente.text = moteur.reserve.map { roue.isAnimating ? "Réserve \(Int($0)) s" : "" } }; guard la else { return }; cockpit.maj(vueC())
    }
    /// ce que montre l'écran de lecture
    private func vueC() -> Cockpit.Vue {
        let m = Date().timeIntervalSince1970, h = { (s: Double) in Lecteur.hm.string(from: Date(timeIntervalSince1970: s)) }, nom = info["n"] as? String ?? "", H = Int(moteur.hauteur), q = H >= 2000 ? "4K" : H > 0 ? "\(H)p" : "", res = moteur.reserve.map { $0 >= 60 ? "réserve \(Int($0) / 60) min" : "réserve \(Int($0)) s" } ?? "", tech = [q, res].filter { !$0.isEmpty }.joined(separator: ", ")
        var v = Cockpit.Vue(); v.pause = moteur.enPause; v.charge = roue.isAnimating; v.image = vignette; v.sigle = nom.split(whereSeparator: { " |:-".contains($0) }).filter { !["HD", "FHD", "UHD", "4K", "SD", "FR"].contains($0.uppercased()) }.prefix(3).compactMap { $0.first.map { String($0).uppercased() } }.joined()
        guard direct else {
            let p = place, t = total, i = info["i"] as? Int ?? 0, n = info["nb"] as? Int ?? 0; v.direct = info["rep"] as? Bool ?? false; v.titre = nom; v.pos = p; v.dur = t; v.vise = vise; v.etat = v.charge ? "Chargement" : v.pause ? "En pause" : v.direct ? "Rediffusion" : n > 1 && adresse.contains("/series/") ? "Épisode \(i + 1) sur \(n)" : "Lecture"; v.sous = [v.direct && nb("rs") > 0 ? "Diffusé à " + h(nb("rs") / 1000) : "", q].filter { !$0.isEmpty }.joined(separator: ", "); v.gauche = temps(p)
            if t > 0 { v.droite = "reste " + temps(t - p) + ", fin à " + h(m + t - p) }; v.aide = vise == nil ? "◀ ▶  avancer      OK  \(v.pause ? "lecture" : "pause")      ▼  masquer" : "▲ ▼  10 min      OK  valider"; return v
        }
        v.direct = true; let ret = moteur.direct != nil ? moteur.reserve ?? 0 : retardP + (pauseA.map { -$0.timeIntervalSinceNow } ?? 0); v.etat = v.charge ? "Chargement" : v.pause ? "En pause" + (pauseA.map { " depuis " + court(-$0.timeIntervalSinceNow) } ?? "") : ret > 90 ? "En direct, avec \(court(ret)) de retard" : "En direct"
        let L = prog.compactMap { p -> (Double, Double, String, String)? in guard let s = (p["s"] as? NSNumber)?.doubleValue, let e = (p["e"] as? NSNumber)?.doubleValue, e > s else { return nil }; return (s / 1000, e / 1000, p["t"] as? String ?? "", p["d"] as? String ?? "") }
        guard let k = L.firstIndex(where: { $0.0 <= m && $0.1 > m }) else { v.titre = titre.text ?? nom; v.sous = "Pas de guide pour cette chaîne"; v.droite = tech; return v }
        let p = L[k]; v.titre = p.2; v.sous = (titre.text ?? nom) + ", de " + h(p.0) + " à " + h(p.1); v.desc = p.3.replacingOccurrences(of: "\n", with: " "); v.dur = p.1 - p.0; v.bord = m - p.0; v.pos = max(0, m - p.0 - ret); v.gauche = h(p.0) + (tech.isEmpty ? "" : "    " + tech); v.droite = h(p.1) + (L[safe: k + 1].map { "  " + $0.2 } ?? ""); return v
    }
    private func court(_ s: Double) -> String { let n = max(0, Int(s)); return n < 60 ? "\(n) s" : n < 3600 ? "\(n / 60) min" : "\(n / 3600) h " + String(format: "%02d", n / 60 % 60) }
    /// l'écran de lecture (ou le tableau du match) est affiché
    private var la: Bool { cockpit.alpha > 0 || bas.alpha > 0 }
    private func montre(_ duree: Double = 5) {
        guard ruban == nil, moteur.vue.frame.width >= bounds.width * 0.9 else { return }; let avant = la
        if surMatch { if bas.alpha == 0 { qualite.brille(); tableau.ouvre() }; bas.alpha = 1 } else {
            cockpit.commande(direct ? [.init(id: "pause", nom: moteur.enPause ? "Lecture" : "Pause")] + ((info["nb"] as? Int ?? 0) > 1 ? [.init(id: "plus", nom: "Chaîne +"), .init(id: "moins", nom: "Chaîne −")] : []) + [.init(id: "info", nom: "Fiche du match"), .init(id: "replay", nom: "Replays"), .init(id: "son", nom: "Langue"), .init(id: "st", nom: "Sous-titres"), .init(id: "opts", nom: "Options")] : [])
            if !avant { cockpit.premier(); cockpit.maj(vueC()); cockpit.ouvre(); UIView.animate(withDuration: 0.2) { self.cockpit.alpha = 1 } } }
        centre(); peint(); tenu = max(duree, 5); cache?.cancel(); cache = Task { [weak self] in try? await Task.sleep(nanoseconds: UInt64((self?.tenu ?? 5) * 1e9)); guard let s = self, !Task.isCancelled, !s.moteur.enPause, s.vise == nil else { return }; s.efface() }
    }
    /// l'écran de lecture a déjà son anneau de chargement : rien de plus au milieu
    private func centre() { let a: CGFloat = cockpit.alpha > 0 && !surMatch ? 0 : 1; roue.alpha = a; attente.alpha = a }
    private func efface() { cache?.cancel(); UIView.animate(withDuration: 0.25, animations: { self.bas.alpha = 0; self.cockpit.alpha = 0; self.centre() }) { _ in if !self.la { self.tableau.dort(); self.cockpit.dort() } } }
    func cacheBandeau() { cache?.cancel(); bas.alpha = 0; cockpit.alpha = 0; centre(); tableau.dort(); cockpit.dort() }
    private func fais(_ o: String) { switch o { case "pause": moteur.pause(!moteur.enPause); case "plus": zap(1); case "moins": zap(-1); default: ordonne?(o) } }
    func zap(_ s: Int) { if direct, (info["nb"] as? Int ?? 0) > 1 { versPage?("__lecteur('zap',\(s))") } }

    func touche(_ t: Touche, rep: Bool) {
        if ruban != nil { switch t {
            case .gauche, .droite: crans = rep ? crans + 1 : 0; let q: Double = crans > 60 ? 30 : crans > 30 ? 10 : crans > 8 ? 4 : 1; glisse(t == .droite ? q : -q)
            case .haut: changePeriode(1)
            case .bas: changePeriode(-1)
            case .ok: fermeRuban(garde: true)
            case .retour: fermeRuban(garde: false)
            case .lecture: moteur.pause(!moteur.enPause)
            default: break }; return }
        /* une chaîne : ▲ montre le programme et les commandes, ◀ ▶ choisit, OK valide, ▼ masque */
        if direct, !panne { switch t {
            case .ok: if la { if let o = cockpit.ordre { fais(o.id) }; if la { montre(8) } } else { montre(8) }
            case .bas where la: if !rep { efface() }
            case .haut, .bas: if !rep { montre(8) }
            case .gauche, .droite: if la { cockpit.choisit(t == .droite ? 1 : -1) }; montre(8)
            case .lecture: moteur.pause(!moteur.enPause)
            case .okLong, .lectureLongue: menu?(false)
            case .retour: if la, !moteur.enPause { efface() } else { cacheBandeau(); menu?(false) }
            default: break }; return }
        switch t {
        case .ok: if panne { joue(info) } else if let v = vise { saute?.cancel(); vise = nil; vaA(v) } else { moteur.pause(!moteur.enPause) }
        case .lecture: if !panne { moteur.pause(!moteur.enPause) }
        case .okLong, .lectureLongue: menu?(false)
        case .haut, .bas: if vise != nil { avance(t == .haut ? 1 : -1, false, saut: 600) } else if t == .bas, la { if !rep { efface() } } else if !rep { montre() }
        case .gauche, .droite: avance(t == .droite ? 1 : -1, rep)
        case .retour: if panne { ferme?() } else if vise != nil { saute?.cancel(); vise = nil; montre() } else { cacheBandeau(); menu?(false) }
        default: break
        }
    }
    private func avance(_ s: Double, _ rep: Bool, saut: Double? = nil) {
        let t = total; guard t > 0 else { return montre() }; pas = rep ? pas + 1 : 0
        vise = min(t - 5, max(0, (vise ?? place) + s * (saut ?? (pas > 25 ? 60 : pas > 8 ? 30 : 10)))); montre(); saute?.cancel()
        saute = Task { try? await Task.sleep(nanoseconds: 900_000_000); guard !Task.isCancelled, let v = self.vise else { return }; self.vaA(v); for _ in 0..<12 { try? await Task.sleep(nanoseconds: 100_000_000); if Task.isCancelled { return }; if abs(self.place - v) < 2.5 { break } }; self.vise = nil; self.montre() }
    }
}

private final class Fondu: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    override init(frame: CGRect) { super.init(frame: frame); let l = layer as! CAGradientLayer, n = { (a: CGFloat) in UIColor(white: 0, alpha: a).cgColor }; l.colors = [n(0.8), n(0), n(0)]; l.locations = [0, 0.24, 1] }
    required init?(coder: NSCoder) { nil }
}

/// Badge de qualité : plaque d'argent pour la 4K, laque noire cerclée d'argent pour le reste, avec un reflet au passage.
private final class Plaque: UIView {
    private let fond = CAGradientLayer(), reflet = CAGradientLayer(), t = UILabel(); private var nom = ""
    override init(frame: CGRect) {
        super.init(frame: frame); layer.cornerRadius = 9; layer.borderWidth = 2; clipsToBounds = true; layer.addSublayer(fond); addSubview(t); layer.addSublayer(reflet); t.font = .systemFont(ofSize: 22, weight: .heavy); isHidden = true
        reflet.colors = [UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 1, alpha: 0.9).cgColor, UIColor(white: 1, alpha: 0).cgColor]; reflet.startPoint = CGPoint(x: 0, y: 0.35); reflet.endPoint = CGPoint(x: 1, y: 0.65); reflet.frame = CGRect(x: -90, y: 0, width: 70, height: 38)
    }
    required init?(coder: NSCoder) { nil }
    func montre(_ h: CGFloat) {
        let n = h >= 1600 ? "4K UHD" : h >= 1000 ? "FULL HD" : h >= 700 ? "HD" : h > 0 ? "SD" : ""; isHidden = n.isEmpty; guard n != nom else { return }; nom = n; let k = n == "4K UHD", c = { (x: CGFloat) in UIColor(white: x, alpha: 1).cgColor }
        t.attributedText = NSAttributedString(string: n, attributes: [.kern: 1.6, .foregroundColor: k ? UIColor(white: 0.05, alpha: 1) : n == "SD" ? UIColor(white: 0.65, alpha: 1) : UIColor.white]); t.sizeToFit(); bounds.size = CGSize(width: t.bounds.width + 26, height: 38); t.frame.origin = CGPoint(x: 13, y: (38 - t.bounds.height) / 2); fond.frame = bounds; superview?.superview?.setNeedsLayout()
        fond.colors = k ? [c(0.54), c(0.96), c(0.72), c(1), c(0.61), c(0.93), c(0.52)] : [c(0.24), c(0.1), c(0.02), c(0.12)]; fond.locations = k ? nil : [0, 0.46, 0.54, 1]; fond.startPoint = k ? CGPoint(x: 0, y: 0.4) : CGPoint(x: 0.5, y: 0); fond.endPoint = k ? CGPoint(x: 1, y: 0.6) : CGPoint(x: 0.5, y: 1); layer.borderColor = c(k ? 0.95 : n == "SD" ? 0.4 : 0.72); brille()
    }
    func brille() { let a = CABasicAnimation(keyPath: "transform.translation.x"); a.fromValue = 0; a.toValue = bounds.width + 180; a.duration = 0.9; a.beginTime = CACurrentMediaTime() + 0.25; a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut); reflet.add(a, forKey: "reflet") }
}
