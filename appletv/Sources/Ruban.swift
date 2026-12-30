import UIKit

/// La bande du match : on la fait glisser jusqu'à ce que son chrono soit celui de l'image, ou jusqu'à poser un but sous l'aiguille.
@MainActor final class Ruban: UIView {
    static let H: CGFloat = 640
    struct Vue { var x = 0.0, film: FilmMatch, i = 0, deca = 0.0, lu: Int? = nil, tout = false }
    var vue: Vue { didSet { setNeedsDisplay() } }
    private var sens = 0, but = Date.distantPast
    init(_ v: Vue, large w: CGFloat, y: CGFloat) { vue = v; super.init(frame: CGRect(x: 0, y: y, width: w, height: Self.H)); isOpaque = false; backgroundColor = .clear; isUserInteractionEnabled = false; contentScaleFactor = min(UIScreen.main.scale, 1.5) }
    required init?(coder: NSCoder) { nil }
    func bouge(_ s: Int) { sens = s; but = Date(); setNeedsDisplay(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) { [weak self] in self?.setNeedsDisplay() } }
    static func mmss(_ s: Double) -> String { let n = Int(abs(s).rounded(.down)); return (s < 0 ? "−" : "") + String(format: "%d:%02d", n / 60, n % 60) }
    private func rond(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ q: CGFloat, _ c: UIColor) { c.setFill(); UIBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: q).fill() }

    override func draw(_ r: CGRect) {
        guard let g = UIGraphicsGetCurrentContext(), vue.i < vue.film.periodes.count else { return }; let f = vue.film, x = vue.x, P = f.periodes[vue.i], m = P.m0 >= 0, ch = Double(max(0, P.m0) * 60) + x - P.t, hh = Self.H, CX: CGFloat = 960, Y = hh - 196, PX: CGFloat = 4.2, bl = { (a: CGFloat) in UIColor(white: 1, alpha: a) }
        let n = UIColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 1), GR = UIColor(red: 0.67, green: 0.7, blue: 0.77, alpha: 1), CL = UIColor(red: 0.87, green: 0.9, blue: 0.93, alpha: 1), ca = f.a.couleur.eclaire(0.12), cb = f.b.couleur.eclaire(0.12)
        degrade(g, [n.withAlphaComponent(0), n.withAlphaComponent(0.8), n.withAlphaComponent(0.97), n], [0, 0.3, 0.6, 1], .zero, CGPoint(x: 0, y: hh), bounds); degradeR(g, CGPoint(x: CX, y: Y - 150), 460, ACC, 0.16)
        ecrit(m ? "Fais glisser jusqu’au chrono de l’image" : "Fais glisser jusqu’à ce que le score suive l’image", CX, hh - 470, police(32, .medium), CL, 1)
        let T = police(112, .bold), gros = m ? Self.mmss(ch) : (vue.deca >= 0 ? "+" : "−") + Self.mmss(abs(vue.deca)), L = large(gros, T); rond(CX - L / 2 - 44, hh - 438, L + 88, 128, 26, n); ACC.setStroke(); let c = UIBezierPath(roundedRect: CGRect(x: CX - L / 2 - 44, y: hh - 438, width: L + 88, height: 128), cornerRadius: 26); c.lineWidth = 3; c.stroke(); ecrit(gros, CX, hh - 334, T, .white, 1)
        let e = but.timeIntervalSinceNow > -0.35; for s in [-1, 1] { let q = CX + CGFloat(s) * (L / 2 + 92 + (e && sens == s ? 12 : 0)), z: CGFloat = 20, d = CGFloat(s), p = UIBezierPath(); p.move(to: CGPoint(x: q - d * z / 2, y: hh - 374 - z)); p.addLine(to: CGPoint(x: q + d * z / 2, y: hh - 374)); p.addLine(to: CGPoint(x: q - d * z / 2, y: hh - 374 + z)); p.lineWidth = 7; p.lineCapStyle = .round; p.lineJoinStyle = .round; (e && sens == s ? ACC : bl(0.6)).setStroke(); p.stroke() }
        let s = f.a(x), S = police(60, .bold), sc = "\(s.a) – \(s.b)"; ecrit("Score à cet instant", 96, hh - 408, police(27, .regular), GR); ecrit(sc, 96, hh - 344, S, .white); ecrit(P.nom, 96 + large(sc, S) + 26, hh - 346, police(28, .medium), ACC)
        ecrit("Lecture automatique", 1824, hh - 408, police(27, .regular), GR, 2); ecrit(vue.lu.map { "chrono vu, " + Self.mmss(Double($0)) } ?? "je cherche le chrono…", 1824, hh - 352, police(34, .medium), vue.lu != nil ? ACC : CL, 2)
        bl(0.09).setFill(); UIRectFillUsingBlendMode(CGRect(x: 0, y: Y - 62, width: 1920, height: 124), .normal); bl(0.3).setFill(); for y in [Y - 62, Y + 60] { UIRectFillUsingBlendMode(CGRect(x: 0, y: y, width: 1920, height: 2), .normal) }
        let base = (ch / 10).rounded(.down) * 10; for j in -26...26 { let u = base + Double(j * 10), q = CX + CGFloat(u - ch) * PX; guard q > -60, q < 1980, u >= Double(max(0, P.m0) * 60) else { continue }; let mi = Int(u) % 60 == 0, a = 1 - min(1, abs(q - CX) / 1000) * 0.7; bl((mi ? 0.8 : 0.3) * a).setFill(); UIRectFillUsingBlendMode(CGRect(x: q - (mi ? 2 : 1), y: Y - 58, width: mi ? 4 : 2, height: mi ? 34 : 16), .normal); if mi { ecrit("\(Int(u) / 60)’", q, Y + 12, police(32, .medium), bl(a), 1) } }
        let mx = max(0.01, f.onde.map { max($0.a, $0.b) }.max() ?? 0); for q in f.onde { let u = CX + CGFloat(q.t - x) * PX; guard u > -20, u < 1940 else { continue }; let z = CGFloat(max(q.a, q.b) / mx) * 34; (q.a >= q.b ? ca : cb).withAlphaComponent(0.85).setFill(); UIRectFillUsingBlendMode(CGRect(x: u - 5, y: Y + 58 - z, width: 10, height: z), .normal) }
        for q in f.faits where ["but", "ro"].contains(q.genre) && (q.t <= x || vue.tout) { let u = CX + CGFloat(q.t - x) * PX; guard u > -200, u < 2120 else { continue }; let k = q.cote == 0 ? ca : cb; k.setFill(); UIRectFill(CGRect(x: u - 3, y: Y - 92, width: 6, height: 152)); degradeR(g, CGPoint(x: u, y: Y - 96), 46, k, 0.7); rond(u - 17, Y - 113, 34, 34, 17, .white); rond(u - 11, Y - 107, 22, 22, 11, k); ecrit((q.genre == "ro" ? "Rouge " : "But ") + q.nom + " " + q.minute, u + 28, Y - 86, police(27, .medium), .white) }
        degradeR(g, CGPoint(x: CX, y: Y), 120, ACC, 0.4); ACC.setFill(); UIRectFill(CGRect(x: CX - 3, y: Y - 78, width: 6, height: 156)); for d in [CGFloat(-1), 1] { let p = UIBezierPath(); p.move(to: CGPoint(x: CX - 16, y: Y + d * 80)); p.addLine(to: CGPoint(x: CX + 16, y: Y + d * 80)); p.addLine(to: CGPoint(x: CX, y: Y + d * 60)); p.close(); p.fill() }
        var bx: CGFloat = 96; let F = police(24, .bold), G = police(26, .medium); for (a, b) in [("◀ ▶", "glisser, maintiens pour aller vite"), ("▲ ▼", m ? "changer de mi-temps" : "changer de période"), ("OK", "c’est bon"), ("Menu", "annuler")] { let z = large(a, F) + 28; rond(bx, hh - 72, z, 42, 10, bl(0.18)); ecrit(a, bx + 14, hh - 42, F, .white); bx += z + 12; ecrit(b, bx, hh - 42, G, CL); bx += large(b, G) + 40 }
    }
}
