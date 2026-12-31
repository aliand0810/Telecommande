import UIKit

/// L'écran de lecture, le même que sur la Sony. Lecture et pause : l'image du programme, son titre et une onde qui avance.
/// Avance rapide : tout s'efface sauf la barre, l'heure visée en grand et le chemin parcouru. En direct : une ligne de commandes.
@MainActor final class Cockpit: UIView {
    struct Vue { var direct = false, pause = false, charge = false, etat = "", titre = "", sous = "", desc = "", gauche = "", droite = "", aide = "", pos = 0.0, dur = 0.0, bord: Double?, vise: Double?, image: UIImage?, sigle = "" }
    struct Ordre { let id: String, nom: String }
    private let X0: CGFloat = 96, X1: CGFloat = 1824, onde = Ondule(), fiche = UIView(), plaque = CAGradientLayer(), cadre = UIView(), photo = UIImageView(), sigle = UILabel(), etat = UILabel(), titre = UILabel(), sous = UILabel(), desc = UILabel(), gauche = UILabel(), droite = UILabel(), aide = UILabel(), heure = UILabel(), masquer = UILabel(), bouton = Fleur()
    private let voile = CAGradientLayer(), haut = CAGradientLayer(), lueur = CALayer(), reste = CALayer(), chemin = CALayer(), direct = CALayer(), poignee = CALayer(), halo = CALayer(), visee = UILabel(), ecart = UILabel(), chevrons = Chevrons()
    /// taille des textes d'un match, choisie sur le téléphone
    var ech: CGFloat = 1 { didSet { guard ech != oldValue else { return }; for (l, t, g) in [(etat, 30, .medium), (sous, 30, .regular), (desc, 26, .regular), (gauche, 32, .medium), (droite, 30, .medium)] as [(UILabel, CGFloat, UIFont.Weight)] { l.font = .monospacedDigitSystemFont(ofSize: t * ech, weight: g) }; titre.font = .systemFont(ofSize: 58 * ech, weight: .bold); setNeedsLayout() } }
    private var v = Vue(), pilules: [UILabel] = [], ordres: [Ordre] = []; private(set) var rang = 0
    var ordre: Ordre? { ordres[safe: rang] }
    private static let hm: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
    private static let doux = UIColor(red: 0.83, green: 0.85, blue: 0.89, alpha: 1), gris = UIColor(red: 0.62, green: 0.66, blue: 0.73, alpha: 1)

    override init(frame: CGRect) {
        super.init(frame: frame); isUserInteractionEnabled = false; let n = { (a: CGFloat) in UIColor(red: 0.016, green: 0.024, blue: 0.04, alpha: a).cgColor }
        voile.colors = [n(0), n(0.66), n(0.88), n(0.97)]; voile.locations = [0, 0.36, 0.68, 1]; layer.addSublayer(voile); haut.colors = [UIColor(white: 0, alpha: 0.7).cgColor, UIColor(white: 0, alpha: 0).cgColor]; layer.addSublayer(haut)
        lueur.contents = UIGraphicsImageRenderer(size: CGSize(width: 330, height: 330)).image { c in degradeR(c.cgContext, CGPoint(x: 165, y: 165), 165, ACC, 0.24) }.cgImage; layer.addSublayer(lueur); addSubview(fiche)
        plaque.colors = [0.73, 0.96, 0.82, 1, 0.7].map { UIColor(white: $0, alpha: 1).cgColor }; plaque.locations = [0, 0.3, 0.52, 0.7, 1]; plaque.startPoint = .zero; plaque.endPoint = CGPoint(x: 1, y: 1); cadre.layer.addSublayer(plaque); cadre.layer.cornerRadius = 22; cadre.clipsToBounds = true; cadre.addSubview(photo); cadre.addSubview(sigle)
        photo.contentMode = .scaleAspectFit; sigle.font = .systemFont(ofSize: 66, weight: .bold); sigle.textColor = UIColor(red: 0.11, green: 0.15, blue: 0.2, alpha: 1); sigle.textAlignment = .center
        for (l, t, g, c) in [(etat, 30, .medium, ACC), (titre, 58, .bold, .white), (sous, 30, .regular, Self.doux), (desc, 26, .regular, Self.gris)] as [(UILabel, CGFloat, UIFont.Weight, UIColor)] { l.font = .monospacedDigitSystemFont(ofSize: t, weight: g); l.textColor = c; fiche.addSubview(l) }
        titre.font = .systemFont(ofSize: 58, weight: .bold); titre.lineBreakMode = .byTruncatingTail; desc.numberOfLines = 2; titre.adjustsFontSizeToFitWidth = false; fiche.addSubview(cadre); fiche.addSubview(bouton)
        for (l, t, c) in [(gauche, 32, .white), (droite, 30, Self.doux), (aide, 25, Self.gris), (heure, 44, .white), (masquer, 25, Self.gris)] as [(UILabel, CGFloat, UIColor)] { l.font = .monospacedDigitSystemFont(ofSize: t, weight: .medium); l.textColor = c; addSubview(l) }
        droite.textAlignment = .right; aide.textAlignment = .center; heure.textAlignment = .right; masquer.textAlignment = .right; masquer.text = "▼ masquer"
        reste.backgroundColor = UIColor(white: 1, alpha: 0.24).cgColor; reste.cornerRadius = 4; layer.addSublayer(reste); chemin.backgroundColor = ACC.withAlphaComponent(0.42).cgColor; chemin.cornerRadius = 6; layer.addSublayer(chemin); addSubview(onde); addSubview(chevrons)
        direct.backgroundColor = UIColor(red: 1, green: 0.3, blue: 0.34, alpha: 1).cgColor; direct.cornerRadius = 9; direct.bounds = CGRect(x: 0, y: 0, width: 18, height: 18); layer.addSublayer(direct)
        halo.contents = UIGraphicsImageRenderer(size: CGSize(width: 170, height: 170)).image { c in degradeR(c.cgContext, CGPoint(x: 85, y: 85), 85, ACC, 0.5) }.cgImage; halo.bounds = CGRect(x: 0, y: 0, width: 170, height: 170); layer.addSublayer(halo)
        poignee.backgroundColor = UIColor.white.cgColor; poignee.cornerRadius = 5.5; poignee.bounds = CGRect(x: 0, y: 0, width: 11, height: 48); layer.addSublayer(poignee)
        visee.font = .monospacedDigitSystemFont(ofSize: 124, weight: .bold); visee.textColor = .white; visee.textAlignment = .center; ecart.font = .monospacedDigitSystemFont(ofSize: 38, weight: .medium); ecart.textColor = ACC; ecart.textAlignment = .center; addSubview(visee); addSubview(ecart); visee.alpha = 0; ecart.alpha = 0; chevrons.alpha = 0
    }
    required init?(coder: NSCoder) { nil }

    /// en direct, la ligne de commandes prend le bas de l'écran
    private var bas: CGFloat { bounds.height - (ordres.isEmpty ? 0 : 88) }
    private var barreY: CGFloat { bas - 136 }
    func commande(_ L: [Ordre]) {
        guard L.map({ $0.id + $0.nom }) != ordres.map({ $0.id + $0.nom }) else { return }; ordres = L; rang = min(rang, max(0, L.count - 1)); pilules.forEach { $0.removeFromSuperview() }
        pilules = L.map { o in let p = UILabel(); p.text = o.nom; p.font = .systemFont(ofSize: 28, weight: .medium); p.textAlignment = .center; p.layer.cornerRadius = 32; p.clipsToBounds = true; p.sizeToFit(); addSubview(p); return p }; setNeedsLayout(); peintP(false)
    }
    func choisit(_ s: Int) { let n = max(0, min(ordres.count - 1, rang + s)); if n != rang { rang = n; peintP(true) } }
    func premier() { rang = 0; peintP(false) }
    private func peintP(_ a: Bool) { UIView.animate(withDuration: a ? 0.14 : 0) { for (i, p) in self.pilules.enumerated() { let on = i == self.rang; p.backgroundColor = on ? .white : UIColor(white: 1, alpha: 0.15); p.textColor = on ? UIColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 1) : UIColor(white: 1, alpha: 0.92) } } }

    override func layoutSubviews() {
        super.layoutSubviews(); let w = bounds.width, h = bounds.height, b = bas; CATransaction.begin(); CATransaction.setDisableActions(true)
        voile.frame = CGRect(x: 0, y: h - 700, width: w, height: 700); haut.frame = CGRect(x: 0, y: 0, width: w, height: 240); lueur.frame = CGRect(x: -460, y: h - 640, width: 1320, height: 1280); CATransaction.commit()
        heure.frame = CGRect(x: X1 - 300, y: 60, width: 300, height: 54); fiche.frame = bounds
        let port = !v.direct && (v.image.map { $0.size.height > $0.size.width * 1.15 } ?? false), cw: CGFloat = v.direct ? 264 : port ? 191 : 300, ch: CGFloat = v.direct ? 176 : port ? 286 : 170, base = b - 214
        cadre.isHidden = !v.direct && v.image == nil; cadre.frame = CGRect(x: X0, y: base - ch, width: cw, height: ch); plaque.frame = cadre.bounds; plaque.isHidden = !v.direct; photo.contentMode = v.direct ? .scaleAspectFit : .scaleAspectFill; photo.frame = v.direct ? cadre.bounds.insetBy(dx: 26, dy: 24) : cadre.bounds; sigle.frame = cadre.bounds
        let x = cadre.isHidden ? X0 : X0 + cw + 44, L = X1 - 170 - x, dh: CGFloat = v.desc.isEmpty ? 0 : 68 * ech; var y = base - dh
        desc.frame = CGRect(x: x, y: y, width: L, height: dh); y -= v.sous.isEmpty ? 0 : 42 * ech; sous.frame = CGRect(x: x, y: y, width: L, height: 38 * ech); y -= 72 * ech; titre.frame = CGRect(x: x, y: y, width: L, height: 70 * ech); y -= 42 * ech; etat.frame = CGRect(x: x, y: y, width: L, height: 38 * ech)
        bouton.frame = CGRect(x: X1 - 146, y: base - 146 - (v.direct ? 14 : 30), width: 146, height: 146); gauche.frame = CGRect(x: X0, y: b - 92, width: 420 * ech, height: 42 * ech); droite.frame = CGRect(x: X1 - 760 * ech, y: b - 92, width: 760 * ech, height: 42 * ech); aide.frame = CGRect(x: 520, y: b - 90, width: w - 1040, height: 38)
        var px = X0; for p in pilules { let q = ceil(p.intrinsicContentSize.width) + 48; p.frame = CGRect(x: px, y: h - 94, width: q, height: 64); px += q + 14 }; masquer.isHidden = pilules.isEmpty; masquer.frame = CGRect(x: X1 - 220, y: h - 80, width: 220, height: 36); barre(false)
    }
    private func px(_ s: Double) -> CGFloat { X0 + (X1 - X0) * CGFloat(max(0, min(1, s / max(1, v.dur)))) }
    private static func court(_ s: Double) -> String { let n = Int(abs(s)); return n >= 60 ? "\(n / 60) min" + (n % 60 > 0 ? String(format: " %02d", n % 60) : "") : "\(n) s" }
    private static func temps(_ s: Double) -> String { let n = max(0, Int(s)); return String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) }

    func maj(_ n: Vue) {
        let a = v; v = n; heure.text = Self.hm.string(from: Date()); etat.text = n.etat; titre.text = n.titre; sous.text = n.sous; desc.text = n.desc; gauche.text = n.gauche; droite.text = n.droite; aide.text = ordres.isEmpty ? n.aide : ""; photo.image = n.image; sigle.text = n.image == nil && n.direct ? n.sigle : ""
        bouton.etat(pause: n.pause, charge: n.charge, anime: a.pause != n.pause && alpha > 0); onde.joue(!n.pause && !n.charge && n.vise == nil)
        if a.direct != n.direct || a.image !== n.image || a.desc.isEmpty != n.desc.isEmpty || a.sous.isEmpty != n.sous.isEmpty { setNeedsLayout() }
        if (a.vise == nil) != (n.vise == nil) { let s = n.vise != nil; UIView.animate(withDuration: 0.22) { self.fiche.alpha = s ? 0 : 1; self.visee.alpha = s ? 1 : 0; self.ecart.alpha = s ? 1 : 0; self.chevrons.alpha = s ? 1 : 0 } }; barre(true)
    }
    private func barre(_ anime: Bool) {
        let la = v.dur > 0, y = barreY, x = px(v.pos), c = v.vise.map { px($0) } ?? x, ep: CGFloat = v.vise == nil ? 8 : 16; for l in [reste, poignee, halo, chemin, direct] { l.isHidden = !la }; onde.isHidden = !la; guard la else { return }
        CATransaction.begin(); CATransaction.setDisableActions(!anime); CATransaction.setAnimationDuration(0.18); let b = v.bord.map { px($0) }, fin = max(x, c, b ?? 0) + 18
        reste.frame = CGRect(x: fin, y: y - ep / 2 + 1, width: max(0, X1 - fin), height: ep - 2); poignee.position = CGPoint(x: c, y: y); poignee.bounds = CGRect(x: 0, y: 0, width: 11, height: v.vise == nil ? 48 : 76); halo.position = CGPoint(x: c, y: y)
        direct.isHidden = b == nil || b! - x < 14; if let b { direct.position = CGPoint(x: b, y: y); chemin.frame = CGRect(x: x + 14, y: y - 4, width: max(0, b - x - 26), height: 8) } else { chemin.frame = CGRect(x: min(x, c), y: y - 8, width: abs(c - x), height: v.vise == nil ? 0 : 16) }; CATransaction.commit()
        onde.frame = CGRect(x: X0, y: y - 30, width: max(0, min(x, c) - X0 - (v.vise == nil ? 18 : 0)), height: 60)
        if let z = v.vise { visee.text = Self.temps(z); let m = max(X0 + 300, min(X1 - 300, c)); visee.frame = CGRect(x: m - 400, y: y - 300, width: 800, height: 140); let d = z - v.pos; ecart.text = (d < 0 ? "− " : "+ ") + Self.court(d); ecart.frame = CGRect(x: m - 300, y: y - 158, width: 600, height: 50); chevrons.pose(de: x, a: c, y: y) }
    }
    /// à chaque apparition : le contenu monte et la barre se déploie
    func ouvre() { layoutIfNeeded(); bouton.vit(); onde.vit(); fiche.transform = CGAffineTransform(translationX: 0, y: 34); UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0) { self.fiche.transform = .identity } }
    func dort() { bouton.dort(); onde.dort(); chevrons.dort() }
}

/// L'onde de lecture : une sinusoïde qui glisse sans fin ; en pause, une ligne droite.
@MainActor private final class Ondule: UIView {
    private let s = CAShapeLayer(), d = CALayer(), LG: CGFloat = 62; private var enJeu = true
    override init(frame: CGRect) {
        super.init(frame: frame); clipsToBounds = true; let p = UIBezierPath(); p.move(to: CGPoint(x: -LG, y: 30)); var x = -LG; while x < 2000 { x += 4; p.addLine(to: CGPoint(x: x, y: 30 + 10 * sin(x * 2 * .pi / LG))) }
        s.path = p.cgPath; s.strokeColor = ACC.cgColor; s.fillColor = nil; s.lineWidth = 8; s.lineJoin = .round; layer.addSublayer(s); d.backgroundColor = ACC.cgColor; d.cornerRadius = 4; d.frame = CGRect(x: 0, y: 26, width: 2000, height: 8); d.opacity = 0; layer.addSublayer(d)
    }
    required init?(coder: NSCoder) { nil }
    func joue(_ b: Bool) { guard b != enJeu else { return }; enJeu = b; CATransaction.begin(); CATransaction.setAnimationDuration(0.3); s.opacity = b ? 1 : 0; d.opacity = b ? 0 : 1; CATransaction.commit() }
    func vit() { guard s.animation(forKey: "vit") == nil else { return }; let a = CABasicAnimation(keyPath: "transform.translation.x"); a.fromValue = 0; a.toValue = LG; a.duration = 1.2; a.repeatCount = .infinity; s.add(a, forKey: "vit") }
    func dort() { s.removeAllAnimations() }
}

/// Le bouton de lecture : une fleur qui tourne pendant la lecture, un disque en pause.
@MainActor private final class Fleur: UIView {
    private let f = CAShapeLayer(), i = UIImageView(), arc = CAShapeLayer(); private var pause: Bool?
    private static func forme(_ d: CGFloat) -> CGPath { let p = UIBezierPath(); for k in 0...120 { let u = CGFloat(k) / 120 * 2 * .pi, q = 70 * (1 - d + d * cos(9 * u)), c = CGPoint(x: q * cos(u), y: q * sin(u)); if k == 0 { p.move(to: c) } else { p.addLine(to: c) } }; p.close(); return p.cgPath }
    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 146, height: 146)); f.position = CGPoint(x: 73, y: 73); f.fillColor = UIColor.white.cgColor; f.path = Self.forme(0.062); layer.addSublayer(f); i.frame = CGRect(x: 41, y: 41, width: 64, height: 64); i.contentMode = .scaleAspectFit; i.tintColor = UIColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1); addSubview(i)
        arc.position = CGPoint(x: 73, y: 73); arc.path = UIBezierPath(arcCenter: .zero, radius: 86, startAngle: 0, endAngle: 1.4, clockwise: true).cgPath; arc.fillColor = nil; arc.strokeColor = ACC.cgColor; arc.lineWidth = 9; arc.lineCap = .round; arc.isHidden = true; layer.addSublayer(arc)
    }
    required init?(coder: NSCoder) { nil }
    func etat(pause b: Bool, charge: Bool, anime: Bool) {
        arc.isHidden = !charge; guard b != pause else { return }; pause = b; i.image = UIImage(systemName: b ? "play.fill" : "pause.fill"); let v = Self.forme(b ? 0 : 0.062), a = CABasicAnimation(keyPath: "path"); a.fromValue = f.path; a.toValue = v; a.duration = 0.3; f.path = v; if anime { f.add(a, forKey: "forme"); anneau() }
    }
    private func anneau() {
        let r = CAShapeLayer(); r.path = UIBezierPath(arcCenter: .zero, radius: 70, startAngle: 0, endAngle: 2 * .pi, clockwise: true).cgPath; r.position = f.position; r.fillColor = nil; r.strokeColor = ACC.cgColor; r.lineWidth = 8; r.opacity = 0; layer.insertSublayer(r, below: f)
        let s = CABasicAnimation(keyPath: "transform.scale"); s.fromValue = 1; s.toValue = 2; let o = CABasicAnimation(keyPath: "opacity"); o.fromValue = 0.8; o.toValue = 0; let g = CAAnimationGroup(); g.animations = [s, o]; g.duration = 0.7; g.timingFunction = CAMediaTimingFunction(name: .easeOut); r.add(g, forKey: "o"); DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { r.removeFromSuperlayer() }
        transform = CGAffineTransform(scaleX: 1.12, y: 1.12); UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0) { self.transform = .identity }
    }
    func vit() { for (l, t) in [(f, 18.0), (arc, 1.0)] where l.animation(forKey: "vit") == nil { let a = CABasicAnimation(keyPath: "transform.rotation.z"); a.fromValue = 0; a.toValue = 2 * Double.pi; a.duration = t; a.repeatCount = .infinity; l.add(a, forKey: "vit") } }
    func dort() { f.removeAnimation(forKey: "vit"); arc.removeAnimation(forKey: "vit") }
}

/// Entre l'image et l'endroit visé : des chevrons qui filent dans le sens du saut.
@MainActor private final class Chevrons: UIView {
    private let s = CAShapeLayer(); private var sens = 0
    override init(frame: CGRect) { super.init(frame: frame); clipsToBounds = true; s.strokeColor = UIColor(white: 1, alpha: 0.85).cgColor; s.fillColor = nil; s.lineWidth = 4.5; s.lineCap = .round; s.lineJoin = .round; layer.addSublayer(s) }
    required init?(coder: NSCoder) { nil }
    func pose(de a: CGFloat, a b: CGFloat, y: CGFloat) {
        let g: CGFloat = 8; frame = CGRect(x: min(a, b) + g, y: y - 20, width: max(0, abs(b - a) - 2 * g), height: 40); let d = b >= a ? 1 : -1; guard d != sens || s.animation(forKey: "vit") == nil else { return }; sens = d; let q = CGFloat(d), p = UIBezierPath(); var x: CGFloat = -68; while x < 1900 { p.move(to: CGPoint(x: x - 5 * q, y: 13)); p.addLine(to: CGPoint(x: x + 3 * q, y: 20)); p.addLine(to: CGPoint(x: x - 5 * q, y: 27)); x += 34 }; s.path = p.cgPath
        let m = CABasicAnimation(keyPath: "transform.translation.x"); m.fromValue = 0; m.toValue = 34 * q; m.duration = 0.7; m.repeatCount = .infinity; s.add(m, forKey: "vit")
    }
    func dort() { s.removeAllAnimations() }
}
