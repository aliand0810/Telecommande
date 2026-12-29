import UIKit
import AVFoundation

enum Touche { case haut, bas, gauche, droite, ok, okLong, retour, lecture, lectureLongue }

/// L'écran unique : la page AND TV, l'aperçu, le lecteur, la fiche des boutons de couleur et la barre de choix.
@MainActor final class Ecran: UIViewController, UIGestureRecognizerDelegate {
    private var toile: Toile?, fiche: Toile?, ficheVerte = false, fichePrete = false, attente: [String] = []
    private var lecteur: Lecteur?, apercu: Moteur?, barre: Barre?
    private let avis = UILabel(), rideau = UIImageView(), clef = UserDefaults.standard
    private var K: CGFloat { view.bounds.width / 1280 }
    private var dormi = Date()
    private var neuf = true, erreurs: [String] = [], minuteur: Timer?, long: Timer?, longFait = false, cacheAvis: Task<Void, Never>?, glisse = CGPoint.zero, rideauLa = true

    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = UIColor(red: 0.03, green: 0.03, blue: 0.045, alpha: 1)
        rideau.frame = view.bounds; rideau.backgroundColor = view.backgroundColor; rideau.contentMode = .center; rideau.image = UIImage(named: "Demarrage"); view.addSubview(rideau)
        avis.font = .systemFont(ofSize: 30, weight: .medium); avis.textColor = .white; avis.textAlignment = .center; avis.numberOfLines = 0; avis.backgroundColor = UIColor(white: 0.12, alpha: 0.95); avis.layer.cornerRadius = 26; avis.clipsToBounds = true; avis.alpha = 0; view.addSubview(avis)
        let p = UIPanGestureRecognizer(target: self, action: #selector(glisser)); p.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]; view.addGestureRecognizer(p)
        NotificationCenter.default.addObserver(self, selector: #selector(dort), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(revient), name: UIApplication.willEnterForegroundNotification, object: nil)
        demarre()
    }
    override var canBecomeFirstResponder: Bool { true }
    override func viewDidAppear(_ a: Bool) { super.viewDidAppear(a); becomeFirstResponder(); Essais.lance(self) }

    /* ---- la page ---- */
    private func lit(_ k: String) -> Any { (clef.string(forKey: k)).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } ?? [String: Any]() }
    private func demarre() {
        Interface.commence()
        toile?.vue.removeFromSuperview(); toile = nil
        var T: [String: Any] = ["version": Appareil.version, "neuf": neuf, "cats": Pont.caches(), "journal": clef.string(forKey: "journal") ?? ""]; neuf = false
        for k in ["ui", "sens", "reprise", "vu"] { T[k] = lit(k) }; if clef.string(forKey: "miroir") != nil { T["miroir"] = lit("miroir") }
        guard let f = Bundle.main.url(forResource: "tvos", withExtension: "js"), let js = try? String(contentsOf: f, encoding: .utf8),
              let t = Toile(avecScript: "window.__TVOS=\(enJS(T));\n" + js, zoom: 1, fichiers: { u, r in Pont.sert(u, r) }) else { return echec() }
        toile = t; t.vue.frame = view.bounds; t.vue.alpha = 0.01; view.insertSubview(t.vue, at: 0)
        t.message = { [weak self] m in self?.recoit(m) }; t.question = { [weak self] m in self?.repond(m) ?? "" }
        t.mort = { [weak self] in self?.demarre() }
        t.charge = { [weak self] in guard let s = self else { return }; s.leve() }
        t.ouvre("andtv://app/index.html")
    }
    /// l'accueil est montré quand la page se dit prête (ou après 12 s)
    private func leve(_ n: Int = 0) {
        toile?.js("window.__intro?String(__intro()):'ok'") { [weak self] r, _ in guard let s = self else { return }
            if (r as? String) == "ok" || n > 48 { UIView.animate(withDuration: 0.45) { s.toile?.vue.alpha = 1; s.rideau.alpha = 0 }; s.rideauLa = false; if (r as? String) == "ok" { Interface.bonne() }; s.nouveaute(); s.toile?.js("innerWidth+'x'+innerHeight") { r, _ in NSLog("ANDTV page %@, interface %d", r as? String ?? "?", Interface.enCours) } } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { s.leve(n + 1) } } }
    }
    private func nouveaute() { Task { try? await Task.sleep(nanoseconds: 20_000_000_000); if let n = await Interface.cherche() { dit("Interface \(n) prête : elle s'affichera au prochain démarrage") } } }
    private func echec() { rideau.image = nil; let l = UILabel(frame: view.bounds.insetBy(dx: 200, dy: 200)); l.numberOfLines = 0; l.textAlignment = .center; l.font = .systemFont(ofSize: 40); l.textColor = .white; l.text = "Cette version de tvOS ne permet pas d'afficher AND TV.\n\n\(Appareil.modele), tvOS \(UIDevice.current.systemVersion)\nEnvoie une photo de cet écran."; view.addSubview(l) }
    func js(_ s: String) { toile?.js(s) }

    private func repond(_ m: String) -> String {
        guard let a = (try? JSONSerialization.jsonObject(with: Data(m.utf8))) as? [Any], let n = a.first as? String else { return "" }; let s = { (i: Int) in i < a.count ? a[i] as? String ?? "" : "" }
        switch n {
        case "cache": return (try? String(contentsOf: Pont.cache(s(1)), encoding: .utf8)) ?? ""
        case "place": return Pont.place()
        case "verifie": return Pont.verifie(s(1), s(2), s(3)) ? "1" : "0"
        default: return "" }
    }
    private func recoit(_ m: String) {
        guard let a = (try? JSONSerialization.jsonObject(with: Data(m.utf8))) as? [Any], let n = a.first as? String else { return }
        let s = { (i: Int) in i < a.count ? a[i] as? String ?? "" : "" }, d = { (i: Int) in i < a.count ? (a[i] as? NSNumber)?.doubleValue ?? 0 : 0 }
        switch n {
        case "range": if ["ui", "sens", "reprise", "vu", "miroir", "journal"].contains(s(1)), s(2).utf8.count < 400_000 { clef.set(s(2), forKey: s(1)) }
        case "cache": let f = Pont.cache(s(1)), t = s(2); DispatchQueue.global(qos: .utility).async { try? Data(t.utf8).write(to: f, options: .atomic) }
        case "oublie": try? FileManager.default.removeItem(at: Pont.cache(s(1)))
        case "avis": dit(s(1))
        case "joue": if let o = a.last as? [String: Any] { joue(o) }
        case "refuse": lecteur?.refuse(s(1))
        case "programme": if a.count > 2, let L = a[2] as? [[String: Any]] { lecteur?.programme(s(1), L) }
        case "ferme": fermeLecteur()
        case "apercu": montreApercu(s(1), CGRect(x: d(2), y: d(3), width: d(4), height: d(5)), d(6))
        case "pousse": if fichePrete { fiche?.js("maj(\(s(1)))") } else { attente.append(s(1)) }
        case "fiche": fermeFiche(dit: false)
        case "clavier": clavier(s(1), s(2), secret: (a[3] as? Bool) ?? false) { [weak self] t in self?.js("__texte(\(enJS(t)))") }
        case "reglages": reglages(code: (a[1] as? Bool) ?? false, tmdb: (a[2] as? Bool) ?? false)
        case "youtube": if let u = URL(string: "youtube://watch?v=" + s(1)) { UIApplication.shared.open(u) { ok in if !ok { self.dit("L'application YouTube n'est pas installée sur cette Apple TV") } } }
        case "repare": if s(1) != "restart" { Pont.vide(tout: s(1) == "deep") }; demarre()
        case "erreur": NSLog("ANDTV page : %@", s(1)); erreurs.append(s(1)); if erreurs.count < 20 { clef.set(erreurs.suffix(8).joined(separator: "\n"), forKey: "journal") }
        default: break }
    }

    /* ---- vidéo ---- */
    private func montreApercu(_ u: String, _ r: CGRect, _ large: Double = 1280) {
        let K = view.bounds.width / (large > 0 ? large : 1280)
        apercu?.arrete(); apercu?.vue.removeFromSuperview(); apercu = nil; guard !u.isEmpty, lecteur == nil else { return }
        let m = Moteur(); apercu = m; m.vue.frame = CGRect(x: r.minX * K, y: r.minY * K, width: r.width * K, height: r.height * K); m.vue.layer.cornerRadius = 12 * K; m.vue.isHidden = true; view.insertSubview(m.vue, belowSubview: avis); if let b = barre { view.bringSubviewToFront(b) }
        m.etat = { [weak self, weak m] e in guard let s = self, let m, s.apercu === m else { return }
            switch e { case .charge: s.js("window.onPreviewState&&onPreviewState('loading')"); case .joue: m.vue.isHidden = false; s.js("window.onPreviewState&&onPreviewState('playing')"); case .rate, .fini: s.montreApercu("", .zero); s.js("window.onPreviewState&&onPreviewState('error')"); case .pause: break } }
        m.joue([u], depart: 0)
    }
    private func joue(_ o: [String: Any]) {
        let avant = apercu != nil; montreApercu("", .zero); if lecteur != nil, let f = fiche, f.vue.superview != nil, (o["u"] as? String) != lecteur?.adresse { fermeFiche(dit: true) }
        if let l = lecteur { l.joue(o); return }
        let l = Lecteur(frame: view.bounds); lecteur = l; view.insertSubview(l, belowSubview: avis); js("window.onAppHide&&onAppHide()")
        l.versPage = { [weak self] in self?.js($0) }; l.ferme = { [weak self] in self?.fermeLecteur() }; l.menu = { [weak self] _ in self?.menuLecteur() }
        DispatchQueue.main.asyncAfter(deadline: .now() + (avant ? 0.8 : 0)) { [weak l] in l?.joue(o) }   // un seul flux à la fois chez beaucoup de fournisseurs
    }
    private func fermeLecteur() { guard let l = lecteur else { return }; barre?.removeFromSuperview(); barre = nil; fermeFiche(dit: true); l.arrete(); lecteur = nil; UIView.animate(withDuration: 0.2, animations: { l.alpha = 0 }) { _ in l.removeFromSuperview() }; js("window.onTvResume&&onTvResume()") }

    /* ---- boutons rouge et vert pendant la lecture : la chaîne continue dans un cadre ---- */
    private func ouvreFiche(verte: Bool) {
        guard let l = lecteur, fiche == nil else { return }
        toile?.js("__fiche(\(verte))") { [weak self] r, _ in guard let s = self, s.lecteur === l else { return }
            guard let h = r as? String, h.count > 100, let t = Toile(avecScript: "", zoom: s.K, fichiers: { u, r in Pont.sert(u, r) }) else { return s.dit(verte ? "Pas de replay pour cette chaîne" : "Pas de fiche sport pour cette chaîne") }
            s.fiche = t; s.ficheVerte = verte; s.fichePrete = false; s.attente = []; t.vue.frame = s.view.bounds; t.vue.alpha = 0; s.view.insertSubview(t.vue, aboveSubview: l)
            t.charge = { [weak s] in guard let s, s.fiche === t else { return }; s.fichePrete = true; l.cacheBandeau(); let q = verte ? CGRect(x: 48, y: 40, width: 624, height: 351) : CGRect(x: 32, y: 108, width: 768, height: 432)
                UIView.animate(withDuration: 0.3) { t.vue.alpha = 1; l.moteur.vue.frame = CGRect(x: q.minX * s.K, y: q.minY * s.K, width: q.width * s.K, height: q.height * s.K) }; for x in s.attente { t.js("maj(\(x))") }; s.attente = [] }
            t.page(h); s.toile?.js("__ficheOuvre(\(verte))") { [weak s] r, _ in if (r as? String) != "1" { s?.fermeFiche(dit: false) } } }
    }
    private func fermeFiche(dit: Bool) { guard let f = fiche else { return }; fiche = nil; if dit { js("window.\(ficheVerte ? "__tm" : "__mi")&&\(ficheVerte ? "__tm" : "__mi").ferme()") }; UIView.animate(withDuration: 0.25, animations: { f.vue.alpha = 0; if let l = self.lecteur { l.moteur.vue.frame = l.bounds } }) { _ in f.vue.removeFromSuperview() } }

    /* ---- barres de choix ---- */
    private func choix(_ t: String, _ L: [Choix]) { barre?.removeFromSuperview(); let b = Barre(t, L, largeur: view.bounds.width); b.frame.origin = CGPoint(x: 0, y: view.bounds.height - b.bounds.height); view.addSubview(b); barre = b; b.fini = { [weak self, weak b] in b?.removeFromSuperview(); if self?.barre === b { self?.barre = nil } } }
    private static let rouge = UIColor(red: 1, green: 0.23, blue: 0.27, alpha: 1), vert = UIColor(red: 0.2, green: 0.8, blue: 0.4, alpha: 1), jaune = UIColor(red: 1, green: 0.8, blue: 0.1, alpha: 1), bleu = UIColor(red: 0.2, green: 0.55, blue: 1, alpha: 1)
    private func menuPage() {
        let c = { (n: String, k: UIColor, a: String) in Choix(n, k) { [weak self] in self?.js("window.onTvAction&&onTvAction('\(a)')") } }
        choix("Boutons de couleur", [c("Infos", Self.rouge, "info"), c("Guide TV", Self.vert, "guide"), c("Directs", Self.jaune, "chlist"), c("Menu", Self.bleu, "nav"), Choix("Réglages Apple TV", nil) { [weak self] in self?.js("__reglages()") }])
    }
    private func menuLecteur() {
        guard let l = lecteur else { return }; var L: [Choix] = []; let rep = l.info["rep"] as? Bool ?? false
        if l.direct || rep { L += [Choix("Fiche du match", Self.rouge) { [weak self] in self?.ouvreFiche(verte: false) }]; if l.direct { L += [Choix("Replays", Self.vert) { [weak self] in self?.ouvreFiche(verte: true) }] } }
        if !l.direct { L += [Choix("Depuis le début", nil) { [weak l] in l?.moteur.va(0) }] }
        L += [Choix("Langue", nil) { [weak self] in self?.pistes(false) }, Choix("Sous-titres", nil) { [weak self] in self?.pistes(true) }, Choix(l.moteur.rempli ? "Image entière" : "Remplir l'écran", nil) { [weak l] in l?.moteur.rempli.toggle() }]
        choix(l.info["n"] as? String ?? "", L)
    }
    private func pistes(_ st: Bool) { guard let l = lecteur else { return }; Task { let P = await l.moteur.pistes(sousTitres: st); guard !P.isEmpty else { return dit(st ? "Pas de sous-titres sur cette source" : "Une seule langue sur cette source") }; choix(st ? "Sous-titres" : "Langue", P.map { p in Choix((p.choisie ? "✓ " : "") + p.nom, nil, p.prend) }) } }

    private func reglages(code: Bool, tmdb: Bool) {
        choix("Réglages Apple TV", [
            Choix("Importer de ma télé Sony", nil) { [weak self] in self?.importe() },
            Choix(code ? "Changer le code des parents" : "Créer le code des parents", nil) { [weak self] in self?.clavier("Nouveau code : 4 à 8 chiffres", "", secret: true, chiffres: true) { t in self?.toile?.js("__tvosCode(\(enJS(t)))") { r, _ in self?.dit((r as? String) == "1" ? "Code enregistré" : "Il faut 4 à 8 chiffres") } } },
            code ? Choix("Retirer le code", nil) { [weak self] in self?.js("__tvosCode('')"); self?.dit("Code retiré") } : nil,
            Choix(tmdb ? "Changer la clé TMDB" : "Ajouter la clé TMDB", nil) { [weak self] in self?.clavier("Clé TMDB", "", secret: false) { t in self?.js("__tvosTmdb(\(enJS(t)))") } },
            Choix("Diagnostic", nil) { [weak self] in self?.dit("AND TV \(Appareil.version), interface \(Interface.enCours)\n\(Appareil.modele), tvOS \(UIDevice.current.systemVersion)\nAdresse \(Sony.ici() ?? "inconnue")\n" + (self?.erreurs.last ?? "Aucune erreur relevée"), 14) }].compactMap { $0 })
    }
    private func importe() {
        dit("Recherche de la télé Sony sur le Wi-Fi…", 20)
        Task { if let ip = await Sony.cherche() { await recupere(ip) } else { dit("Télé non trouvée : allume-la et ouvre AND TV dessus"); clavier("Adresse de la télé Sony, par exemple 192.168.1.20", "", secret: false) { [weak self] t in Task { await self?.recupere(t.trimmingCharacters(in: .whitespaces)) } } } }
    }
    private func recupere(_ ip: String) async {
        guard ip.range(of: "^\\d{1,3}(\\.\\d{1,3}){3}$", options: .regularExpression) != nil else { return dit("Adresse incorrecte") }
        dit("Télé trouvée (\(ip)), lecture du catalogue…", 20)
        do { let (c, v) = try await Sony.lit(ip); toile?.js("__importe(\(enJS(c)),\(enJS(v)))") { [weak self] r, _ in if (r as? String) == "1" { self?.dit("Catalogue et favoris repris de la Sony", 6); DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self?.demarre() } } else { self?.dit(r as? String ?? "Import impossible", 9) } } }
        catch { dit("La télé ne répond pas : \(error.localizedDescription)", 9) }
    }
    private func clavier(_ t: String, _ v: String, secret: Bool, chiffres: Bool = false, _ fin: @escaping (String) -> Void) {
        let a = UIAlertController(title: t, message: nil, preferredStyle: .alert); a.addTextField { f in f.text = v; f.isSecureTextEntry = secret; f.keyboardType = chiffres ? .numberPad : .default }
        a.addAction(UIAlertAction(title: "Valider", style: .default) { [weak self, weak a] _ in fin(a?.textFields?.first?.text ?? ""); self?.becomeFirstResponder() }); a.addAction(UIAlertAction(title: "Annuler", style: .cancel) { [weak self] _ in self?.becomeFirstResponder() }); present(a, animated: true)
    }
    func dit(_ s: String, _ n: Double = 4) {
        guard !s.isEmpty else { return }; avis.text = s; let w = min(1300, view.bounds.width - 300), z = avis.sizeThatFits(CGSize(width: w - 90, height: 700)); avis.frame = CGRect(x: (view.bounds.width - z.width - 90) / 2, y: 70, width: z.width + 90, height: z.height + 44); view.bringSubviewToFront(avis); avis.alpha = 1
        cacheAvis?.cancel(); cacheAvis = Task { try? await Task.sleep(nanoseconds: UInt64(n * 1e9)); if !Task.isCancelled { UIView.animate(withDuration: 0.3) { self.avis.alpha = 0 } } }
    }

    /* ---- touches ---- */
    func touche(_ t: Touche, rep: Bool = false) {
        if let b = barre { b.touche(t); return }
        if let l = lecteur {
            if fiche != nil { let M = ficheVerte ? "__tm" : "__mi", c: [Touche: String] = [.haut: "U", .bas: "D", .gauche: "L", .droite: "R", .ok: "O"]
                if let x = c[t] { if !rep || t == .haut || t == .bas { js("window.\(M)&&\(M).touche('\(x)')") } } else if t == .retour { if ficheVerte { js("window.__tm&&__tm.touche('B')") } else { fermeFiche(dit: true) } } else if t == .lecture { l.moteur.pause(!l.moteur.enPause) }; return }
            l.touche(t, rep: rep); return
        }
        guard !rideauLa else { if t == .retour { sort() }; return }
        switch t {
        case .haut: js("__touche('ArrowUp',\(rep))"); case .bas: js("__touche('ArrowDown',\(rep))"); case .gauche: js("__touche('ArrowLeft',\(rep))"); case .droite: js("__touche('ArrowRight',\(rep))")
        case .ok: js("__ok()"); case .okLong: js("window.onTvLong&&onTvLong()"); case .lecture: js("window.onTvAction&&onTvAction('menu')"); case .lectureLongue: menuPage()
        case .retour: toile?.js("window.onTvBack?String(onTvBack()):'false'") { [weak self] r, _ in if (r as? String) != "true" { self?.sort() } }
        }
    }
    /// retour à l'écran d'accueil de l'Apple TV
    private func sort() { let s = NSSelectorFromString("suspend"); if UIApplication.shared.responds(to: s) { UIApplication.shared.perform(s) } }

    private func fleche(_ t: UIPress.PressType) -> Touche? { switch t { case .upArrow: return .haut; case .downArrow: return .bas; case .leftArrow: return .gauche; case .rightArrow: return .droite; case .pageUp: return .haut; case .pageDown: return .bas; default: return nil } }
    override func pressesBegan(_ P: Set<UIPress>, with e: UIPressesEvent?) {
        for p in P {
            if let f = fleche(p.type) { touche(f); minuteur?.invalidate(); minuteur = Timer.scheduledTimer(withTimeInterval: 0.42, repeats: false) { [weak self] _ in Task { @MainActor in self?.repete(f) } } }
            else if p.type == .select || p.type == .playPause { let ok = p.type == .select; longFait = false; long?.invalidate(); long = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { [weak self] _ in Task { @MainActor in guard let s = self, s.long != nil else { return }; s.longFait = true; s.touche(ok ? .okLong : .lectureLongue) } } }
            else if p.type != .menu { super.pressesBegan([p], with: e) }
        }
    }
    private func repete(_ f: Touche) { guard minuteur != nil else { return }; minuteur = Timer.scheduledTimer(withTimeInterval: 0.11, repeats: true) { [weak self] _ in Task { @MainActor in guard let s = self, s.minuteur != nil else { return }; s.touche(f, rep: true) } } }
    override func pressesEnded(_ P: Set<UIPress>, with e: UIPressesEvent?) {
        for p in P {
            if fleche(p.type) != nil { minuteur?.invalidate(); minuteur = nil }
            else if p.type == .select || p.type == .playPause { long?.invalidate(); long = nil; if !longFait { touche(p.type == .select ? .ok : .lecture) }; longFait = false }
            else if p.type == .menu { touche(.retour) } else { super.pressesEnded([p], with: e) }
        }
    }
    override func pressesCancelled(_ P: Set<UIPress>, with e: UIPressesEvent?) { minuteur?.invalidate(); minuteur = nil; long?.invalidate(); long = nil; longFait = false }

    /// glisser sur la surface tactile de la télécommande : un cran tous les 260 points
    @objc private func glisser(_ g: UIPanGestureRecognizer) {
        if g.state == .began { glisse = .zero }; let t = g.translation(in: view), dx = t.x - glisse.x, dy = t.y - glisse.y, c = 260.0
        if abs(dx) > abs(dy) { if abs(dx) > c { glisse = t; touche(dx > 0 ? .droite : .gauche) } } else if abs(dy) > c, lecteur == nil || fiche != nil || barre != nil { glisse = t; touche(dy > 0 ? .bas : .haut) }
    }

    @objc private func dort() { montreApercu("", .zero); if let l = lecteur, !l.moteur.enPause { l.direct ? fermeLecteur() : l.moteur.pause(true) }; js("window.onAppHide&&onAppHide()"); dormi = Date() }
    @objc private func revient() { if lecteur == nil, Interface.active != Interface.enCours { demarre() } else if lecteur == nil, -dormi.timeIntervalSinceNow > 21600 { nouveaute(); js("window.onTvResume&&onTvResume()") } else if lecteur == nil { js("window.onTvResume&&onTvResume()") }; becomeFirstResponder() }
}

struct Choix { let nom: String, couleur: UIColor?, fait: () -> Void; init(_ n: String, _ c: UIColor?, _ f: @escaping () -> Void) { nom = n; couleur = c; fait = f } }

/// Une rangée de choix en bas de l'écran.
@MainActor final class Barre: UIView {
    var fini: (() -> Void)?; private let L: [Choix], pile = UIStackView(), defile = UIScrollView(); private var i = 0
    init(_ t: String, _ L: [Choix], largeur w: CGFloat) {
        self.L = L; super.init(frame: CGRect(x: 0, y: 0, width: w, height: 270)); let f = UIVisualEffectView(effect: UIBlurEffect(style: .dark)); f.frame = bounds; addSubview(f)
        let l = UILabel(frame: CGRect(x: 90, y: 34, width: w - 180, height: 44)); l.text = t; l.font = .systemFont(ofSize: 32, weight: .semibold); l.textColor = UIColor(white: 1, alpha: 0.75); addSubview(l)
        defile.frame = CGRect(x: 0, y: 100, width: w, height: 110); defile.clipsToBounds = false; addSubview(defile); pile.spacing = 22; defile.addSubview(pile)
        for c in L { let b = UILabel(); let s = NSMutableAttributedString(string: "    "); if let k = c.couleur { s.append(NSAttributedString(string: "●  ", attributes: [.foregroundColor: k])) }; s.append(NSAttributedString(string: c.nom + "    ")); b.attributedText = s; b.font = .systemFont(ofSize: 32, weight: .medium); b.layer.cornerRadius = 40; b.clipsToBounds = true; b.heightAnchor.constraint(equalToConstant: 80).isActive = true; pile.addArrangedSubview(b) }
        let z = pile.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize); pile.frame = CGRect(x: 90, y: 12, width: z.width, height: 80); pile.layoutIfNeeded(); defile.contentSize = CGSize(width: z.width + 180, height: 110); peint()
    }
    required init?(coder: NSCoder) { nil }
    private func peint() {
        for (n, v) in pile.arrangedSubviews.enumerated() { guard let b = v as? UILabel else { continue }; let s = n == i; b.backgroundColor = s ? .white : UIColor(white: 1, alpha: 0.14); let a = NSMutableAttributedString(attributedString: b.attributedText ?? NSAttributedString()); let c = L[n].couleur != nil ? 7 : 0; a.addAttribute(.foregroundColor, value: s ? UIColor.black : UIColor.white, range: NSRange(location: c, length: a.length - c)); b.attributedText = a; b.transform = s ? CGAffineTransform(scaleX: 1.05, y: 1.05) : .identity }
        if let v = pile.arrangedSubviews[safe: i] { let x = max(0, min(defile.contentSize.width - defile.bounds.width, pile.frame.minX + v.frame.midX - defile.bounds.width / 2)); defile.setContentOffset(CGPoint(x: x, y: 0), animated: window != nil) }
    }
    func touche(_ t: Touche) { switch t { case .gauche: i = max(0, i - 1); peint(); case .droite: i = min(L.count - 1, i + 1); peint(); case .ok: let c = L[safe: i]; fini?(); c?.fait(); case .retour, .lecture: fini?(); default: break } }
}
extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }

/// Dans le simulateur seulement : rejoue une suite de touches pour vérifier l'application à chaque compilation.
@MainActor enum Essais {
    static func lance(_ e: Ecran) {
        #if targetEnvironment(simulator)
        let a = ProcessInfo.processInfo.arguments; guard let i = a.firstIndex(of: "-suite"), i + 1 < a.count else { return }
        Task { for m in a[i + 1].components(separatedBy: "~") {
            if let n = Double(m) { try? await Task.sleep(nanoseconds: UInt64(n * 1e9)); continue }
            if m.hasPrefix("js:") { e.js(String(m.dropFirst(3))) } else if let t = ["H": Touche.haut, "B": .bas, "G": .gauche, "D": .droite, "O": .ok, "L": .okLong, "R": .retour, "P": .lecture, "M": .lectureLongue][m] { e.touche(t) }
            try? await Task.sleep(nanoseconds: 700_000_000) } }
        #endif
    }
}
