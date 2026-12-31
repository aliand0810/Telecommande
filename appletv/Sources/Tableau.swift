import UIKit

private let AMB = UIColor(red: 1, green: 0.77, blue: 0.35, alpha: 1), CL = UIColor(red: 0.87, green: 0.9, blue: 0.93, alpha: 1), GR = UIColor(red: 0.67, green: 0.69, blue: 0.75, alpha: 1), NOIR = UIColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 1)
private func b(_ a: CGFloat) -> UIColor { UIColor(white: 1, alpha: a) }

/// La barre de lecture d'un match : le score, la domination, les compteurs et l'onde du match avancent avec l'image, ou montrent tout si on demande le résultat.
/// Le dessin est refait une fois par seconde ; ce qui bouge sans arrêt est confié à Core Animation.
@MainActor final class Tableau: UIView {
    static let H: CGFloat = 600
    struct Vue: Equatable { var x = 0.0, dur = 0.0, vise: Double?, tout = false, pause = false, charge = false, tech = "", logos = 0 }
    var film: FilmMatch? { didSet { cles = ""; setNeedsDisplay() } }
    var logos: [String: UIImage] = [:]
    /* 1.8 : taille des textes choisie sur le téléphone. En grand, le score monte au-dessus de la domination et des compteurs. */
    var ech: CGFloat = 1 { didSet { if ech != oldValue { range(); cles = ""; setNeedsDisplay() } } }
    var haute: CGFloat { Self.H + plus }
    private var plus: CGFloat { ech > 1 ? 260 : 0 }
    private var yo: CGFloat { YO - 60 * (ech - 1) }
    private var voiles: [CALayer] = []
    private func range() { CATransaction.begin(); CATransaction.setDisableActions(true); ondeV.frame.origin.y = plus + yo - 110; voiles.forEach { $0.isHidden = ech > 1 }; placeB(); CATransaction.commit() }
    private func placeB() { let x0 = ech > 1 ? X0 + large(temps(v.x), police(58 * ech, .medium)) + 32 : 478; for (i, q) in barres.enumerated() { q.position = CGPoint(x: x0 + CGFloat(i) * 12 + 3.5, y: plus + 530) } }
    /// agrandit ce qui suit autour de x ; ce qui était à la hauteur y0 va à y1
    private func ou(_ g: CGContext, _ x: CGFloat, _ y0: CGFloat, _ y1: CGFloat, _ d: () -> Void) { g.saveGState(); if ech > 1 { g.translateBy(x: x, y: y1); g.scaleBy(x: ech, y: ech); g.translateBy(x: -x, y: -y0) }; d(); g.restoreGState() }
    private var v = Vue(), cles = "", ondeV = Onde(), halo = CALayer(), barres: [CALayer] = [], reflets: [CAGradientLayer] = [], cadres: [CAShapeLayer] = []
    private let X0: CGFloat = 96, X1: CGFloat = 1824, YO: CGFloat = 346, A: CGFloat = 66
    override init(frame: CGRect) {
        super.init(frame: frame); isOpaque = false; backgroundColor = .clear; isUserInteractionEnabled = false; ondeV.frame = CGRect(x: 0, y: YO - 110, width: 1920, height: 230); addSubview(ondeV); ondeV.y = 110
        halo.bounds = CGRect(x: 0, y: 0, width: 120, height: 180); layer.addSublayer(halo); for i in 0..<4 { let q = CALayer(); q.backgroundColor = ACC.cgColor; q.cornerRadius = 3.5; q.frame = CGRect(x: 478 + i * 12, y: 506, width: 7, height: 48); layer.addSublayer(q); barres.append(q) }
        for _ in 0..<2 { let c = CALayer(), m = CAShapeLayer(), g = CAGradientLayer(); g.colors = [b(0).cgColor, b(0.22).cgColor, b(0).cgColor]; g.startPoint = CGPoint(x: 0, y: 0.4); g.endPoint = CGPoint(x: 1, y: 0.6); g.frame = CGRect(x: 0, y: 90, width: 150, height: 124); c.frame = CGRect(x: 0, y: 0, width: 1920, height: Self.H); c.mask = m; c.addSublayer(g); layer.addSublayer(c); reflets.append(g); cadres.append(m); voiles.append(c) }
        for k in 0..<2 { cadres[k].path = plaque(k).cgPath }
        halo.contents = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 180)).image { c in degradeR(c.cgContext, CGPoint(x: 60, y: 90), 60, ACC, 0.5); degrade(c.cgContext, [ACC.withAlphaComponent(0), ACC, .white, ACC, ACC.withAlphaComponent(0)], [0, 0.25, 0.5, 0.75, 1], CGPoint(x: 0, y: 6), CGPoint(x: 0, y: 174), CGRect(x: 57.5, y: 6, width: 5, height: 168)); ACC.setFill(); UIBezierPath(ovalIn: CGRect(x: 48, y: 78, width: 24, height: 24)).fill(); NOIR.setFill(); UIBezierPath(ovalIn: CGRect(x: 55, y: 85, width: 10, height: 10)).fill() }.cgImage
    }
    required init?(coder: NSCoder) { nil }
    private func plaque(_ k: Int) -> UIBezierPath { let d: CGFloat = k == 0 ? -1 : 1, y: CGFloat = 100, p = UIBezierPath(); p.move(to: CGPoint(x: 960 + d * 118, y: y)); p.addLine(to: CGPoint(x: 960 + d * 474, y: y)); p.addLine(to: CGPoint(x: 960 + d * 430, y: y + 104)); p.addLine(to: CGPoint(x: 960 + d * 92, y: y + 104)); p.close(); return p }

    func maj(_ n: Vue) {
        guard let f = film, n.dur > 0 else { return }; var w = n; w.x = n.x.rounded(.down); if w != v { v = w; setNeedsDisplay() }
        CATransaction.begin(); CATransaction.setDisableActions(true); halo.position = CGPoint(x: px(n.x), y: plus + yo); if ech > 1 { placeB() }; for q in barres { q.isHidden = n.pause || n.charge }; CATransaction.commit()
        let k = "\(Int(n.x / 6))|\(n.tout)|\(Int(n.dur))|\(f.onde.count)|\(f.periodes.first?.t ?? 0)"; if k != cles { cles = k; ondeV.pose(f, x: n.x, dur: n.dur, tout: n.tout, X0, X1, A) }
    }
    /// à chaque apparition : l'onde se déploie, puis le reste vit tout seul
    func ouvre() {
        ondeV.ouvre(); let p = CABasicAnimation(keyPath: "opacity"); p.fromValue = 0.65; p.toValue = 1; p.duration = 0.9; p.autoreverses = true; p.repeatCount = .infinity; halo.add(p, forKey: "vit")
        for (i, q) in barres.enumerated() { let a = CABasicAnimation(keyPath: "transform.scale.y"); a.fromValue = 0.35; a.toValue = 1; a.duration = 0.36 + Double(i) * 0.09; a.autoreverses = true; a.repeatCount = .infinity; q.add(a, forKey: "vit") }
        for k in 0..<2 { let a = CABasicAnimation(keyPath: "position.x"), de: CGFloat = k == 0 ? 400 : 1520, vers: CGFloat = k == 0 ? 1000 : 920; a.fromValue = de; a.toValue = vers; a.duration = 2.2; let g = CAAnimationGroup(); g.animations = [a]; g.duration = 5.2; g.repeatCount = .infinity; reflets[k].position.x = -300; reflets[k].add(g, forKey: "vit") }
    }
    func dort() { ondeV.dort(); halo.removeAllAnimations(); barres.forEach { $0.removeAllAnimations() }; reflets.forEach { $0.removeAllAnimations() } }
    private func px(_ t: Double) -> CGFloat { X0 + (X1 - X0) * CGFloat(max(0, min(1, t / max(1, v.dur)))) }

    override func draw(_ r: CGRect) {
        guard let f = film, v.dur > 0, let g = UIGraphicsGetCurrentContext() else { return }; let ca = f.a.couleur.eclaire(0.12), cb = f.b.couleur.eclaire(0.12), vu = v.tout ? v.dur : v.x, s = f.a(vu)
        let cotes = !f.onde.isEmpty && !f.pauvre || !f.comptes.isEmpty, sb = yo - 116, wb = cotes ? sb - 140 * ech - 8 : sb - 46 * ech, ht = ech > 1 ? wb - 104 * ech - 90 : 0; g.translateBy(x: 0, y: plus)
        let n = UIColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 1); degrade(g, [n.withAlphaComponent(0), n.withAlphaComponent(0.72), n.withAlphaComponent(0.94), n], [0, 0.3, 0.55, 1], CGPoint(x: 0, y: ht), CGPoint(x: 0, y: Self.H), CGRect(x: 0, y: ht, width: 1920, height: Self.H - ht)); degradeR(g, CGPoint(x: 120, y: 350), 620, ca, 0.2); degradeR(g, CGPoint(x: 1800, y: 350), 620, cb, 0.2)
        ou(g, 960, 204, wb) { score(g, f, ca, cb, s) }; ou(g, X0, 242, sb) { domination(g, f, ca, cb) }; ou(g, X1, 242, sb) { compteurs(f, ca, cb, vu) }; reperes(g, f, ca, cb); bas(g)
    }
    private func score(_ g: CGContext, _ f: FilmMatch, _ ca: UIColor, _ cb: UIColor, _ s: (a: Int, b: Int, minute: String, periode: String, jeu: Bool)) {
        let y: CGFloat = 100, cx: CGFloat = 960, F = police(38, .semibold), T = police(72, .bold), M = police(27, .medium)
        for k in 0..<2 { let c = k == 0 ? ca : cb, d: CGFloat = k == 0 ? -1 : 1, p = plaque(k); g.saveGState(); p.addClip(); degrade(g, [c.fonce(0.75).withAlphaComponent(0.96), c.fonce(0.22).withAlphaComponent(0.96)], [0, 1], CGPoint(x: cx + d * 474, y: 0), CGPoint(x: cx + d * 118, y: 0), p.bounds); g.restoreGState()
            c.setFill(); let q = UIBezierPath(); q.move(to: CGPoint(x: cx + d * 474, y: y)); q.addLine(to: CGPoint(x: cx + d * 483, y: y)); q.addLine(to: CGPoint(x: cx + d * 439, y: y + 104)); q.addLine(to: CGPoint(x: cx + d * 430, y: y + 104)); q.close(); q.fill() }
        let m = UIBezierPath(); m.move(to: CGPoint(x: cx - 128, y: y - 10)); m.addLine(to: CGPoint(x: cx + 128, y: y - 10)); m.addLine(to: CGPoint(x: cx + 96, y: y + 114)); m.addLine(to: CGPoint(x: cx - 96, y: y + 114)); m.close(); NOIR.setFill(); m.fill(); g.saveGState(); g.addPath(m.cgPath); g.setLineWidth(2.5); g.replacePathWithStrokedPath(); g.clip(); degrade(g, [ca, cb], [0, 1], CGPoint(x: cx - 128, y: 0), CGPoint(x: cx + 128, y: 0), m.bounds.insetBy(dx: -3, dy: -3)); g.restoreGState()
        logo(logos[f.a.logo], cx - 396, y + 52, 66); logo(logos[f.b.logo], cx + 396, y + 52, 66); ecrit(court(f.a.nom, F, 210), cx - 140, y + 66, F, .white, 2); ecrit(court(f.b.nom, F, 210), cx + 140, y + 66, F, .white); let av = s.periode == "Avant-match", N = "\(s.a)  –  \(s.b)"; ecrit(av ? "–" : N, cx, y + 77, large(N, T) > 214 ? police(56, .bold) : T, .white, 1)
        let t = v.tout ? "Résultat final" : [s.minute, s.periode + (f.estime ? ", à peu près" : "")].filter { !$0.isEmpty }.joined(separator: "  "), L = large(t, M) + (v.tout ? 44 : 70); rond(cx - L / 2, y + 108, L, 42, NOIR); if !v.tout { (s.jeu ? UIColor(red: 1, green: 0.3, blue: 0.37, alpha: 1) : GR).setFill(); UIBezierPath(ovalIn: CGRect(x: cx - L / 2 + 17, y: y + 122, width: 14, height: 14)).fill() }; ecrit(t, cx + (v.tout ? 0 : 12), y + 139, M, v.tout ? AMB : s.jeu ? ACC : CL, 1)
    }
    private func domination(_ g: CGContext, _ f: FilmMatch, _ ca: UIColor, _ cb: UIColor) {
        guard !f.onde.isEmpty, !f.pauvre else { return }; let y: CGFloat = 130, W: CGFloat = 352; var a = 0.0, z = 0.0; for q in f.onde where q.t <= v.x { if f.chances { a = q.a - q.b + 1; z = 2 - a } else if q.t > v.x - 600 { a += q.a; z += q.b } }
        ecrit(f.chances ? "Chances de victoire" : "Domination, 10 min", X0, y, police(27, .regular), CL); guard a + z > 0 else { ecrit("le match commence", X0, y + 52, police(30, .medium), GR); return }
        let k = CGFloat(a / (a + z)), pa = Int((k * 100).rounded()), B = police(50, .bold), n = 28; ecrit("\(pa) %", X0, y + 62, B, ca.eclaire(0.35)); ecrit("\(100 - pa) %", X0 + W, y + 62, B, cb.eclaire(0.35), 2)
        for i in 0..<n { let m = (CGFloat(i) + 0.5) / CGFloat(n); rond(X0 + CGFloat(i) * W / CGFloat(n), y + 80, W / CGFloat(n) - 4, 24, (m < k ? ca : cb).withAlphaComponent(0.55 + 0.45 * (1 - min(1, abs(m - k) * 3))), 4) }; degradeR(g, CGPoint(x: X0 + W * k, y: y + 92), 46, .white, 0.5); rond(X0 + W * k - 3, y + 72, 6, 40, .white, 3)
    }
    private func compteurs(_ f: FilmMatch, _ ca: UIColor, _ cb: UIColor, _ vu: Double) {
        let a = X1 - 350, cx = a + 175, N = police(34, .bold), P = police(25, .regular); for (l, c) in f.comptes.prefix(3).enumerated() { var n = [0, 0]; for q in c.faits where q.t <= vu { n[q.cote == 0 ? 0 : 1] += q.n }; let u = 124 + CGFloat(l) * 44, m = CGFloat(max(1, max(n[0], n[1])))
            ecrit("\(n[0])", a, u + 8, N, .white); ecrit("\(n[1])", X1, u + 8, N, .white, 2); ecrit(court(c.nom, P, 150), cx, u + 6, P, CL, 1); for k in 0..<2 { let d: CGFloat = k == 0 ? -1 : 1, z = cx + d * 82, L: CGFloat = 44, w = L * CGFloat(n[k]) / m; rond(d < 0 ? z - L : z, u - 6, L, 8, b(0.15), 4); if w > 5 { rond(d < 0 ? z - w : z, u - 6, w, 8, k == 0 ? ca : cb, 4) } } }
    }
    private func reperes(_ g: CGContext, _ f: FilmMatch, _ ca: UIColor, _ cb: UIColor) {
        let y = yo, x = v.x, P = police(23 * ech, .regular), N = police(24 * ech, .medium), P0 = f.periodes; var lib: CGFloat = -999; let mot = { (s: String, u: CGFloat) in let L = large(s, P) / 2; if u - L < lib + 14 || u + L > self.X1 + 20 { return }; ecrit(s, u, y + self.A + 30 + 22 * self.ech, P, GR, 1); lib = u + L }
        for (i, q) in P0.enumerated() where q.t <= x || v.tout { let a = px(q.t); b(0.35).setFill(); UIRectFillUsingBlendMode(CGRect(x: a - 1, y: y - A - 6, width: 2, height: A * 2 + 12), .normal)
            if q.m0 >= 0 { var m = q.m0 + 15; while m < q.max { let T = q.t + Double(m - q.m0) * 60; if T > x && !v.tout || T > v.dur { break }; mot("\(m)’", px(T)); m += 15 } } else if q.m0 == -2, i < P0.count - 1 { mot(q.nom, (a + px(min(v.tout ? v.dur : x, P0[i + 1].t))) / 2) } }
        var bout: [CGFloat] = [-99, -99]; for q in f.faits where q.genre == "but" && (q.t <= x || v.tout) { let k = q.cote == 0 ? 0 : 1, c = k == 0 ? ca : cb, a = px(q.t), d: CGFloat = k == 0 ? -1 : 1, yb = y + d * (A + 16), pu: CGFloat = q.t > x ? 0.5 : 1; degrade(g, [c.withAlphaComponent(0), c.eclaire(0.5).withAlphaComponent(pu)], [0, 1], CGPoint(x: 0, y: y), CGPoint(x: 0, y: yb), CGRect(x: a - 2, y: min(y, yb), width: 4, height: abs(yb - y))); if q.t <= x { degradeR(g, CGPoint(x: a, y: yb), 40, c, 0.75) }; ballon(a, yb, c, pu)
            let l = [q.nom, q.minute].filter { !$0.isEmpty }.joined(separator: " "), L = large(l, N); var lx = a + 24; if lx + L > X1 { lx = a - 24 - L }; if lx > bout[k] + 14 { ecrit(l, lx, yb + 9 * ech, N, q.t > x ? CL.withAlphaComponent(0.6) : .white); bout[k] = lx + L } }
        if let t = v.vise { let a = px(t), D = police(38, .bold), z = max(X0 + 80, min(X1 - 80, a)); degradeR(g, CGPoint(x: a, y: y), 90, AMB, 0.3); AMB.setFill(); UIRectFill(CGRect(x: a - 2.5, y: y - A - 18, width: 5, height: A * 2 + 36)); rond(z - 84, y + A + 14, 168, 52, NOIR, 16); ecrit(temps(t), z, y + A + 53, D, AMB, 1) }
    }
    private func ballon(_ x: CGFloat, _ y: CGFloat, _ c: UIColor, _ a: CGFloat) {
        let o = { (q: CGFloat) in UIBezierPath(ovalIn: CGRect(x: x - q, y: y - q, width: q * 2, height: q * 2)) }, p = { (i: Int, q: CGFloat) -> CGPoint in let t = -CGFloat.pi / 2 + CGFloat(i) * .pi * 0.4; return CGPoint(x: x + cos(t) * q, y: y + sin(t) * q) }; c.withAlphaComponent(a).setFill(); o(19).fill(); b(a).setFill(); o(15).fill(); let n = NOIR.withAlphaComponent(a); n.set(); let h = UIBezierPath(); h.move(to: p(0, 6.3)); for i in 1..<5 { h.addLine(to: p(i, 6.3)) }; h.close(); h.fill(); let t = UIBezierPath(); t.lineWidth = 1.8; for i in 0..<5 { t.move(to: p(i, 6.3)); t.addLine(to: p(i, 14.2)) }; t.stroke()
    }
    private func bas(_ g: CGContext) {
        let y: CGFloat = 526, G = police(58 * ech, .medium), M = police(30, .medium), a = temps(v.x); ecrit(a, X0, y + 20, G, .white); if ech == 1 { ecrit("/ " + temps(v.dur), X0 + large(a, G) + 16, y + 20, police(28, .regular), GR) }; if !v.tech.isEmpty { ecrit(v.tech, X1, y + 14, police(27, .regular), GR, 2) }
        let T = ["Suivre avec l’image", "Résultat"], w = T.map { large($0, M) + 56 }, W = w[0] + w[1] + 12, m = "Menu", lm = large(m, police(22, .semibold)) + 28, x0 = 960 - W / 2 + (lm + 14) / 2; g.saveGState(); g.translateBy(x: 960, y: y); g.scaleBy(x: ech, y: ech); g.translateBy(x: -960, y: -y); rond(x0 - lm - 14, y - 18, lm, 40, b(0.16), 10); ecrit(m, x0 - lm / 2 - 14, y + 10, police(22, .semibold), CL, 1)
        rond(x0, y - 30, W, 64, b(0.14)); rond(v.tout ? x0 + 6 + w[0] : x0 + 6, y - 24, v.tout ? w[1] : w[0], 52, v.tout ? AMB : ACC); ecrit(T[0], x0 + 6 + w[0] / 2, y + 13, M, v.tout ? CL : NOIR, 1); ecrit(T[1], x0 + 6 + w[0] + w[1] / 2, y + 13, M, v.tout ? NOIR : CL, 1); g.restoreGState()
        let cx: CGFloat = ech > 1 ? X0 + large(a, G) + 46 : 498; if v.pause { UIColor.white.setFill(); let p = UIBezierPath(); p.move(to: CGPoint(x: cx - 12, y: y - 18)); p.addLine(to: CGPoint(x: cx + 24, y: y + 4)); p.addLine(to: CGPoint(x: cx - 12, y: y + 26)); p.close(); p.fill() }
    }
    private func temps(_ s: Double) -> String { let n = max(0, Int(s)); return String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) }
    private func rond(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: UIColor, _ q: CGFloat? = nil) { c.setFill(); UIBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: q ?? h / 2).fill() }
}

/// L'onde : une barre par tranche de temps, vers le haut pour l'équipe à domicile, vers le bas pour l'autre. Ce qui n'est pas passé reste une ligne de points.
@MainActor private final class Onde: UIView {
    var y: CGFloat = 0; private let vert = CAShapeLayer(), coul = CAGradientLayer(), apresM = CAShapeLayer(), apres = CAGradientLayer(), points = CAShapeLayer(), rail = CAShapeLayer(), eclat = CAGradientLayer(), eclatM = CAShapeLayer(), rideau = CALayer()
    override init(frame: CGRect) {
        super.init(frame: frame); isUserInteractionEnabled = false; coul.mask = vert; apres.mask = apresM; apres.opacity = 0.32; points.fillColor = b(0.4).cgColor; rail.fillColor = b(0.4).cgColor; eclat.colors = [b(0).cgColor, b(0.5).cgColor, b(0).cgColor]; eclat.startPoint = CGPoint(x: 0, y: 0.5); eclat.endPoint = CGPoint(x: 1, y: 0.5); let c = CALayer(); c.mask = eclatM; c.addSublayer(eclat); for l in [apres, coul, c, points, rail] { layer.addSublayer(l) }; rideau.backgroundColor = UIColor.black.cgColor; rideau.anchorPoint = CGPoint(x: 0, y: 0.5); layer.mask = rideau
    }
    required init?(coder: NSCoder) { nil }
    func pose(_ f: FilmMatch, x: Double, dur: Double, tout: Bool, _ X0: CGFloat, _ X1: CGFloat, _ A: CGFloat) {
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }; let R = bounds; rideau.bounds = R; rideau.position = CGPoint(x: 0, y: R.midY); let n = 144, pas = (X1 - X0) / CGFloat(n), hx = X0 + (X1 - X0) * CGFloat(max(0, min(1, x / dur))); var va = [Double](repeating: 0, count: n), vb = va; for q in f.onde { let k = Int(q.t * Double(n) / dur); if q.t >= 0, k < n { va[k] = max(va[k], q.a); vb[k] = max(vb[k], q.b) } }; let mx = max(va.max()!, vb.max()!)
        let P = UIBezierPath(), Q = UIBezierPath(), D = UIBezierPath(); for i in 0..<n { let u = X0 + CGFloat(i) * pas, m = u + pas / 2, futur = m > hx; if futur && !tout || mx == 0 { D.append(UIBezierPath(ovalIn: CGRect(x: m - 2.2, y: y - 2.2, width: 4.4, height: 4.4))); continue }
            for k in 0..<2 { let h = max(1.5, CGFloat((k == 0 ? va[i] : vb[i]) / mx) * A), c = CGRect(x: u + 1.8, y: k == 0 ? y - 4 - h : y + 4, width: pas - 3.6, height: h); (futur ? Q : P).append(UIBezierPath(roundedRect: c, cornerRadius: min(3, h / 2))) } }
        let a = f.a.couleur.eclaire(0.12), z = f.b.couleur.eclaire(0.12), h = R.height, L: [NSNumber] = [NSNumber(value: Double((y - A) / h)), NSNumber(value: Double((y - 1) / h)), NSNumber(value: Double((y + 1) / h)), NSNumber(value: Double((y + A) / h))]
        for g in [coul, apres] { g.frame = R; g.colors = [a.eclaire(0.3).cgColor, a.fonce(0.6).cgColor, z.fonce(0.6).cgColor, z.eclaire(0.3).cgColor]; g.locations = L }; vert.path = P.cgPath; apresM.path = Q.cgPath; points.path = D.cgPath; rail.path = CGPath(rect: CGRect(x: X0, y: y - 1, width: (tout ? X1 : hx) - X0, height: 2), transform: nil); eclatM.path = P.cgPath; eclatM.superlayer?.frame = R; eclat.superlayer?.frame = R; if eclat.frame.width != 320 { eclat.frame = CGRect(x: -320, y: 0, width: 320, height: h) }
    }
    func ouvre() {
        let a = CABasicAnimation(keyPath: "transform.scale.x"); a.fromValue = 0; a.toValue = 1; a.duration = 0.9; a.timingFunction = CAMediaTimingFunction(name: .easeOut); rideau.add(a, forKey: "ouvre")
        let e = CABasicAnimation(keyPath: "position.x"); e.fromValue = -160; e.toValue = 2080; e.duration = 4.6; e.repeatCount = .infinity; eclat.add(e, forKey: "vit")
    }
    func dort() { eclat.removeAllAnimations() }
}
