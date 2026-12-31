import UIKit

/// Le film d'un match enregistré : chaque fait à sa place dans l'enregistrement, donné par la page. Rien n'est montré avant que l'image n'y soit.
struct FilmMatch {
    struct Cote { let nom: String, logo: String, couleur: UIColor }
    struct Fait { var t: Double, genre: String, cote: Int, a: Int, b: Int, nom: String, minute: String, detail: String, points: Int, mot: String }
    struct Periode { var t: Double, nom: String, m0: Int, max: Int }
    struct Compte { let nom: String; var faits: [(t: Double, cote: Int, n: Int)] }
    let a: Cote, b: Cote, cle: String, chances: Bool, pauvre: Bool, vif: Bool, sport: String, mode: String, teintes: [String]
    var faits: [Fait], periodes: [Periode], estime: Bool, onde: [(t: Double, a: Double, b: Double)], comptes: [Compte]
    static func couleur(_ s: String, _ d: UInt32) -> UIColor { let v = UInt32(s.replacingOccurrences(of: "#", with: ""), radix: 16) ?? d; return UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
    init?(_ s: String) {
        guard let o = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any], (o["ok"] as? Int) == 1, let x = o["a"] as? [String: Any], let y = o["b"] as? [String: Any] else { return nil }
        let c = { (z: [String: Any], d: UInt32) in Cote(nom: z["n"] as? String ?? "", logo: z["l"] as? String ?? "", couleur: FilmMatch.couleur(z["c"] as? String ?? "", d)) }; a = c(x, 0x6FC3FF); b = c(y, 0xFFB35C); estime = (o["est"] as? Int) == 1; cle = o["u"] as? String ?? ""; chances = o["mm"] as? String == "w"; pauvre = o["mm"] as? String == "p"; mode = o["mm"] as? String ?? ""; sport = o["sp"] as? String ?? ""; teintes = [x["c"] as? String ?? "", y["c"] as? String ?? ""]; vif = (o["vif"] as? Int) == 1
        let n = { (q: [Any], i: Int) in i < q.count ? (q[i] as? NSNumber)?.doubleValue ?? 0 : 0 }, t = { (q: [Any], i: Int) in i < q.count ? q[i] as? String ?? "" : "" }
        faits = (o["K"] as? [[Any]] ?? []).map { q in Fait(t: n(q, 0) / 1000, genre: t(q, 1), cote: Int(n(q, 2)), a: Int(n(q, 3)), b: Int(n(q, 4)), nom: t(q, 5), minute: t(q, 6), detail: t(q, 7), points: max(1, Int(n(q, 8))), mot: t(q, 9).isEmpty ? "BUT" : t(q, 9)) }
        onde = (o["M"] as? [[Any]] ?? []).map { q in (t: n(q, 0) / 1000, a: n(q, 1), b: n(q, 2)) }
        comptes = (o["C"] as? [[Any]] ?? []).map { c in Compte(nom: t(c, 0), faits: (c.count > 1 ? c[1] as? [[Any]] ?? [] : []).map { q in (t: n(q, 0) / 1000, cote: Int(n(q, 1)), n: q.count > 2 ? Int(n(q, 2)) : 1) }) }
        periodes = (o["P"] as? [[Any]] ?? []).map { q in Periode(t: n(q, 0) / 1000, nom: t(q, 1), m0: Int(n(q, 2)), max: Int(n(q, 3))) }
    }
    /// pour le téléphone : le film sans l'adresse de la vidéo ; la marque change dès que le film ou son réglage change
    var marque: String { "\(faits.count).\(onde.count).\(Int((periodes.first?.t ?? 0) * 10)).\(Int((periodes.last?.t ?? 0) * 10)).\(Int((onde.last?.t ?? 0) * 10))" }
    var json: [String: Any] {
        let ms = { (t: Double) in Int(t * 1000) }
        let K: [[Any]] = faits.map { q in [ms(q.t), q.genre, q.cote, q.a, q.b, q.nom, q.minute, q.detail] }, M: [[Any]] = onde.map { q in [ms(q.t), q.a, q.b] }, P: [[Any]] = periodes.map { q in [ms(q.t), q.nom, q.m0, q.max] }
        let C: [[Any]] = comptes.map { c in [c.nom, c.faits.map { q in [ms(q.t), q.cote, q.n] }] }
        return ["K": K, "M": M, "P": P, "C": C, "mm": mode, "sp": sport, "ca": teintes[0], "cb": teintes[1]]
    }
    /// score, minute et période à cet instant de l'enregistrement
    func a(_ x: Double) -> (a: Int, b: Int, minute: String, periode: String, jeu: Bool) {
        let f = faits.last { $0.t <= x }; guard let p = periodes.last(where: { $0.t <= x }) else { return (0, 0, "", "Avant-match", false) }; var m = p.m0 == -1 ? f?.minute ?? "" : ""
        if p.m0 >= 0 { let k = p.m0 + Int((x - p.t) / 60) + 1; m = k > p.max ? "\(p.max)+\(k - p.max)’" : "\(k)’" }; return (f?.a ?? 0, f?.b ?? 0, m, p.nom, p.m0 >= -1)
    }
}

let ACC = UIColor(red: 0.56, green: 0.89, blue: 1, alpha: 1)
private let NUIT = UIColor(red: 0.03, green: 0.045, blue: 0.07, alpha: 0.95), GRIS = UIColor(red: 0.79, green: 0.81, blue: 0.85, alpha: 1)
extension UIColor {
    var rvb: (CGFloat, CGFloat, CGFloat) { var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; getRed(&r, green: &g, blue: &b, alpha: &a); return (r, g, b) }
    func fonce(_ k: CGFloat) -> UIColor { let c = rvb; return UIColor(red: c.0 * k, green: c.1 * k, blue: c.2 * k, alpha: 1) }
    var claire: Bool { let c = rvb; return c.0 * 0.3 + c.1 * 0.6 + c.2 * 0.1 > 0.65 }
    func eclaire(_ k: CGFloat) -> UIColor { let c = rvb; return UIColor(red: c.0 + (1 - c.0) * k, green: c.1 + (1 - c.1) * k, blue: c.2 + (1 - c.2) * k, alpha: 1) }
    var vive: UIColor { let c = rvb, k: CGFloat = 0.45; return UIColor(red: c.0 + (1 - c.0) * k, green: c.1 + (1 - c.1) * k, blue: c.2 + (1 - c.2) * k, alpha: 1) }
}
func police(_ t: CGFloat, _ g: UIFont.Weight) -> UIFont { .monospacedDigitSystemFont(ofSize: t, weight: g) }
func large(_ s: String, _ f: UIFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: f]).width }
/// al : 0 à gauche, 1 au centre, 2 à droite ; y est la ligne de base
func ecrit(_ s: String, _ x: CGFloat, _ y: CGFloat, _ f: UIFont, _ c: UIColor, _ al: Int = 0) { let w = large(s, f); (s as NSString).draw(at: CGPoint(x: al == 0 ? x : al == 1 ? x - w / 2 : x - w, y: y - f.ascender), withAttributes: [.font: f, .foregroundColor: c]) }
func court(_ s: String, _ f: UIFont, _ m: CGFloat) -> String { var t = s; while t.count > 1, large(t == s ? t : t + "…", f) > m { t.removeLast() }; return t == s ? s : t.trimmingCharacters(in: .whitespaces) + "…" }
func logo(_ i: UIImage?, _ x: CGFloat, _ y: CGFloat, _ q: CGFloat) { guard let i, i.size.width > 0 else { return }; let k = q / max(i.size.width, i.size.height), w = i.size.width * k, h = i.size.height * k; i.draw(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)) }
func degrade(_ g: CGContext, _ c: [UIColor], _ l: [CGFloat], _ a: CGPoint, _ b: CGPoint) { if let d = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: c.map(\.cgColor) as CFArray, locations: l) { g.drawLinearGradient(d, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) } }

func degrade(_ g: CGContext, _ c: [UIColor], _ l: [CGFloat], _ a: CGPoint, _ b: CGPoint, _ q: CGRect) { g.saveGState(); g.clip(to: q); degrade(g, c, l, a, b); g.restoreGState() }
func degradeR(_ g: CGContext, _ p: CGPoint, _ q: CGFloat, _ c: UIColor, _ a: CGFloat) { if let d = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [c.withAlphaComponent(a).cgColor, c.withAlphaComponent(a * 0.35).cgColor, c.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 0.4, 1]) { g.drawRadialGradient(d, startCenter: p, startRadius: 0, endCenter: p, endRadius: q, options: []) } }

/// L'annonce d'un but, au moment où l'image y est : le bandeau s'ouvre à la couleur de l'équipe, le chiffre bascule.
@MainActor final class CarteBut: UIView {
    private let f: FilmMatch, q: FilmMatch.Fait, logos: [String: UIImage], t0 = CACurrentMediaTime(); private var lien: CADisplayLink?; private let D = 8.5
    var fige: Double?
    private let ech: CGFloat
    init(_ f: FilmMatch, _ q: FilmMatch.Fait, _ l: [String: UIImage], large w: CGFloat, y: CGFloat, ech: CGFloat = 1) { self.ech = ech; self.f = f; self.q = q; logos = l; super.init(frame: CGRect(x: 0, y: y, width: w, height: 170 * ech)); isOpaque = false; backgroundColor = .clear; isUserInteractionEnabled = false }
    required init?(coder: NSCoder) { nil }
    override func didMoveToSuperview() { super.didMoveToSuperview(); lien?.invalidate(); lien = nil; guard superview != nil, fige == nil else { return }; let l = CADisplayLink(target: self, selector: #selector(bat)); l.preferredFramesPerSecond = 60; l.add(to: .main, forMode: .common); lien = l }
    @objc private func bat() { let e = CACurrentMediaTime() - t0; if e > D { removeFromSuperview(); return }; if e < 1.6 { setNeedsDisplay() }; let s = max(0, min(1, (e - D + 0.5) / 0.5)); alpha = 1 - s; transform = CGAffineTransform(translationX: -260 * s, y: 0) }
    override func draw(_ r: CGRect) {
        guard let g = UIGraphicsGetCurrentContext() else { return }; let e = fige ?? CACurrentMediaTime() - t0, ou = { (x: Double) -> CGFloat in let v = max(0, min(1, x)); return CGFloat(1 - pow(1 - v, 3)) }
        let but = q.genre == "but", per = q.genre == "per", T = q.cote == 0 ? f.a : f.b, c = per ? ACC : q.genre == "ro" ? UIColor(red: 1, green: 0.3, blue: 0.37, alpha: 1) : T.couleur, gros = but ? q.mot : per ? q.nom : "Carton rouge", nom = per ? "" : q.nom.isEmpty || q.nom.uppercased() == q.mot ? T.nom : q.nom, sous = T.nom + (q.detail.isEmpty ? "" : ", " + q.detail), sc = "\(q.a) – \(q.b)"
        let H: CGFloat = but ? 150 : 104, y: CGFloat = 10, x: CGFloat = 96, G = police(but ? 84 : 46, .heavy), N = police(46, .bold), P = police(28, .medium), S = police(but ? 84 : 52, .bold), wg = large(gros, G) + (but ? 84 : 64), wn = per ? 0 : max(large(nom, N), large(sous, P)) + 190, ws = large(sc, S) + 90, W = wg + wn + ws, p1 = ou(e / 0.38), p2 = ou((e - 0.26) / 0.48), z = max(1, min(ech, 1728 / W)); g.translateBy(x: 96 - 96 * z, y: 0); g.scaleBy(x: z, y: z)
        g.saveGState(); g.clip(to: CGRect(x: x, y: y, width: (wg + (W - wg) * p2) * max(0.01, p1), height: H)); NUIT.setFill(); UIBezierPath(roundedRect: CGRect(x: x, y: y, width: W, height: H), cornerRadius: 24).fill()
        g.saveGState(); UIBezierPath(roundedRect: CGRect(x: x, y: y, width: wg, height: H), byRoundingCorners: [.topLeft, .bottomLeft], cornerRadii: CGSize(width: 24, height: 24)).addClip(); degrade(g, [c.fonce(per ? 1 : 0.95), c.fonce(per ? 0.86 : 0.6)], [0, 1], CGPoint(x: x, y: y), CGPoint(x: x + wg, y: y + H))
        if e > 0.3, e < 1.25 { let rx = x + CGFloat((e - 0.3) / 0.9) * (wg + 260) - 130, w = { (a: CGFloat) in UIColor(white: 1, alpha: a) }; degrade(g, [w(0), w(0.6), w(0)], [0, 0.5, 1], CGPoint(x: rx - 90, y: y), CGPoint(x: rx + 90, y: y + 40)) }; g.restoreGState()
        ecrit(gros, x + wg / 2, y + H / 2 + G.pointSize * 0.35, G, c.claire ? UIColor(white: 0.03, alpha: 1) : .white, 1)
        if !per { logo(logos[T.logo], x + wg + 78, y + H / 2, but ? 96 : 68); ecrit(nom, x + wg + 146, y + H / 2 + 2, N, .white); ecrit(sous, x + wg + 146, y + H / 2 + 42, P, GRIS) }
        let sx = x + W - ws / 2; var sy = y + H / 2 + 18; if !per, !q.minute.isEmpty { ecrit(q.minute, sx, y + H - 14, police(26, .medium), ACC, 1); sy -= but ? 6 : 10 }
        if but { let b = max(0, min(1, (e - 0.9) / 0.42)), d = large(" – ", S); ecrit(" – ", sx, sy, S, .white, 1)
            for k in 0...1 { let moi = q.cote == k, v = k == 0 ? q.a : q.b, n = moi && b < 0.5 ? v - q.points : v, z = moi && b < 1 ? abs(1 - 2 * b) : 1; g.saveGState(); g.translateBy(x: 0, y: sy - 30); g.scaleBy(x: 1, y: max(0.04, CGFloat(z))); ecrit("\(n)", k == 0 ? sx - d / 2 : sx + d / 2, 30, S, moi && b >= 0.5 ? c.vive : .white, k == 0 ? 2 : 0); g.restoreGState() } } else { ecrit(sc, sx, sy, S, .white, 1) }
        g.restoreGState()
    }
}

/// Une rediffusion redemandée à partir d'une autre minute.
enum Rediff {
    private static func heure(_ s: String, _ m: Int) -> String? {
        guard let r = s.range(of: "\\d{4}-\\d\\d-\\d\\d([_: ]|%3A)\\d\\d([-:]|%3A)\\d\\d", options: .regularExpression) else { return nil }; let x = String(s[r]), j = String(x.prefix(10)), mm = String(x.suffix(2)), reste = String(x.dropFirst(10).dropLast(2)), s1 = reste.hasPrefix("%3A") ? "%3A" : String(reste.prefix(1)), hh = String(reste.dropFirst(s1.count).prefix(2)), s2 = String(reste.dropFirst(s1.count + 2))
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd HH mm"; guard let d = f.date(from: "\(j) \(hh) \(mm)") else { return nil }; let q = f.string(from: d.addingTimeInterval(Double(m) * 60)).split(separator: " "); return s.replacingCharacters(in: r, with: q[0] + s1 + q[1] + s2 + q[2])
    }
    static func decale(_ u: String, _ m: Int) -> String? {
        if m == 0 { return u }
        func morceau(_ p: String, _ s: String) -> Range<String.Index>? { s.range(of: p, options: .regularExpression) }
        if let r = morceau("(?<=/timeshift/)[^/]+/[^/]+/\\d+/[^/]+(?=/)", u) { var P = u[r].components(separatedBy: "/"); guard let d = Int(P[2]), let h = heure(P[3], m) else { return nil }; P[2] = "\(max(1, d - m))"; P[3] = h; return u.replacingCharacters(in: r, with: P.joined(separator: "/")) }
        if u.contains("timeshift.php"), let r = morceau("(?<=[?&]start=)[^&]+", u), let h = heure(String(u[r]), m) { var v = u.replacingCharacters(in: r, with: h); if let q = morceau("(?<=[?&]duration=)\\d+", v), let d = Int(v[q]) { v.replaceSubrange(q, with: "\(max(1, d - m))") }; return v }
        if let r = morceau("(?<=timeshift_abs-|archive-|[?&]utc=)\\d{9,11}", u), let t = Int(u[r]) { return u.replacingCharacters(in: r, with: "\(t + m * 60)") }; return nil
    }
}
