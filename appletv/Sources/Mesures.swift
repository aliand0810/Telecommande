import UIKit
import AVFoundation

/// Ce que l'Apple TV reçoit vraiment, seconde par seconde. Rien n'est inventé : ce qui n'est pas mesuré n'est pas affiché.
struct Mesure {
    static let N = 60
    var net: [Double] = [], total = 0.0, besoin = 0.0, reserve = -1.0, but = 0.0, mo = -1.0, coupures = -1, perdues = -1, montrees = 0, puces: [String] = [], lignes: [(String, String)] = [], appareil = false
    private var avant: Double?, quand = Date()
    /// octets : compteur qui ne fait que monter ; il repart de zéro quand la source change
    mutating func ajoute(_ octets: Double) {
        let n = Date(), d = n.timeIntervalSince(quand); defer { avant = octets; quand = n }
        guard let a = avant, d > 0.2, d < 4 else { return }; let x = octets >= a ? octets - a : octets
        net.append(x * 8 / d / 1e6); if net.count > Mesure.N { net.removeFirst() }; total += x / 1_048_576
    }
    var moyenne: Double { let k = net.suffix(10); return k.isEmpty ? -1 : k.reduce(0, +) / Double(k.count) }
    static func un(_ v: Double) -> String { v >= 100 ? String(Int(v.rounded())) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") }
    static func duree(_ s: Double) -> String { let n = Int(s); return n >= 60 ? "\(n / 60) min" + (n % 60 > 0 ? String(format: " %02d", n % 60) : "") : "\(n) s" }
    /// phrase et ton (0 bien, 1 à surveiller, 2 mauvais) : d'abord la réserve, car un débit bas est normal quand elle est pleine
    var verdict: (String, Int) {
        if net.count < 3 { return ("Mesure en cours…", 0) }
        if reserve >= 0, reserve < 5, besoin > 0, moyenne < besoin { return ("Connexion trop lente pour cette image : une coupure est possible", 2) }
        if reserve >= 0, reserve < 5 { return ("La réserve se remplit", 1) }
        if coupures > 0 { return ("\(coupures) coupure\(coupures > 1 ? "s" : "") depuis le début, mais la réserve tient", 1) }
        if perdues >= 0, montrees > 300, Double(perdues) > Double(montrees) * 0.03 { return ("L'Apple TV saute des images", 1) }
        if reserve >= 8 { return ("Lecture stable, \(Mesure.duree(reserve)) d'avance", 0) }
        return (besoin > 0 && moyenne >= besoin ? "Ta connexion suit le rythme du flux" : "Lecture en cours", 0)
    }
    var json: [String: Any] {
        let r = { (x: Double) in (x * 100).rounded() / 100 }, v = verdict
        return ["net": net.map(r), "total": r(total), "besoin": r(besoin), "reserve": Int(reserve), "but": Int(but), "mo": Int(mo), "coupures": coupures, "perdues": perdues, "montrees": montrees, "puces": puces, "lignes": lignes.map { [$0.0, $0.1] }, "mot": v.0, "ton": v.1, "appareil": appareil]
    }
    /// octets reçus par l'appareil (Wi-Fi et câble), pour les vidéos que le lecteur d'Apple charge lui-même
    static var recus: Double {
        var p: UnsafeMutablePointer<ifaddrs>?, t = 0.0; guard getifaddrs(&p) == 0 else { return 0 }; defer { freeifaddrs(p) }; var i = p
        while let a = i { defer { i = a.pointee.ifa_next }; guard let s = a.pointee.ifa_addr, s.pointee.sa_family == UInt8(AF_LINK), String(cString: a.pointee.ifa_name).hasPrefix("en"), let d = a.pointee.ifa_data else { continue }; t += Double(d.assumingMemoryBound(to: if_data.self).pointee.ifi_ibytes) }
        return t
    }
    static func code(_ c: FourCharCode) -> String {
        let s = String([24, 16, 8, 0].compactMap { UnicodeScalar(UInt8(truncatingIfNeeded: c >> $0)) }.map(Character.init)).lowercased().trimmingCharacters(in: .whitespaces)
        switch s { case "avc1", "avc3", "h264": return "H.264"; case "hvc1", "hev1", "hevc": return "HEVC"; case "dvh1", "dvhe": return "Dolby Vision"; case "av01": return "AV1"; case "mp2v", "mpgv": return "MPEG-2"; case "mp4a", "aac": return "AAC"; case "ac-3", "a52": return "Dolby"; case "ec-3", "eac3": return "Dolby Digital+"; case ".mp3", "mpga", "mp3": return "MP3"; case "dts": return "DTS"; default: return "" }
    }
    static func ts(_ y: Int) -> String { switch y { case 0x1b: return "H.264"; case 0x24: return "HEVC"; case 1, 2: return "MPEG-2"; case 0x0f, 0x11: return "AAC"; case 0x81: return "Dolby"; case 0x87: return "Dolby Digital+"; case 3, 4: return "MPEG audio"; default: return "" } }
}

/// Le panneau de droite, par-dessus la vidéo : même présentation que la touche i de la Sony.
@MainActor final class PanneauMesures: UIView {
    private let ACC = UIColor(red: 0.56, green: 0.89, blue: 1, alpha: 1), AMB = UIColor(red: 1, green: 0.77, blue: 0.35, alpha: 1), ROU = UIColor(red: 1, green: 0.42, blue: 0.45, alpha: 1), G1 = UIColor(red: 0.79, green: 0.81, blue: 0.85, alpha: 1), G2 = UIColor(red: 0.6, green: 0.63, blue: 0.69, alpha: 1)
    private let fond = CAGradientLayer(), point = UIView(), cadre = UIView(), ligne = CAShapeLayer(), aire = CAShapeLayer(), glisse = CALayer(), besoinL = CAShapeLayer()
    private var m = Mesure(), ech = 10.0
    private let X0 = 150.0, X1 = 1160.0, Y0 = 352.0, Y1 = 556.0
    init(hauteur h: CGFloat, largeur w: CGFloat) {
        super.init(frame: CGRect(x: w - 1230, y: 0, width: 1230, height: h)); isOpaque = false; backgroundColor = .clear; isUserInteractionEnabled = false; contentMode = .redraw
        fond.frame = bounds; fond.startPoint = CGPoint(x: 0, y: 0.5); fond.endPoint = CGPoint(x: 1, y: 0.5); fond.colors = [UIColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 0).cgColor, UIColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 0.95).cgColor]; fond.locations = [0, 0.155]
        point.frame = CGRect(x: X0, y: 66, width: 18, height: 18); point.layer.cornerRadius = 9; point.backgroundColor = ACC; addSubview(point)
        let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 1; a.toValue = 0.35; a.duration = 0.75; a.autoreverses = true; a.repeatCount = .infinity; a.isRemovedOnCompletion = false; point.layer.add(a, forKey: "p")
        cadre.frame = CGRect(x: X0, y: Y0 - 8, width: X1 - X0, height: Y1 - Y0 + 8); cadre.clipsToBounds = true; addSubview(cadre); glisse.frame = cadre.bounds; cadre.layer.addSublayer(glisse)
        aire.fillColor = ACC.withAlphaComponent(0.2).cgColor; ligne.fillColor = nil; ligne.strokeColor = ACC.cgColor; ligne.lineWidth = 4.5; ligne.lineJoin = .round; glisse.addSublayer(aire); glisse.addSublayer(ligne)
        besoinL.strokeColor = AMB.cgColor; besoinL.lineWidth = 3; besoinL.lineDashPattern = [14, 12]; besoinL.fillColor = nil; cadre.layer.addSublayer(besoinL)
    }
    required init?(coder: NSCoder) { nil }
    override func didMoveToSuperview() { super.didMoveToSuperview(); if let s = superview { fond.frame = frame; s.layer.insertSublayer(fond, below: layer) } else { fond.removeFromSuperlayer() } }

    func maj(_ x: Mesure) {
        m = x; let mx = max(m.besoin * 1.3, m.net.max() ?? 0), e = [5.0, 10, 20, 40, 60, 100, 150, 250, 400, 700, 1000, 2000].first { $0 >= mx * 1.08 } ?? 2000; ech = e
        let pas = (X1 - X0) / Double(Mesure.N - 2), w = X1 - X0, h = Y1 - Y0, n = m.net.count, y = { (v: Double) in 8 + h - h * min(1, v / e) }, c = UIBezierPath(), f = UIBezierPath(); var a = CGPoint.zero
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (i, v) in m.net.enumerated() { let p = CGPoint(x: w + pas - Double(n - 1 - i) * pas, y: y(v)); if i == 0 { c.move(to: p); f.move(to: CGPoint(x: p.x, y: 8 + h)); f.addLine(to: p) } else { let k = (a.x + p.x) / 2; for b in [c, f] { b.addCurve(to: p, controlPoint1: CGPoint(x: k, y: a.y), controlPoint2: CGPoint(x: k, y: p.y)) } }; a = p }
        if n > 0 { f.addLine(to: CGPoint(x: a.x, y: 8 + h)); f.close() }; ligne.path = c.cgPath; aire.path = f.cgPath
        let b = UIBezierPath(); if m.besoin > 0 { b.move(to: CGPoint(x: 0, y: y(m.besoin))); b.addLine(to: CGPoint(x: w, y: y(m.besoin))) }; besoinL.path = b.cgPath; glisse.transform = CATransform3DMakeTranslation(-pas, 0, 0); CATransaction.commit()
        let s = CABasicAnimation(keyPath: "transform.translation.x"); s.fromValue = 0; s.toValue = -pas; s.duration = 1; glisse.add(s, forKey: "g"); setNeedsDisplay()
    }
    @discardableResult private func e(_ s: String, _ x: Double, _ base: Double, _ t: Double, _ g: UIFont.Weight, _ c: UIColor, droite: Bool = false, large: Double = 2000) -> Double {
        let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail; let f = UIFont.monospacedDigitSystemFont(ofSize: t, weight: g), a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c, .paragraphStyle: p]), w = min(Double(a.size().width.rounded(.up)) + 1, large)
        a.draw(with: CGRect(x: droite ? x - w : x, y: base - Double(f.ascender), width: w, height: Double(f.lineHeight)), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil); return w
    }
    private func chiffre(_ x: Double, _ n: String, _ v: String, _ s: String, _ c: UIColor) { UIColor(white: 1, alpha: 0.2).setFill(); UIRectFill(CGRect(x: x, y: 724, width: 290, height: 2)); e(n, x, 764, 27, .regular, G1); let w = e(v, x, 830, 64, .medium, c); e(s, x + w + 14, 830, 26, .regular, G2, large: 310 - w) }
    override func draw(_ r: CGRect) {
        e("Mesuré en direct, chaque seconde", X0 + 34, 85, 30, .medium, .white); var x = X0
        for s in m.puces { let w = Double((s as NSString).size(withAttributes: [.font: UIFont.monospacedDigitSystemFont(ofSize: 28, weight: .medium)]).width) + 38; let b = UIBezierPath(roundedRect: CGRect(x: x, y: 112, width: w, height: 52), cornerRadius: 13); b.lineWidth = 2.5; UIColor(white: 1, alpha: 0.55).setStroke(); b.stroke(); e(s, x + 19, 148, 28, .medium, .white); x += w + 12 }
        let v = m.net.last; e(m.appareil ? "Débit reçu par l'Apple TV" : "Débit reçu", X0, 226, 30, .regular, G1); let w = e(v.map(Mesure.un) ?? "…", X0, 326, 108, .medium, .white); e("Mb/s", X0 + w + 14, 326, 40, .medium, ACC); if let v { e(Mesure.un(v / 8) + " Mo chaque seconde", X0 + w + 14, 280, 30, .regular, G1) }
        if m.besoin > 0 { e("Le flux demande", X1, 226, 30, .regular, G1, droite: true); e(Mesure.un(m.besoin) + " Mb/s", X1, 282, 48, .medium, AMB, droite: true) }; if m.total > 1 { e((m.total >= 1024 ? Mesure.un(m.total / 1024) + " Go" : "\(Int(m.total)) Mo") + " reçus ici", X1, 326, 28, .regular, G2, droite: true) }
        for i in 0...4 { UIColor(white: 1, alpha: i == 0 ? 0.4 : 0.12).setFill(); UIRectFill(CGRect(x: X0, y: Y1 - (Y1 - Y0) * Double(i) / 4, width: X1 - X0, height: 1.5)) }
        e("\(Int(ech)) Mb/s", X0 + 8, Y0 + 26, 23, .regular, G2); e("il y a 1 min", X0, Y1 + 30, 23, .regular, G2); e("maintenant", X1, Y1 + 30, 23, .regular, G2, droite: true)
        e("Réserve", X0, 634, 30, .regular, G1); let R = m.reserve
        if R < 0 { e("non mesurée avec ce moteur", X0 + 126, 634, 30, .regular, G2) } else { e(Mesure.duree(R) + " d'avance", X0 + 126, 634, 34, .bold, .white); if m.mo >= 0 { e("\(Int(m.mo)) Mo gardés", X1, 634, 28, .regular, G2, droite: true) }; let q = min(1, R / max(1, m.but > 0 ? m.but : 60)), n = 50, l = (X1 - X0 + 7) / Double(n); for i in 0..<n { ((Double(i) + 0.5) / Double(n) <= q ? (R < 5 ? ROU : R < 8 ? AMB : ACC) : UIColor(white: 1, alpha: 0.2)).setFill(); UIBezierPath(roundedRect: CGRect(x: X0 + Double(i) * l, y: 656, width: l - 7, height: 28), cornerRadius: 4).fill() } }
        let c = (X1 - X0) / 3; chiffre(X0, "Images perdues", m.perdues < 0 ? "—" : "\(m.perdues)", m.perdues < 0 ? "non mesuré" : m.montrees > 0 ? "sur \(m.montrees)" : "", m.perdues < 0 ? G2 : .white); chiffre(X0 + c, "Coupures", m.coupures < 0 ? "—" : "\(m.coupures)", m.coupures < 0 ? "non mesuré" : m.coupures == 0 ? "aucun arrêt" : "au total", m.coupures > 0 ? AMB : m.coupures < 0 ? G2 : .white); chiffre(X0 + 2 * c, "Débit maximal", m.net.max().map(Mesure.un) ?? "…", "Mb/s, 1 min", .white)
        let d = (X1 - X0) / 2; for (i, L) in m.lignes.prefix(6).enumerated() { let a = X0 + Double(i % 2) * d, y = 886 + Double(i / 2) * 34, w = e(L.0, a, y, 25, .regular, G2) + 14; e(L.1, a + w, y, 25, .medium, G1, large: d - w - 20) }
        let z = m.verdict, y = Double(bounds.height) - 26; [ACC, AMB, ROU][z.1].setFill(); UIBezierPath(roundedRect: CGRect(x: X0, y: y - 24, width: 7, height: 30), cornerRadius: 3).fill(); e(z.0, X0 + 24, y, 29, .medium, .white, large: X1 - X0 - 30)
    }
}
