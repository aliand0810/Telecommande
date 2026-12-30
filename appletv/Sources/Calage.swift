import AVFoundation
import UIKit

/// Le film du match se règle sur le chronomètre visible à l'image : une image par seconde tant qu'on cherche, puis un contrôle toutes les deux minutes.
@MainActor final class Calage {
    private var L: [(t: Double, c: Int)] = [], suiv = Date.distantPast, occupe = false, bas = false, essais = 0, vides = 0, tour = 0
    private(set) var demande = false, pannes = 0, lu: (Int, Date)?
    /// chrono vu il y a peu
    var vu: Int? { lu.flatMap { $0.1.timeIntervalSinceNow > -20 ? $0.0 : nil } }
    var cale: ((Double, Int, Bool) -> Bool)?, rate: (() -> Void)?
    func neuf() { tour += 1; L = []; suiv = .distantPast; occupe = false; bas = false; essais = 0; vides = 0; pannes = 0; demande = false; lu = nil }
    func force(demande dem: Bool = true) { L = []; suiv = .distantPast; essais = 0; vides = 0; pannes = 0; demande = dem }
    func saut() { L = []; suiv = min(suiv, Date().addingTimeInterval(2.5)); essais = 0 }
    /// place : instant de l'image dans le programme, en secondes
    func regarde(_ m: Moteur, place: @escaping () -> Double) {
        guard !occupe, Date() >= suiv, !m.enPause else { return }; guard pannes < 9 else { if demande { demande = false; rate?() }; return }
        occupe = true; suiv = Date().addingTimeInterval(0.9); let n = tour, p = place()
        m.lisImage(bas: bas) { [weak self] v in guard let s = self, s.tour == n else { return }; s.occupe = false; s.recu(p, v, m) }
    }
    private func recu(_ p: Double, _ v: [Int]?, _ m: Moteur) {
        guard let v else { pannes += 1; return }; pannes = 0; essais += 1
        if v.isEmpty { vides += 1; if vides % 4 == 0, L.isEmpty { bas.toggle() } } else { vides = 0; if v.count == 1 { lu = (v[0], Date()) }; L += v.map { (p, $0) } }
        L.removeAll { p - $0.t > 60 || p < $0.t }; if L.count > 80 { L.removeFirst(L.count - 80) }
        if let d = Chrono.accord(L) { L = []; if cale?(d, Int(p - d), demande) == true { demande = false; essais = 0; suiv = Date().addingTimeInterval(120); m.finImage(); return } }
        if essais >= 25 { if demande { demande = false; rate?() }; essais = 0; suiv = Date().addingTimeInterval(vides > 10 ? 20 : 6); m.finImage() }
    }
}

extension FilmMatch {
    /// d : décalage par période, en secondes ; nil si elle n'a jamais été lue, elle suit alors la dernière lue
    func applique(_ d: [Double?]) -> FilmMatch {
        guard let un = d.compactMap({ $0 }).first else { return self }; var der = un, dp: [Double] = []; for i in periodes.indices { if i < d.count, let x = d[i] { der = x }; dp.append(der) }
        let P0 = periodes, de = { (t: Double) -> Double in P0.lastIndex { $0.t <= t }.map { dp[$0] } ?? dp.first ?? 0 }; var f = self; f.estime = false
        for i in P0.indices { f.periodes[i].t += dp[i] }; for i in f.faits.indices { f.faits[i].t += de(f.faits[i].t) + (f.faits[i].genre == "per" ? 0 : 3) }; for i in f.onde.indices { f.onde[i].t += de(f.onde[i].t) }
        for c in f.comptes.indices { for i in f.comptes[c].faits.indices { f.comptes[c].faits[i].t += de(f.comptes[c].faits[i].t) } }; return f
    }
    /// quelle période correspond à ce chrono ? La plus proche de ce qui était prévu.
    func trouve(_ ec: Double, _ sec: Int, regle: FilmMatch) -> (i: Int, d: Double, saut: Double)? {
        var m: (i: Int, d: Double, saut: Double)?; for (i, q) in regle.periodes.enumerated() where q.m0 >= 0 && sec >= q.m0 * 60 - 5 && sec <= (q.max + 16) * 60 { let T = ec + Double(q.m0 * 60), e = T - q.t; if m == nil || abs(e) < abs(m!.saut) { m = (i, T - periodes[i].t, e) } }
        guard let m, abs(m.saut) <= (estime ? 5400 : vif ? 1200 : 2700) else { return nil }; return m
    }
}

/// Les chiffres d'une bande de l'image, en niveaux de gris, hors du fil principal.
enum Bande {
    static func lis(_ b: CVPixelBuffer, bas: Bool) -> [Int]? {
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }; let w = CVPixelBufferGetWidthOfPlane(b, 0), h = CVPixelBufferGetHeightOfPlane(b, 0), l = CVPixelBufferGetBytesPerRowOfPlane(b, 0); guard w == 1920, h == 1080, let p = CVPixelBufferGetBaseAddressOfPlane(b, 0) else { return nil }
        var g = [UInt8](repeating: 0, count: w * 260); g.withUnsafeMutableBytes { d in for y in 0..<260 { memcpy(d.baseAddress! + y * w, p + (y + (bas ? 820 : 0)) * l, w) } }; return tri(g)
    }
    static func lis(_ i: UIImage, bas: Bool) -> [Int]? {
        guard let c = i.cgImage else { return nil }; let w = 1920, h = 1080; var g = [UInt8](repeating: 0, count: w * h); let ok = g.withUnsafeMutableBytes { d -> Bool in guard let x = CGContext(data: d.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }; x.draw(c, in: CGRect(x: 0, y: 0, width: w, height: h)); return true }
        let o = bas ? 820 * w : 0; return ok ? tri(Array(g[o..<o + w * 260])) : nil
    }
    private static func tri(_ g: [UInt8]) -> [Int] { Chrono.lis(g, 1920, 260).filter { $0.sur > 0.75 }.map(\.sec) }
}
