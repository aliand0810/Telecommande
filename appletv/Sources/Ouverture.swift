import UIKit
import AVFoundation

/// L'animation de lancement, puis l'ouverture : le carré « AND TV » de la vidéo grandit jusqu'à remplir l'écran, et l'application est dedans. Aucune coupure.
@MainActor final class Ouverture: UIView {
    private let scene = UIView(), film = AVPlayerLayer(), mot = UILabel(), rail = UIView(), barre = UIView(); private var joueur: AVPlayer?, fin: NSObjectProtocol?, lien: CADisplayLink?, t0 = 0.0, page: UIView?, apres: (() -> Void)?, part: CGFloat = 0, carre: CGFloat = 1
    let debut = Date()
    private static let DUREE = 1.25
    /// dans la vidéo, le carré rapetisse et monte quand les cartes tournent autour : sa taille, mesurée tous les 1/2 s de 12 à 26,5 s
    private static let TAILLE: [CGFloat] = [1, 0.941, 0.813, 0.684, 0.604] + [CGFloat](repeating: 0.594, count: 19) + [0.663, 0.797, 0.973, 1.043, 1.005, 1]
    static func taille(_ s: Double) -> CGFloat { let i = (s - 12) * 2; guard i > 0, i < Double(TAILLE.count - 1) else { return 1 }; let n = Int(i); return TAILLE[n] + (TAILLE[n + 1] - TAILLE[n]) * CGFloat(i - Double(n)) }

    override init(frame: CGRect) {
        super.init(frame: frame); backgroundColor = UIColor(red: 0.012, green: 0.063, blue: 0.11, alpha: 1); scene.frame = bounds; addSubview(scene); let w = bounds.width, h = bounds.height
        let u = Bundle.main.bundleURL.appendingPathComponent("Page/intro.mp4")
        if FileManager.default.fileExists(atPath: u.path) {
            let j = AVPlayer(url: u); joueur = j; j.actionAtItemEnd = .pause; film.player = j; film.frame = bounds; film.videoGravity = .resizeAspectFill; scene.layer.addSublayer(film); j.play()
            fin = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: j.currentItem, queue: .main) { [weak j] _ in j?.volume = 0; j?.seek(to: CMTime(seconds: 10, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { _ in j?.play() } }
        } else { let i = UIImageView(frame: bounds); i.contentMode = .center; i.image = UIImage(named: "Demarrage"); scene.addSubview(i) }
        mot.frame = CGRect(x: 0, y: h - 128, width: w, height: 34); mot.textAlignment = .center; mot.font = .systemFont(ofSize: 24, weight: .medium); mot.textColor = UIColor(red: 0.79, green: 0.84, blue: 0.89, alpha: 1); mot.text = "Préparation d’AND TV"; addSubview(mot)
        rail.frame = CGRect(x: w / 2 - 210, y: h - 72, width: 420, height: 6); rail.layer.cornerRadius = 3; rail.clipsToBounds = true; rail.backgroundColor = UIColor(white: 1, alpha: 0.2); barre.backgroundColor = UIColor(red: 0.36, green: 0.78, blue: 1, alpha: 1); barre.frame = CGRect(x: 0, y: 0, width: 0, height: 6); rail.addSubview(barre); addSubview(rail)
    }
    required init?(coder: NSCoder) { nil }
    /// quatre secondes de vidéo au moins, comme sur la Sony : le carré est dessiné
    var assez: Bool { guard let j = joueur else { return true }; let t = j.currentTime().seconds; return t.isFinite && t >= 3.8 || -debut.timeIntervalSinceNow > 11 }
    func reprends() { if page == nil { joueur?.play() } }
    /// « 34|Lecture du catalogue » : ce que la page est en train de préparer
    func avance(_ s: String) {
        let ok = s == "ok", p = s.split(separator: "|", maxSplits: 1).map(String.init); guard ok || p.count == 2 else { return }; let v = ok ? 1 : CGFloat(Double(p[0]) ?? 0) / 100; if v > part { part = v; UIView.animate(withDuration: 0.35) { self.barre.frame.size.width = 420 * min(1, v) } }; mot.text = ok ? "C’est prêt" : p[1]
    }
    func ouvre(_ v: UIView, _ f: @escaping () -> Void) {
        guard page == nil else { return }; page = v; apres = f; guard let j = joueur, film.isReadyForDisplay else { v.alpha = 0.01; UIView.animate(withDuration: 0.45, animations: { v.alpha = 1; self.alpha = 0 }) { _ in self.termine() }; return }
        let s = j.currentTime().seconds; j.pause(); carre = Self.taille(s.isFinite ? s : 0); let m = CALayer(); m.backgroundColor = UIColor.black.cgColor; m.cornerCurve = .continuous; v.layer.mask = m; v.alpha = 0.01; v.superview?.insertSubview(v, aboveSubview: self); UIView.animate(withDuration: 0.18) { self.mot.alpha = 0; self.rail.alpha = 0 }
        t0 = CACurrentMediaTime(); let l = CADisplayLink(target: self, selector: #selector(pas)); l.add(to: .main, forMode: .common); lien = l; pas()
    }
    @objc private func pas() {
        guard let v = page else { return }; let f = min(1, (CACurrentMediaTime() - t0) / Self.DUREE); image(v, f); if f >= 1 { termine() }
    }
    /// f va de 0 à 1 ; les mêmes courbes que sur la Sony
    private func image(_ v: UIView, _ f: Double) {
        let k = bounds.width / 1920, p = { (a: Double, b: Double) in max(0, min(1, (f - a) / (b - a))) }, x = p(0.06, 1), d = x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2, cx = 964.5 * k, cy = (564 - 282 * max(0, 1 - carre)) * k, dx = 330 * carre * k, dy = 338 * carre * k, r = 134 * carre * k, W = bounds.width, H = bounds.height
        let plein = max(max(cx, W - cx) / (dx - 0.3 * r), max(cy, H - cy) / (dy - 0.3 * r)), e = CGFloat(pow(Double(plein), d)), w = CGFloat(0.88 + 0.12 * (1 - pow(1 - p(0.1, 1), 3)))
        let autour = { (z: CGFloat) in CGAffineTransform(a: z, b: 0, c: 0, d: z, tx: (1 - z) * (cx - W / 2), ty: (1 - z) * (cy - H / 2)) }
        CATransaction.begin(); CATransaction.setDisableActions(true); scene.transform = autour(e); v.transform = autour(w); v.alpha = max(0.01, CGFloat(p(0.16, 0.46))); let q = e / w; v.layer.mask?.frame = CGRect(x: cx - dx * q, y: cy - dy * q, width: 2 * dx * q, height: 2 * dy * q); v.layer.mask?.cornerRadius = r * q; CATransaction.commit()
    }
    private func termine() {
        lien?.invalidate(); lien = nil; if let o = fin { NotificationCenter.default.removeObserver(o); fin = nil }; joueur?.pause(); joueur = nil; film.player = nil; if let v = page { v.layer.mask = nil; v.transform = .identity; v.alpha = 1; v.superview?.sendSubviewToBack(v) }; page = nil; removeFromSuperview(); let a = apres; apres = nil; a?()
    }
}
