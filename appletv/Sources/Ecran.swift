import UIKit
import AVFoundation

enum Touche { case haut, bas, gauche, droite, ok, okLong, retour, lecture, lectureLongue }

/// L'écran unique : la page AND TV, l'aperçu, le lecteur, la fiche des boutons de couleur et la barre de choix.
@MainActor final class Ecran: UIViewController, UIGestureRecognizerDelegate {
    private var toile: Toile?, fiche: Toile?, ficheVerte = false, fichePrete = false, attente: [String] = []
    private var lecteur: Lecteur?, apercu: Moteur?, barre: Barre?
    private let avis = UILabel(), rideau = UIImageView(), ouverture = Ouverture(frame: UIScreen.main.bounds), clef = UserDefaults.standard
    private var K: CGFloat { view.bounds.width / 1280 }
    private var dormi = Date()
    private var neuf = true, erreurs: [String] = [], minuteur: Timer?, long: Timer?, longFait = false, cacheAvis: Task<Void, Never>?, glisse = CGPoint.zero, rideauLa = true

    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = UIColor(red: 0.03, green: 0.03, blue: 0.045, alpha: 1)
        rideau.frame = view.bounds; rideau.backgroundColor = view.backgroundColor; view.addSubview(rideau); ouverture.frame = view.bounds; view.addSubview(ouverture)
        avis.font = .systemFont(ofSize: 30, weight: .medium); avis.textColor = .white; avis.textAlignment = .center; avis.numberOfLines = 0; avis.backgroundColor = UIColor(white: 0.12, alpha: 0.95); avis.layer.cornerRadius = 26; avis.clipsToBounds = true; avis.alpha = 0; view.addSubview(avis)
        let p = UIPanGestureRecognizer(target: self, action: #selector(glisser)); p.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]; view.addGestureRecognizer(p)
        NotificationCenter.default.addObserver(self, selector: #selector(dort), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(revient), name: UIApplication.willEnterForegroundNotification, object: nil)
        let T = Telephone.commun; T.page = { Interface.telephone() }; T.icone = { (try? Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Page/tel-icone.png"))) ?? Data() }
        T.agit = { [weak self] f, a in await self?.telephone(f, a) ?? Data("{}".utf8) }; T.demarre()
        Partout.commun.repond = { [weak self] m, u, b in await self?.sony(u, b) ?? (502, "application/json", Data("{}".utf8)) }; Partout.commun.demarre(); demarre(); Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { _ in Telephone.commun.veille() }
    }
    override var canBecomeFirstResponder: Bool { true }
    override func viewDidAppear(_ a: Bool) { super.viewDidAppear(a); becomeFirstResponder(); Essais.lance(self) }

    /* ---- la page ---- */
    private func lit(_ k: String) -> Any { (clef.string(forKey: k)).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } ?? [String: Any]() }
    private func demarre() {
        Interface.commence()
        toile?.vue.removeFromSuperview(); toile = nil
        var T: [String: Any] = ["version": Appareil.version, "neuf": neuf, "cats": Pont.caches(), "journal": clef.string(forKey: "journal") ?? "", "syn": Sony.synchro, "bt": Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0]; neuf = false
        for k in ["ui", "sens", "reprise", "vu"] { T[k] = lit(k) }; if clef.string(forKey: "miroir") != nil { T["miroir"] = lit("miroir") }
        guard let js = Interface.script(),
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
            let pret = (r as? String) == "ok"; if s.rideauLa { s.ouverture.avance(r as? String ?? "") }
            if pret && (!s.rideauLa || s.ouverture.assez) || n > 60 { if s.rideauLa, let v = s.toile?.vue { s.ouverture.ouvre(v) { [weak s] in s?.rideauLa = false; s?.rideau.alpha = 0 } } else { UIView.animate(withDuration: 0.45) { s.toile?.vue.alpha = 1 } }; if (r as? String) == "ok" { Interface.bonne() }; s.nouveaute(); s.toile?.js("innerWidth+'x'+innerHeight") { r, _ in NSLog("ANDTV page %@, interface %d", r as? String ?? "?", Interface.enCours) } } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { s.leve(n + 1) } } }
    }
    private func nouveaute() { Task { try? await Task.sleep(nanoseconds: 20_000_000_000); if let n = await Interface.cherche() { dit("Interface \(n) prête : elle s'affichera au prochain démarrage") } } }
    private func echec() { ouverture.removeFromSuperview(); let l = UILabel(frame: view.bounds.insetBy(dx: 200, dy: 200)); l.numberOfLines = 0; l.textAlignment = .center; l.font = .systemFont(ofSize: 40); l.textColor = .white; l.text = "Cette version de tvOS ne permet pas d'afficher AND TV.\n\n\(Appareil.modele), tvOS \(UIDevice.current.systemVersion)\nEnvoie une photo de cet écran."; view.addSubview(l) }
    func js(_ s: String) { toile?.js(s) }

    private func repond(_ m: String) -> String {
        guard let a = (try? JSONSerialization.jsonObject(with: Data(m.utf8))) as? [Any], let n = a.first as? String else { return "" }; let s = { (i: Int) in i < a.count ? a[i] as? String ?? "" : "" }
        switch n {
        case "cache": return (try? String(contentsOf: Pont.cache(s(1)), encoding: .utf8)) ?? ""
        case "place": return Pont.place()
        case "tel": return Sony.ici().map { "http://\($0):\(Telephone.port)" } ?? ""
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
        case "rend": rendus.removeValue(forKey: s(1))?.resume(returning: s(2))
        case "joue": if let o = a.last as? [String: Any] { joue(o) }
        case "refuse": lecteur?.refuse(s(1))
        case "programme": if a.count > 2, let L = a[2] as? [[String: Any]] { lecteur?.programme(s(1), L) }
        case "ferme": fermeLecteur()
        case "film": lecteur?.film(s(1))
        case "quitte": sort()
        case "synchro": let main = d(2) == 1; if main || Sony.synchro { let j = s(1); Task { await synchronise(j, main) } }
        case "apercu": montreApercu(s(1), CGRect(x: d(2), y: d(3), width: d(4), height: d(5)), d(6))
        case "pousse": if fichePrete { fiche?.js("maj(\(s(1)))") } else { attente.append(s(1)) }
        case "fiche": fermeFiche(dit: false)
        case "moment": lecteur?.moment(d(1) / 1000)
        case "resultat": if let l = lecteur { l.montreResultat(!l.tout, barre: fiche == nil) }
        case "ruban": if let l = lecteur { if l.filmLa { fermeFiche(dit: true); l.ouvreRuban() } else { dit("Le film du match n'est pas encore prêt. Nouvel essai dans quelques secondes.") } }
        case "clavier": clavier(s(1), s(2), secret: (a[3] as? Bool) ?? false) { [weak self] t in self?.js("__texte(\(enJS(t)))") }
        case "reglages": reglages(code: (a[1] as? Bool) ?? false, tmdb: (a[2] as? Bool) ?? false)
        case "telephone": montrePanneau()
        case "maj": majMain()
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
        m.joue([u], depart: 0, direct: u.contains("/live/"), presse: true)
    }
    private func joue(_ o: [String: Any]) {
        let avant = apercu != nil, garde = apercu?.cede(pour: o["u"] as? String ?? ""); montreApercu("", .zero); if lecteur != nil, let f = fiche, f.vue.superview != nil, (o["u"] as? String) != lecteur?.adresse { fermeFiche(dit: true) }
        if let l = lecteur { l.joue(o, reserve: garde); return }
        let l = Lecteur(frame: view.bounds); lecteur = l; view.insertSubview(l, belowSubview: avis); js("window.onAppHide&&onAppHide()")
        l.versPage = { [weak self] in self?.js($0) }; l.dire = { [weak self] in self?.dit($0) }; l.ferme = { [weak self] in self?.fermeLecteur() }; l.menu = { [weak self] _ in self?.menuLecteur() }; l.ordonne = { [weak self] o in switch o { case "info": self?.ouvreFiche(verte: false); case "replay": self?.ouvreFiche(verte: true); case "son": self?.pistes(false); case "st": self?.pistes(true); default: self?.menuLecteur() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + (avant && garde == nil ? 0.8 : 0)) { [weak l] in if let l { l.joue(o, reserve: garde) } else { garde?.arrete() } }   // un seul flux à la fois chez beaucoup de fournisseurs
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
    private func choix(_ t: String, _ L: [Choix], menu: String = "Menu fermer", retour: (() -> Void)? = nil) { barre?.removeFromSuperview(); let b = Barre(t, L, largeur: view.bounds.width, menu: menu); b.retour = retour; b.frame.origin = CGPoint(x: 0, y: view.bounds.height - b.bounds.height); view.addSubview(b); barre = b; b.fini = { [weak self, weak b] in b?.removeFromSuperview(); if self?.barre === b { self?.barre = nil } } }
    private static let rouge = UIColor(red: 1, green: 0.23, blue: 0.27, alpha: 1), vert = UIColor(red: 0.2, green: 0.8, blue: 0.4, alpha: 1), jaune = UIColor(red: 1, green: 0.8, blue: 0.1, alpha: 1), bleu = UIColor(red: 0.2, green: 0.55, blue: 1, alpha: 1)
    /// bouton Menu : les options de la page, ou un retour si une fenêtre est ouverte
    private func options() {
        toile?.js("__options()") { [weak self] r, _ in guard let s = self, s.lecteur == nil, s.barre == nil else { return }
            guard let t = r as? String, let o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [String: Any], let L = o["L"] as? [[String: Any]], !L.isEmpty else { s.toile?.js("window.onTvBack?String(onTvBack()):'true'") { r, _ in if (r as? String) == "false" { s.sort() } }; return }
            s.choix(o["t"] as? String ?? "", L.enumerated().map { n, x in Choix(x["n"] as? String ?? "", nil, icone: x["ic"] as? String, groupe: x["g"] as? Int ?? 0, choisi: x["on"] as? Bool ?? false) { [weak s] in s?.js("__option(\(n))") } }) }
    }
    private func couleurs() {
        let c = { (n: String, k: UIColor, a: String) in Choix(n, k) { [weak self] in self?.js("window.onTvAction&&onTvAction('\(a)')") } }
        choix("Boutons de couleur", [c("Infos", Self.rouge, "info"), c("Guide TV", Self.vert, "guide"), c("Directs", Self.jaune, "chlist"), c("Menu", Self.bleu, "nav"), Choix("Réglages Apple TV", nil) { [weak self] in self?.js("__reglages()") }])
    }
    private func menuLecteur() {
        guard let l = lecteur else { return }; let rep = l.info["rep"] as? Bool ?? false, p = l.moteur.enPause, n = l.info["nb"] as? Int ?? 0, i = l.info["i"] as? Int ?? 0
        var L = [Choix("Fermer la vidéo", nil, icone: "xmark") { [weak self] in self?.fermeLecteur() }, Choix(p ? "Reprendre" : "Pause", nil, icone: p ? "play.fill" : "pause.fill") { [weak l] in l?.moteur.pause(!p) }, Choix(l.mesuresLa ? "Masquer les mesures" : "Mesures en direct", nil, icone: "waveform.path.ecg") { [weak l] in l?.montreMesures(!(l?.mesuresLa ?? true)) }]
        if l.surMatch { L += [Choix(l.tout ? "Suivre le score avec l'image" : "Voir le résultat du match", nil, icone: l.tout ? "play.rectangle" : "trophy", groupe: 1) { [weak l] in l?.montreResultat(!(l?.tout ?? true)) }] }
        if l.filmLa { L += [Choix("Caler la minute sur l'image", nil, icone: "slider.horizontal.below.rectangle", groupe: 1) { [weak l] in l?.ouvreRuban() }, Choix("Lire le chrono de l'image", nil, icone: "timer", groupe: 1) { [weak l] in l?.chercheChrono() }] }
        if l.direct || rep { L += [Choix("Fiche du match", Self.rouge, groupe: 1) { [weak self] in self?.ouvreFiche(verte: false) }] }
        if l.direct { L += [Choix("Replays", Self.vert, groupe: 1) { [weak self] in self?.ouvreFiche(verte: true) }] }
        if l.direct, n > 1 { L += [Choix("Chaîne suivante", nil, icone: "chevron.up", groupe: 1) { [weak self] in self?.js("__lecteur('zap',1)") }, Choix("Chaîne précédente", nil, icone: "chevron.down", groupe: 1) { [weak self] in self?.js("__lecteur('zap',-1)") }] }
        if !l.direct { L += [Choix("Depuis le début", nil, icone: "backward.end.fill", groupe: 1) { [weak l] in l?.vaA(0) }]; if i + 1 < n, rep || l.adresse.contains("/series/") { L += [Choix(rep ? "Programme suivant" : "Épisode suivant", nil, icone: "forward.end.fill", groupe: 1) { [weak self] in self?.js("__lecteur('zap',1)") }] } }
        L += [Choix("Langue", nil, icone: "waveform", groupe: 2) { [weak self] in self?.pistes(false) }, Choix("Sous-titres", nil, icone: "captions.bubble", groupe: 2) { [weak self] in self?.pistes(true) }, Choix(l.moteur.rempli ? "Image entière" : "Remplir l'écran", nil, icone: "aspectratio", groupe: 2) { [weak l] in l?.moteur.rempli.toggle() }]
        choix(l.info["n"] as? String ?? "", L, menu: "Menu quitter la vidéo") { [weak self] in self?.fermeLecteur() }
    }
    private func pistes(_ st: Bool) { guard let l = lecteur else { return }; Task { let P = await l.moteur.pistes(sousTitres: st); guard !P.isEmpty else { return dit(st ? "Pas de sous-titres sur cette source" : "Une seule langue sur cette source") }; choix(st ? "Sous-titres" : "Langue", P.map { p in Choix(p.nom, nil, choisi: p.choisie, p.prend) }) } }

    private func reglages(code: Bool, tmdb: Bool) {
        choix("Réglages Apple TV", [
            Choix("Télécommande iPhone", nil, icone: "iphone") { [weak self] in self?.montrePanneau() },
            Choix("Mises à jour", nil, icone: "arrow.down.circle") { [weak self] in self?.majMain() },
            Choix("Importer de ma télé Sony", nil) { [weak self] in self?.importe() },
            Choix(code ? "Changer le code des parents" : "Créer le code des parents", nil) { [weak self] in self?.clavier("Nouveau code : 4 à 8 chiffres", "", secret: true, chiffres: true) { t in self?.toile?.js("__tvosCode(\(enJS(t)))") { r, _ in self?.dit((r as? String) == "1" ? "Code enregistré" : "Il faut 4 à 8 chiffres") } } },
            Choix("Même historique que ma Sony", nil, icone: "arrow.triangle.2.circlepath", choisi: Sony.synchro) { [weak self] in self?.menuSynchro() },
            code ? Choix("Retirer le code", nil) { [weak self] in self?.js("__tvosCode('')"); self?.dit("Code retiré") } : nil,
            Choix(tmdb ? "Changer la clé TMDB" : "Ajouter la clé TMDB", nil) { [weak self] in self?.clavier("Clé TMDB", "", secret: false) { t in self?.js("__tvosTmdb(\(enJS(t)))") } },
            Choix("Diagnostic", nil) { [weak self] in self?.dit("AND TV \(Appareil.version), interface \(Interface.enCours)\n\(Appareil.modele), tvOS \(UIDevice.current.systemVersion)\nAdresse \(Sony.ici() ?? "inconnue")\n" + (self?.erreurs.last ?? "Aucune erreur relevée"), 14) }].compactMap { $0 })
    }
    /* ---- même historique que la Sony ---- */
    private func menuSynchro() {
        if !Sony.synchro { return lanceSynchro() }; let f = RelativeDateTimeFormatter(); f.locale = Locale(identifier: "fr_FR")
        choix(Sony.derniere.map { "Synchronisé avec la Sony " + f.localizedString(for: $0, relativeTo: Date()) } ?? "En attente de la Sony", [Choix("Synchroniser maintenant", nil, icone: "arrow.triangle.2.circlepath") { [weak self] in self?.lanceSynchro() }, Choix("Arrêter", nil, icone: "xmark") { [weak self] in self?.arreteSynchro() }])
    }
    private func lanceSynchro() { Sony.synchro = true; dit("Recherche de la Sony sur le Wi-Fi…", 20); js("window.__synOn&&(__synOn(1),__synchro(1))") }
    private func arreteSynchro() { Sony.synchro = false; js("window.__synOn&&__synOn(0)"); dit("Synchronisation arrêtée. Rien n'est effacé.") }
    private func synchronise(_ j: String, _ main: Bool) async {
        switch await Sony.echange(j, main: main) {
        case .fait(let r): NSLog("ANDTV synchro faite, %d octets", r.utf8.count); js("window.__synRetour&&__synRetour(\(r),\(main ? 1 : 0))")
        case .absente: if main { dit("Sony introuvable pour l'instant : allume-la, ouvre AND TV dessus et vérifie qu'elle est sur le même réseau. La synchronisation se fera toute seule dès qu'elle répondra.", 9) }
        case .vieille: if main { dit("La Sony a besoin de la version 31.0 d'AND TV pour synchroniser", 8) }
        }
    }
    private func importe() {
        dit("Recherche de la télé Sony sur le Wi-Fi…", 20)
        Task { if let ip = await Sony.cherche() { await recupere(ip) } else { dit("Télé non trouvée : allume-la et ouvre AND TV dessus"); clavier("Adresse de la télé Sony, par exemple 192.168.1.20", "", secret: false) { [weak self] t in Task { await self?.recupere(t.trimmingCharacters(in: .whitespaces)) } } } }
    }
    private func recupere(_ ip: String) async {
        guard ip.range(of: "^\\d{1,3}(\\.\\d{1,3}){3}$", options: .regularExpression) != nil else { return dit("Adresse incorrecte") }
        dit("Télé trouvée (\(ip)), lecture du catalogue…", 20)
        Sony.retient(ip); do { let (c, v) = try await Sony.lit(ip); toile?.js("__importe(\(enJS(c)),\(enJS(v)))") { [weak self] r, _ in if (r as? String) == "1" { self?.dit("Catalogue et favoris repris de la Sony", 6); DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self?.demarre() } } else { self?.dit(r as? String ?? "Import impossible", 9) } } }
        catch { dit("La télé ne répond pas : \(error.localizedDescription)", 9) }
    }
    private func clavier(_ t: String, _ v: String, secret: Bool, chiffres: Bool = false, _ fin: @escaping (String) -> Void) {
        let a = UIAlertController(title: t, message: nil, preferredStyle: .alert); a.addTextField { f in f.text = v; f.isSecureTextEntry = secret; f.keyboardType = chiffres ? .numberPad : .default }
        seqSaisie += 1; saisie = (a, t, secret, fin)
        a.addAction(UIAlertAction(title: "Valider", style: .default) { [weak self, weak a] _ in self?.saisie = nil; fin(a?.textFields?.first?.text ?? ""); self?.becomeFirstResponder() }); a.addAction(UIAlertAction(title: "Annuler", style: .cancel) { [weak self] _ in self?.saisie = nil; self?.becomeFirstResponder() }); present(a, animated: true)
    }
    func dit(_ s: String, _ n: Double = 4) {
        guard !s.isEmpty else { return }; avis.text = s; let w = min(1300, view.bounds.width - 300), z = avis.sizeThatFits(CGSize(width: w - 90, height: 700)); avis.frame = CGRect(x: (view.bounds.width - z.width - 90) / 2, y: 70, width: z.width + 90, height: z.height + 44); view.bringSubviewToFront(avis); avis.alpha = 1
        cacheAvis?.cancel(); cacheAvis = Task { try? await Task.sleep(nanoseconds: UInt64(n * 1e9)); if !Task.isCancelled { UIView.animate(withDuration: 0.3) { self.avis.alpha = 0 } } }
    }

    /* ---- mises à jour depuis GitHub : l'interface est remplacée tout de suite, l'application par atvloadly ---- */
    private func majMain() {
        dit("Recherche sur GitHub…", 20)
        Task { let n = await Interface.cherche(); let a = Interface.appli
            if let n { dit("Interface \(n) installée"); try? await Task.sleep(nanoseconds: 1_200_000_000); if lecteur == nil { demarre() } }
            else { dit("L'interface est à jour (\(Interface.nom))" + (a.map { "\nApplication \($0) disponible : atvloadly l'installera" } ?? "\nApplication \(Appareil.version) à jour"), 8) } }
    }

    /* ---- télécommande du téléphone ---- */
    private var saisie: (UIAlertController, String, Bool, (String) -> Void)?, panneau: UIView?, guetteur: Timer?
    private func montrePanneau() {
        fermePanneau(); guard let ip = Sony.ici() else { return dit("Connecte l'Apple TV au Wi-Fi ou à la box") }; let a = "http://\(ip):\(Telephone.port)", c = Telephone.commun.code(true), code = Partout.ouvre(), large = Partout.joli
        let p = UIView(frame: view.bounds); p.backgroundColor = UIColor(red: 0.03, green: 0.04, blue: 0.07, alpha: 1); let w = view.bounds.width, h = view.bounds.height, y0 = h / 2 - 460
        func l(_ s: String, _ x: CGFloat, _ y: CGFloat, _ L: CGFloat, _ t: CGFloat, _ g: UIFont.Weight, _ al: CGFloat = 1, _ H: CGFloat = 60) { let e = UILabel(frame: CGRect(x: x, y: y, width: L, height: H)); e.numberOfLines = 0; e.text = s; e.font = .systemFont(ofSize: t, weight: g); e.textColor = UIColor(white: 1, alpha: al); e.adjustsFontSizeToFitWidth = true; p.addSubview(e) }
        func qr(_ s: String, _ x: CGFloat, _ y: CGFloat, _ T: CGFloat) { let q = UIImageView(frame: CGRect(x: x, y: y, width: T, height: T)); q.backgroundColor = .white; q.layer.cornerRadius = 26; q.clipsToBounds = true; q.layer.magnificationFilter = .nearest; q.contentMode = .center
            if let f = CIFilter(name: "CIQRCodeGenerator") { f.setValue(Data(s.utf8), forKey: "inputMessage"); f.setValue("M", forKey: "inputCorrectionLevel"); if let o = f.outputImage { let k = floor((T - 50) / o.extent.width), t = o.transformed(by: CGAffineTransform(scaleX: k, y: k)); if let g = CIContext().createCGImage(t, from: t.extent) { q.image = UIImage(cgImage: g) } } }; p.addSubview(q) }
        l("Télécommande", 140, y0, w - 280, 68, .bold, 1, 84); l("Scanne un des deux codes avec l'appareil photo de ton téléphone.", 140, y0 + 90, w - 280, 32, .regular, 0.75, 46)
        let xa: CGFloat = 140, xb = w * 0.56, y = y0 + 190; l("Partout", xa, y, 760, 46, .semibold); l("iPhone, Android, tablette ou ordinateur, à la maison et dehors.", xa, y + 58, 820, 30, .regular, 0.75, 44); qr("https://aliand0810.github.io/Telecommande/apple-tv.html#apple=" + code, xa, y + 130, 400)
        l("Sans appareil photo, ouvre", xa, y + 556, 820, 26, .regular, 0.6, 36); l("aliand0810.github.io/Telecommande/apple-tv.html", xa, y + 592, 820, 34, .semibold, 1, 46); l("puis entre  " + large, xa, y + 640, 820, 34, .semibold, 1, 46)
        l("Seulement à la maison", xb, y, 700, 46, .semibold); l("Marche même sans Internet, sur ce Wi-Fi.", xb, y + 58, 720, 30, .regular, 0.75, 44); qr(a + "/#k=" + Telephone.cle, xb, y + 130, 400)
        l("Sans appareil photo, ouvre", xb, y + 556, 720, 26, .regular, 0.6, 36); l(a, xb, y + 592, 720, 34, .semibold, 1, 46); l("puis entre  " + c.prefix(3) + " " + c.suffix(3), xb, y + 640, 720, 34, .semibold, 1, 46)
        l("Une touche de la télécommande ferme cette page.", 140, y + 724, w - 280, 26, .regular, 0.55, 36)
        view.addSubview(p); panneau = p; let d = Date(); guetteur = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in if self?.panneau != nil, max(Telephone.commun.vu, Partout.commun.vu) > d { self?.fermePanneau(); self?.dit("Téléphone relié") } } }
    }
    private func fermePanneau() { guard let p = panneau else { return }; p.removeFromSuperview(); panneau = nil; guetteur?.invalidate(); guetteur = nil; _ = Telephone.commun.code(false) }
    private func page(_ f: String, _ a: [String: Any]) async -> [String: Any] {
        guard let t = toile, !rideauLa else { return ["err": "AND TV démarre"] }; let j = (try? JSONSerialization.data(withJSONObject: a)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        let s: String = await withCheckedContinuation { c in t.js("window.__tel?__tel(\(enJS(f)),\(enJS(j))):'{}'") { r, _ in c.resume(returning: r as? String ?? "{}") } }
        return (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] ?? [:]
    }
    func telephone(_ f: String, _ a: [String: Any]) async -> Data {
        var r: [String: Any] = ["ok": 1]; let i = (a["i"] as? NSNumber)?.intValue ?? -1
        switch f {
        case "touche":
            let T: [String: Touche] = ["H": .haut, "B": .bas, "G": .gauche, "D": .droite, "O": .ok, "L": .okLong, "R": .retour, "P": .lecture, "M": .lectureLongue]
            if saisie != nil { if a["k"] as? String == "R" { annuleSaisie() } } else if let t = T[a["k"] as? String ?? ""] { touche(t, rep: a["rep"] as? Bool ?? false) }
        case "action": let n = a["n"] as? String ?? ""; if lecteur == nil, ["info", "guide", "chlist", "nav"].contains(n) { js("window.onTvAction&&onTvAction('\(n)')") } else if lecteur != nil, n == "info" || n == "guide" { if fiche == nil { ouvreFiche(verte: n == "guide") } else { fermeFiche(dit: true) } }
        case "options": if let b = barre { b.touche(.bas) } else if lecteur != nil { menuLecteur() } else { options() }
        case "choix": barre?.prend(i)
        case "texte": let t = String((a["t"] as? String ?? "").prefix(4000)); if let s = saisie { s.0.textFields?.first?.text = t; if a["fin"] as? Bool == true { saisie = nil; s.0.dismiss(animated: true) { [weak self] in s.3(t); self?.becomeFirstResponder() } } } else { r = await page("texte", a) }
        case "video": if let l = lecteur { switch a["op"] as? String { case "pause": l.moteur.pause(!l.moteur.enPause); case "ferme": fermeLecteur(); case "moment": if l.surMatch { l.vaA((a["s"] as? NSNumber)?.doubleValue ?? 0) }; case "va": l.vaA((a["s"] as? NSNumber)?.doubleValue ?? 0); case "zap": js("__lecteur('zap',\(i == 1 ? 1 : -1))"); case "resultat": l.montreResultat(!l.tout); case "texte": l.regleTexte((a["s"] as? NSNumber)?.intValue ?? 0); case "chrono": l.chercheChrono(); case "decale": l.glisse(max(-600, min(600, (a["s"] as? NSNumber)?.doubleValue ?? 0))); case "periode": l.changePeriode(((a["s"] as? NSNumber)?.intValue ?? 1) > 0 ? 1 : -1); default: break } }
        case "film": if let F = lecteur?.filmJson { r["film"] = F }
        case "mesure": if let l = lecteur { if let b = a["ecran"] as? Bool { l.montreMesures(b) }; r = l.moteur.mesure.json; r["n"] = l.info["n"] as? String ?? ""; r["ecran"] = l.mesuresLa } else { r = ["rien": 1] }
        case "synchro": switch a["op"] as? String { case "lance": lanceSynchro(); try? await Task.sleep(nanoseconds: 2_500_000_000); case "stop": arreteSynchro(); default: break }; r["on"] = Sony.synchro; if let t = Sony.derniere { r["il"] = Int(-t.timeIntervalSinceNow) }
        case "partout": switch a["op"] as? String { case "ouvre": _ = Partout.ouvre(); case "nouveau": Partout.change(); case "coupe": Partout.ferme(); default: break }; r["code"] = Partout.code; r["joli"] = Partout.joli; r["relie"] = Partout.commun.relie
        case "maj": if a["op"] as? String == "cherche" { let n = await Interface.cherche(); r["neuve"] = n ?? ""; if n != nil, lecteur == nil { demarre() } }; r["ui"] = Interface.nom; r["app"] = Appareil.version; r["appNeuve"] = Interface.appli ?? ""
        case "etat":
            r = await page("etat", [:]); r["app"] = Appareil.version; if let l = lecteur { r["video"] = l.resume }; if let b = barre { r["barre"] = ["t": b.titre, "L": b.noms, "i": b.rangActif] }; if let s = saisie { r["saisie"] = ["t": s.1, "secret": s.2, "v": s.2 ? "" : s.0.textFields?.first?.text ?? ""] }
        default: r = await page(f, a) }
        return (try? JSONSerialization.data(withJSONObject: r)) ?? Data("{}".utf8)
    }

    /* ---- 1.7 : le langage de la télécommande de la Sony (/api/…). Ce qui touche à la vidéo est répondu ici, le reste par la page. ---- */
    private var rendus: [String: CheckedContinuation<String, Never>] = [:], seqSaisie = 0
    private func pageSony(_ u: String, _ b: String = "") async -> String {
        guard let t = toile, !rideauLa else { return "{\"err\":\"AND TV démarre\"}" }; let id = UUID().uuidString
        return await withCheckedContinuation { c in rendus[id] = c
            t.js("window.__sony?(__sony(\(enJS(id)),\(enJS(u)),\(enJS(b))),1):0") { [weak self] r, _ in if (r as? NSNumber)?.intValue != 1, r as? String != "1" { self?.rendus.removeValue(forKey: id)?.resume(returning: "{\"err\":\"Interface à mettre à jour\"}") } }
            Task { [weak self] in try? await Task.sleep(nanoseconds: 45_000_000_000); self?.rendus.removeValue(forKey: id)?.resume(returning: "{\"err\":\"La télé met trop de temps à répondre\"}") } }
    }
    private func objet(_ s: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] ?? [:] }
    func sony(_ u: String, _ b: String) async -> (Int, String, Data) {
        let ty = "application/json; charset=utf-8", c = URLComponents(string: u), p = String((c?.path ?? "").dropFirst(5)); var q: [String: String] = [:]; for x in c?.queryItems ?? [] { q[x.name] = x.value ?? "" }
        let v = Double(q["v"] ?? "") ?? 0; var r: [String: Any] = ["ok": true]
        switch p {
        case "status": r = objet(await pageSony("/api/status")); r["ok"] = true; r["plate"] = "atv"; if r["ver"] == nil { r["ver"] = "31.4"; r["adb"] = "ok" }; r["model"] = Appareil.modele; r["app"] = Appareil.version; r["ui"] = Interface.nom; r["ip"] = Sony.ici() ?? ""
        case "etat": r["ecran"] = true; r["lecteur"] = lecteur != nil; r["ouverte"] = true; r["tels"] = [Any]()
        case "now":
            guard let l = lecteur else { r = ["playing": false]; break }; let e = l.resume, d = e["dir"] as? Bool ?? false; r = objet(await pageSony("/api/ici")); r["playing"] = true; r["live"] = d; r["title"] = e["n"]; r["logo"] = e["logo"]; r["paused"] = e["pause"]
            r["pos"] = (e["pos"] as? Int ?? 0) * 1000; r["dur"] = (e["dur"] as? Int ?? 0) * 1000; r["seekable"] = !d && (e["dur"] as? Int ?? 0) > 0; r["nextIn"] = -1; if r["ix"] is NSNull { r["ix"] = nil }
        case "key": await toucheSony(q["k"] ?? "", long: q["long"] == "1"); r["via"] = "atv"
        case "ctl":
            guard let l = lecteur else { r["ok"] = false; break }
            switch q["a"] ?? "" { case "toggle": l.moteur.pause(!l.moteur.enPause); case "seek": l.vaA(v / 1000); case "by": l.vaA(l.place + v / 1000); case "next", "nextnow": js("__lecteur('zap',1)"); case "prev": js("__lecteur('zap',-1)"); case "info": _ = await telephone("action", ["n": "info"]); case "tech": l.montreMesures(!l.mesuresLa); case "stop", "close": fermeLecteur(); default: break }
        case "tracks":
            guard let l = lecteur else { r = ["playing": false]; break }; let e = l.resume; r["playing"] = true; r["title"] = e["n"]; r["live"] = e["dir"]
            for (k, st) in [("audio", false), ("subs", true)] { r[k] = await l.moteur.pistes(sousTitres: st).enumerated().map { ["i": $0.offset, "n": $0.element.nom, "sel": $0.element.choisie] } }
        case "track": if let l = lecteur, let i = Int(q["i"] ?? ""), let t = await l.moteur.pistes(sousTitres: q["type"] == "subs")[safe: i] { t.prend() } else { r["ok"] = false }
        case "match":
            guard let l = lecteur else { r = ["ok": 1, "match": false, "rep": false]; break }
            switch q["a"] ?? "" { case "film": r["film"] = l.filmJson; case "va": if l.surMatch { l.vaA(v / 1000) }; case "resultat": l.montreResultat(!l.tout); case "texte": l.regleTexte(Int(max(0, min(2, v)))); case "chrono": l.chercheChrono(); case "decale": l.glisse(max(-600, min(600, v))); case "periode": l.changePeriode(v > 0 ? 1 : -1); default: break }
            let e = l.resume; for k in ["match", "dir", "cale", "chrono", "lu", "x", "fv", "texte"] { r[k] = e[k] }; if let f = e["film"] as? [String: Any] { for (k, x) in f { r[k] = x } } else { r["match"] = false }; r["joue"] = !l.moteur.enPause; r["rep"] = l.rediff || l.surMatch; r["cherche"] = l.rediff && !l.surMatch
        case "kbd": if let s = saisie { r = ["on": true, "seq": seqSaisie, "label": s.1, "pw": s.2, "val": s.2 ? "" : s.0.textFields?.first?.text ?? ""] } else { r = ["on": false, "seq": seqSaisie] }
        case "text": if saisie != nil { _ = await telephone("texte", ["t": b, "fin": q["enter"] == "1"]); r["via"] = "atv" } else { return (200, ty, Data(await pageSony(u, b).utf8)) }
        default: return (200, ty, Data(await pageSony(u, b).utf8)) }
        return (200, ty, (try? JSONSerialization.data(withJSONObject: r)) ?? Data("{}".utf8))
    }
    private func toucheSony(_ k: String, long: Bool) async {
        let T: [String: Touche] = ["Up": .haut, "Down": .bas, "Left": .gauche, "Right": .droite, "Confirm": long ? .okLong : .ok, "Return": .retour, "Play": .lecture, "Pause": .lecture]
        if saisie != nil { if k == "Return" { annuleSaisie() }; return }; if let t = T[k] { return touche(t) }
        if panneau != nil { return fermePanneau() }
        switch k {
        case "Options": _ = await telephone("options", [:])
        case "PowerOff": if lecteur != nil { fermeLecteur() }; sort()
        case "VolumeUp", "VolumeDown", "Mute": guard let l = lecteur else { return dit("Le son se règle ici pendant une vidéo") }; if k == "Mute" { l.moteur.muet.toggle(); dit(l.moteur.muet ? "Son coupé" : "Son rétabli") } else { l.moteur.muet = false; l.moteur.volume += k == "VolumeUp" ? 5 : -5; dit("Son d'AND TV : \(l.moteur.volume) %") }
        case "Home": if lecteur != nil { fermeLecteur() }; _ = await pageSony("/api/touche?k=Home")
        case "Onda": break
        case "ChannelUp", "ChannelDown": if lecteur != nil { js("__lecteur('zap',\(k == "ChannelUp" ? 1 : -1))") }
        case "Rewind", "Forward": if let l = lecteur { l.vaA(l.place + (k == "Forward" ? 30 : -30)) }
        case "Red", "Green", "Display", "GGuide": if lecteur != nil { _ = await telephone("action", ["n": k == "Red" || k == "Display" ? "info" : "guide"]) } else { _ = await pageSony("/api/touche?k=" + k) }
        default: if k.range(of: "^[A-Za-z0-9]{2,12}$", options: .regularExpression) != nil { _ = await pageSony("/api/touche?k=" + k) } }
    }
    private func annuleSaisie() { guard let s = saisie else { return }; saisie = nil; s.0.dismiss(animated: true) { [weak self] in self?.becomeFirstResponder() } }

    /* ---- touches ---- */
    func touche(_ t: Touche, rep: Bool = false) {
        if panneau != nil { if !rep { fermePanneau() }; return }
        if let b = barre { b.touche(t); return }
        if let l = lecteur {
            if fiche != nil { let M = ficheVerte ? "__tm" : "__mi", c: [Touche: String] = [.haut: "U", .bas: "D", .gauche: "L", .droite: "R", .ok: "O"]
                if let x = c[t] { if !rep || t == .haut || t == .bas { js("window.\(M)&&\(M).touche('\(x)')") } } else if t == .retour { if ficheVerte { js("window.__tm&&__tm.touche('B')") } else { fermeFiche(dit: true) } } else if t == .lecture { l.moteur.pause(!l.moteur.enPause) }; return }
            if t == .retour, l.mesuresLa { l.montreMesures(false); return }
            l.touche(t, rep: rep); return
        }
        guard !rideauLa else { if t == .retour { sort() }; return }
        switch t {
        case .haut: js("__touche('ArrowUp',\(rep))"); case .bas: js("__touche('ArrowDown',\(rep))"); case .gauche: js("__touche('ArrowLeft',\(rep))"); case .droite: js("__touche('ArrowRight',\(rep))")
        case .ok: js("__ok()"); case .okLong: js("window.onTvLong&&onTvLong()"); case .lectureLongue: couleurs()
        case .lecture: options()
        case .retour: toile?.js("__haut()") { [weak self] r, _ in if (r as? String) != "1" { self?.options() } }
        }
    }
    /// retour à l'écran d'accueil de l'Apple TV
    private func sort() { let s = NSSelectorFromString("suspend"); if UIApplication.shared.responds(to: s) { UIApplication.shared.perform(s) } }

    private func fleche(_ t: UIPress.PressType) -> Touche? { switch t { case .upArrow: return .haut; case .downArrow: return .bas; case .leftArrow: return .gauche; case .rightArrow: return .droite; case .pageUp: return .haut; case .pageDown: return .bas; default: return nil } }
    override func pressesBegan(_ P: Set<UIPress>, with e: UIPressesEvent?) {
        for p in P {
            /* les touches P+ et P− des télécommandes qui en ont */
            if p.type == .pageUp || p.type == .pageDown, let l = lecteur, l.direct, fiche == nil, barre == nil { l.zap(p.type == .pageUp ? 1 : -1); continue }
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

    @objc private func dort() { NSLog("ANDTV en pause"); Telephone.commun.arrete(); Partout.commun.arrete(); fermePanneau(); montreApercu("", .zero); if let l = lecteur { if l.direct { fermeLecteur() } else if !l.moteur.enPause { l.moteur.pause(true) } }; js("window.onAppHide&&onAppHide()"); dormi = Date() }
    @objc private func revient() { NSLog("ANDTV de retour"); ouverture.reprends(); Telephone.commun.demarre(); Partout.commun.demarre(); if lecteur == nil, Interface.active != Interface.enCours { demarre() } else if lecteur == nil, -dormi.timeIntervalSinceNow > 21600 { nouveaute(); js("window.onTvResume&&onTvResume()") } else if lecteur == nil { js("window.onTvResume&&onTvResume()") }; js("window.__synchro&&__synchro()"); becomeFirstResponder() }
}

struct Choix {
    let nom: String, couleur: UIColor?, icone: String?, groupe: Int, choisi: Bool, fait: () -> Void
    init(_ n: String, _ c: UIColor?, icone i: String? = nil, groupe g: Int = 0, choisi k: Bool = false, _ f: @escaping () -> Void) { nom = n; couleur = c; icone = i; groupe = g; choisi = k; fait = f }
}

/// Une rangée d'options en bas de l'écran : gauche et droite pour choisir, OK pour valider, Menu ou bas pour fermer.
@MainActor final class Barre: UIView {
    var fini: (() -> Void)?, retour: (() -> Void)?; private let L: [Choix], defile = UIScrollView(), rang = UILabel(); private var i = 0, vues: [Pastille] = []
    init(_ t: String, _ L: [Choix], largeur w: CGFloat, menu: String) {
        self.L = L; super.init(frame: CGRect(x: 0, y: 0, width: w, height: 300)); titre = t; let f = UIVisualEffectView(effect: UIBlurEffect(style: .dark)); f.frame = bounds; addSubview(f); let v = UIView(frame: bounds); v.backgroundColor = UIColor(red: 0.03, green: 0.04, blue: 0.07, alpha: 0.72); addSubview(v)
        let l = UILabel(frame: CGRect(x: 90, y: 30, width: w - 420, height: 44)); l.text = t; l.font = .systemFont(ofSize: 32, weight: .semibold); l.textColor = .white; addSubview(l)
        rang.frame = CGRect(x: w - 310, y: 30, width: 220, height: 44); rang.textAlignment = .right; rang.font = .monospacedDigitSystemFont(ofSize: 27, weight: .medium); rang.textColor = UIColor(white: 1, alpha: 0.6); addSubview(rang)
        defile.frame = CGRect(x: 0, y: 90, width: w, height: 124); defile.clipsToBounds = false; addSubview(defile); var x: CGFloat = 90, g = L.first?.groupe ?? 0
        for c in L { if c.groupe != g { g = c.groupe; let s = UIView(frame: CGRect(x: x + 6, y: 36, width: 2, height: 52)); s.backgroundColor = UIColor(white: 1, alpha: 0.28); defile.addSubview(s); x += 32 }; let p = Pastille(c); p.frame.origin = CGPoint(x: x, y: 20); defile.addSubview(p); vues.append(p); x += p.bounds.width + 20 }
        defile.contentSize = CGSize(width: x + 70, height: 124)
        let a = UILabel(frame: CGRect(x: 90, y: 230, width: w - 180, height: 36)); a.text = "◀ ▶ choisir      OK valider      ▼ fermer      \(menu)"; a.font = .systemFont(ofSize: 25); a.textColor = UIColor(white: 1, alpha: 0.6); addSubview(a); peint(false)
    }
    required init?(coder: NSCoder) { nil }
    private func peint(_ anime: Bool = true) {
        rang.text = "\(i + 1) / \(L.count)"; let v = vues[safe: i]
        UIView.animate(withDuration: anime ? 0.16 : 0) { for (n, p) in self.vues.enumerated() { p.focus(n == self.i) } }
        if let v { let m = max(0, defile.contentSize.width - defile.bounds.width); defile.setContentOffset(CGPoint(x: max(0, min(m, v.center.x - defile.bounds.width / 2)), y: 0), animated: anime) }
    }
    var titre = ""
    var noms: [String] { L.map { $0.nom } }
    var rangActif: Int { i }
    func prend(_ n: Int) { guard L.indices.contains(n) else { return }; i = n; touche(.ok) }
    func touche(_ t: Touche) { switch t { case .gauche: if i > 0 { i -= 1; peint() }; case .droite: if i < L.count - 1 { i += 1; peint() }; case .ok: let c = L[safe: i]; fini?(); c?.fait(); case .retour: let r = retour; fini?(); r?(); case .lecture, .bas: fini?(); default: break } }
}
@MainActor private final class Pastille: UIView {
    private let t = UILabel(), im = UIImageView(), c: Choix
    init(_ c: Choix) {
        self.c = c; super.init(frame: .zero); t.text = c.nom; t.font = .systemFont(ofSize: 31, weight: .medium); t.sizeToFit(); var x: CGFloat = 32
        let n = c.choisi ? "checkmark" : c.couleur != nil ? "circle.fill" : c.icone
        if let n, let s = UIImage(systemName: n) { im.image = s; im.contentMode = .scaleAspectFit; let d: CGFloat = c.couleur != nil && !c.choisi ? 24 : 34; im.frame = CGRect(x: x, y: 42 - d / 2, width: d, height: d); addSubview(im); x += d + 14 }
        t.frame = CGRect(x: x, y: 0, width: ceil(t.bounds.width), height: 84); addSubview(t); frame = CGRect(x: 0, y: 0, width: x + t.bounds.width + 32, height: 84); layer.cornerRadius = 42; focus(false)
    }
    required init?(coder: NSCoder) { nil }
    func focus(_ b: Bool) { backgroundColor = b ? .white : UIColor(white: 1, alpha: 0.13); t.textColor = b ? .black : .white; im.tintColor = c.choisi ? (b ? .black : UIColor(red: 0.31, green: 0.76, blue: 1, alpha: 1)) : c.couleur ?? (b ? .black : UIColor(white: 1, alpha: 0.85)); transform = b ? CGAffineTransform(scaleX: 1.06, y: 1.06) : .identity }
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
