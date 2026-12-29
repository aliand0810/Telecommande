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
        let r: Reserve; if let p = pretee, p.adresse == u { r = p } else { pretee?.arrete(); r = Reserve(u, avance: avance); r.demarre() }; pretee = nil; direct = r; phase = .remplit; depuis = Date(); chutes = 0; refaits = []; let t = tour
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
            guard !enPause else { return }; if p < r.debut - 1 { return refait(r, r.debut) }
            let arret = -fige.timeIntervalSinceNow
            if arret > 0.6, reste < 1.5 { phase = .reprend; depuis = Date(); chutes += 1; Moteur.fragiles.insert(r.adresse.absoluteString); tiens(true); etat?(.charge); trace("réserve vide, chute \(chutes)") }
            else if arret > (parti ? 6 : 12) { refait(r, parti ? p + 0.5 : p) }
        case .reprend:
            if reste >= seuil || attendu > 10 && reste >= 3 { phase = .joue; dernier = -1; fige = Date(); tiens(false); if !enPause { etat?(.joue) } } else if r.silence > 25 { raison = "La chaîne ne répond plus"; suivant() }
        }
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
        coupeLecteurs(); let k = r.numero(p); base = r.debut(de: k); repere = nil; dernier = -1; fige = Date(); phase = .joue; var v = force || r.video == 0x24 || r.video != 0 && r.video != 0x1b || [3, 4, 0x11].contains(r.son); if r.video == 0, r.son == 0 { v = false }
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
    private func commence() { guard !parti else { return }; parti = true; garde?.cancel(); etat?(.joue) }

    private func lanceAV(_ u: URL) {
        let a = AVURLAsset(url: u, options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": "VLC/3.0.20 LibVLC/3.0.20"]]), i = AVPlayerItem(asset: a), p = AVPlayer(playerItem: i), t = tour
        player = p; av.couche.player = p; if direct != nil { i.preferredForwardBufferDuration = 15; i.automaticallyPreservesTimeOffsetFromLive = false } else if depart > 1 { i.seek(to: CMTime(seconds: depart, preferredTimescale: 600), completionHandler: nil) }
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
        garde?.cancel(); obs = []; if let f = fin { NotificationCenter.default.removeObserver(f); fin = nil }
        player?.pause(); player?.replaceCurrentItem(with: nil); player = nil; av.couche.player = nil
        #if canImport(TVVLCKit)
        if let v = vlc { v.delegate = nil; v.stop(); vlc = nil }
        #endif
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
    nonisolated func mediaPlayerTimeChanged(_ n: Notification) { Task { @MainActor in guard let v = self.vlc, (n.object as? VLCMediaPlayer) === v, v.time.intValue > 0, self.direct == nil else { return }; self.commence() } }
}
#endif

/// Le lecteur plein écran, avec son bandeau.
@MainActor final class Lecteur: UIView {
    let moteur = Moteur()
    var versPage: ((String) -> Void)?, ferme: (() -> Void)?, menu: ((Bool) -> Void)?
    private(set) var info: [String: Any] = [:]
    private let bas = Fondu(), titre = UILabel(), sous = UILabel(), heure = UILabel(), trait = UIView(), part = UIView(), g = UILabel(), d = UILabel(), icone = UIImageView(), logo = UIImageView(), roue = UIActivityIndicatorView(style: .large), alerte = UILabel(), qualite = Plaque(), attente = UILabel(), gardeL = UILabel()
    private var cache: Task<Void, Never>?, tic: Timer?, prog: [[String: Any]] = [], vise: Double?, saute: Task<Void, Never>?, pas = 0, compte = 0, panne = false
    var direct: Bool { info["dir"] as? Bool ?? false }
    var adresse: String { info["u"] as? String ?? "" }

    override init(frame: CGRect) {
        super.init(frame: frame); backgroundColor = .black
        moteur.vue.frame = bounds; addSubview(moteur.vue); addSubview(bas)
        for v in [titre, sous, heure, trait, g, d, icone, logo, qualite, gardeL] { bas.addSubview(v) }; trait.addSubview(part); addSubview(roue); addSubview(attente)
        for l in [attente, gardeL] { l.font = .monospacedDigitSystemFont(ofSize: 26, weight: .medium); l.textColor = UIColor(white: 1, alpha: 0.8) }; attente.textAlignment = .center; gardeL.textAlignment = .right; addSubview(alerte)
        titre.font = .systemFont(ofSize: 46, weight: .bold); sous.font = .systemFont(ofSize: 29); sous.textColor = UIColor(white: 1, alpha: 0.75); heure.font = .monospacedDigitSystemFont(ofSize: 32, weight: .medium); heure.textAlignment = .right
        for l in [g, d] { l.font = .monospacedDigitSystemFont(ofSize: 26, weight: .medium); l.textColor = UIColor(white: 1, alpha: 0.8) }; d.textAlignment = .right
        for l in [titre, heure] { l.textColor = .white }; trait.backgroundColor = UIColor(white: 1, alpha: 0.25); part.backgroundColor = UIColor(red: 1, green: 0.21, blue: 0.34, alpha: 1); trait.layer.cornerRadius = 5; trait.clipsToBounds = true
        icone.tintColor = .white; icone.contentMode = .scaleAspectFit; logo.contentMode = .scaleAspectFit; roue.color = .white
        alerte.numberOfLines = 0; alerte.textAlignment = .center; alerte.textColor = .white; alerte.font = .systemFont(ofSize: 34, weight: .medium); alerte.backgroundColor = UIColor(white: 0, alpha: 0.75); alerte.layer.cornerRadius = 28; alerte.clipsToBounds = true; alerte.isHidden = true
        moteur.etat = { [weak self] e in self?.change(e) }
    }
    required init?(coder: NSCoder) { nil }
    override func layoutSubviews() {
        super.layoutSubviews(); let w = bounds.width, h = bounds.height
        bas.frame = CGRect(x: 0, y: h - 340, width: w, height: 340); let x = logo.image == nil ? 90.0 : 250.0
        logo.frame = CGRect(x: 90, y: 130, width: 136, height: 92); titre.frame = CGRect(x: x, y: 122, width: w - x - 330, height: 58); sous.frame = CGRect(x: x, y: 182, width: w - x - 460, height: 40); heure.frame = CGRect(x: w - 330, y: 130, width: 240, height: 44)
        qualite.frame.origin = CGPoint(x: x, y: 74); icone.frame = CGRect(x: 90, y: 247, width: 34, height: 34); trait.frame = CGRect(x: 240, y: 259, width: w - 480, height: 10); g.frame = CGRect(x: 134, y: 247, width: 100, height: 34); d.frame = CGRect(x: w - 230, y: 247, width: 140, height: 34)
        roue.center = CGPoint(x: w / 2, y: h / 2); attente.frame = CGRect(x: w / 2 - 250, y: h / 2 + 60, width: 500, height: 36); gardeL.frame = CGRect(x: w - 430, y: 182, width: 340, height: 40); alerte.frame = CGRect(x: w / 2 - 460, y: h / 2 - 130, width: 920, height: 260)
    }

    func joue(_ o: [String: Any], reserve r: Reserve? = nil) {
        info = o; prog = []; attente.text = nil; gardeL.text = nil; vise = nil; panne = false; alerte.isHidden = true; titre.text = (o["no"] as? Int).flatMap { $0 > 0 ? "\($0)   " : nil }.map { $0 + (o["n"] as? String ?? "") } ?? o["n"] as? String; sous.text = nil; logo.image = nil; setNeedsLayout()
        if let s = o["logo"] as? String, let u = Pont.adresse(s) { let a = adresse; Task { if let (x, _) = try? await Pont.images.data(from: u), self.adresse == a { self.logo.image = UIImage(data: x); self.setNeedsLayout() } } }
        let p = (o["pos"] as? Double ?? 0) / 1000; moteur.joue([adresse] + (o["a"] as? [String] ?? []).filter { $0 != adresse }, depart: p, direct: direct, avance: (o["av"] as? NSNumber)?.doubleValue ?? 60, reserve: r); if p > 1 { sous.text = "Reprise à \(temps(p))" }
        montre(); tic?.invalidate(); tic = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.seconde() } }
        UIApplication.shared.isIdleTimerDisabled = true
    }
    func arrete() { note(); tic?.invalidate(); tic = nil; cache?.cancel(); saute?.cancel(); moteur.arrete(); UIApplication.shared.isIdleTimerDisabled = false; versPage?("__lecteur('ferme')") }
    func programme(_ u: String, _ L: [[String: Any]]) { guard u == adresse else { return }; prog = L; peint() }
    /// pour le téléphone
    var resume: [String: Any] {
        var o: [String: Any] = ["n": info["n"] as? String ?? "", "logo": info["logo"] as? String ?? "", "dir": direct, "pause": moteur.enPause, "pos": Int(moteur.position), "dur": Int(moteur.duree), "h": Int(moteur.hauteur), "charge": roue.isAnimating, "panne": panne]
        if let r = moteur.reserve, moteur.direct != nil { o["reserve"] = Int(r) }; if direct { o["pos"] = 0; o["dur"] = 0; o["prog"] = prog.prefix(2).map { ["s": $0["s"] ?? 0, "e": $0["e"] ?? 0, "t": $0["t"] ?? ""] } }; return o
    }
    func vaA(_ s: Double) { let t = moteur.duree; guard !direct, t > 0 else { return }; moteur.va(min(t - 5, max(0, s))); montre() }
    func refuse(_ s: String) { alerte.text = "Ce titre n'est pas permis pour ce profil\n\(s)"; alerte.isHidden = false; roue.stopAnimating() }

    private func change(_ e: Moteur.Etat) {
        switch e {
        case .charge: roue.startAnimating()
        case .joue: roue.stopAnimating(); attente.text = nil; alerte.isHidden = true; montre()
        case .pause: roue.stopAnimating(); montre()
        case .fini: note(fin: true); if direct { moteur.joue([adresse] + (info["a"] as? [String] ?? []).filter { $0 != adresse }, depart: 0, direct: true, avance: (info["av"] as? NSNumber)?.doubleValue ?? 60) } else { versPage?("__lecteur('fin')") }
        case .rate(let s): roue.stopAnimating(); attente.text = nil; panne = true; alerte.text = "Lecture impossible\n\(s)\nOK : réessayer    Retour : fermer"; alerte.isHidden = false
        }
        peint()
    }
    private func seconde() { compte += 1; peint(); if compte % 5 == 0 { note() } else if !moteur.enPause { versPage?("__lecteur('pos',\(Int(moteur.position * 1000)),0)") } }
    private func note(fin: Bool = false) { let t = moteur.duree; guard !direct, t > 60, moteur.position > 0 || fin else { return }; versPage?("__lecteur('pos',\(Int((fin ? t : moteur.position) * 1000)),\(Int(t * 1000)))") }

    private func temps(_ s: Double) -> String { let n = max(0, Int(s)); return n >= 3600 ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) : String(format: "%d:%02d", n / 60, n % 60) }
    private static let hm: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
    private func peint() {
        let n = Date(), h = { (x: Any?) in Lecteur.hm.string(from: Date(timeIntervalSince1970: ((x as? NSNumber)?.doubleValue ?? 0) / 1000)) }; heure.text = Lecteur.hm.string(from: n)
        icone.image = UIImage(systemName: moteur.enPause ? "pause.fill" : direct ? "dot.radiowaves.left.and.right" : "play.fill"); var k = 0.0
        if direct {
            if let p = prog.first, let s = (p["s"] as? NSNumber)?.doubleValue, let e = (p["e"] as? NSNumber)?.doubleValue, s <= n.timeIntervalSince1970 * 1000, e > s { k = (n.timeIntervalSince1970 * 1000 - s) / (e - s); g.text = h(p["s"]); d.text = h(p["e"]); sous.text = (p["t"] as? String ?? "") + (prog.count > 1 ? "    Ensuite à \(h(prog[1]["s"])) : \(prog[1]["t"] as? String ?? "")" : "") }
            else { g.text = "Direct"; d.text = "" }
            attente.text = moteur.reserve.map { roue.isAnimating ? "Réserve \(Int($0)) s" : "" }; gardeL.text = moteur.direct != nil ? moteur.reserve.map { "Réserve \(Int($0)) s" } : nil
        } else { let t = moteur.duree, p = vise ?? moteur.position; k = t > 0 ? p / t : 0; g.text = temps(p); d.text = t > 0 ? "-" + temps(t - p) : "" }
        qualite.montre(moteur.hauteur); part.frame = CGRect(x: 0, y: 0, width: trait.bounds.width * min(1, max(0, k)), height: 10)
    }
    private func montre() { if bas.alpha == 0 { qualite.brille() }; bas.alpha = 1; peint(); cache?.cancel(); cache = Task { try? await Task.sleep(nanoseconds: 5_000_000_000); guard !Task.isCancelled, !self.moteur.enPause, self.vise == nil else { return }; UIView.animate(withDuration: 0.3) { self.bas.alpha = 0 } } }
    func cacheBandeau() { cache?.cancel(); bas.alpha = 0 }

    func touche(_ t: Touche, rep: Bool) {
        switch t {
        case .ok: if panne { joue(info) } else if direct { bas.alpha > 0 ? cacheBandeau() : montre() } else { moteur.pause(!moteur.enPause) }
        case .lecture: if !panne { moteur.pause(!moteur.enPause) }
        case .okLong, .lectureLongue: menu?(false)
        case .haut, .bas: if direct, (info["nb"] as? Int ?? 0) > 1 { versPage?("__lecteur('zap',\(t == .haut ? 1 : -1))") } else { montre() }
        case .gauche, .droite: if direct { montre() } else { avance(t == .droite ? 1 : -1, rep) }
        case .retour: if panne { ferme?() } else { cacheBandeau(); menu?(false) }
        }
    }
    private func avance(_ s: Double, _ rep: Bool) {
        let t = moteur.duree; guard t > 0 else { return montre() }; pas = rep ? pas + 1 : 0
        vise = min(t - 5, max(0, (vise ?? moteur.position) + s * (pas > 25 ? 60 : pas > 8 ? 30 : 10))); montre(); saute?.cancel()
        saute = Task { try? await Task.sleep(nanoseconds: 500_000_000); guard !Task.isCancelled, let v = self.vise else { return }; self.moteur.va(v); try? await Task.sleep(nanoseconds: 900_000_000); if !Task.isCancelled { self.vise = nil; self.montre() } }
    }
}

private final class Fondu: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    override init(frame: CGRect) { super.init(frame: frame); (layer as! CAGradientLayer).colors = [UIColor.clear.cgColor, UIColor(white: 0, alpha: 0.88).cgColor] }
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
