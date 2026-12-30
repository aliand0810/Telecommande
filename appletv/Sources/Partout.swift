import Foundation
import CryptoKit
import CommonCrypto

/// 1.7 : la télécommande sur tous les appareils, à la maison comme dehors. L'Apple TV se relie elle-même à deux relais publics (MQTT, WebSocket sécurisé) :
/// aucun port n'est ouvert sur la box. Tout est chiffré de bout en bout (AES-256-GCM) avec une clé tirée du code affiché sur la télé : le relais ne voit que des octets illisibles.
/// Rien ne part tant que l'accès n'a pas été ouvert depuis la télé ou depuis la télécommande de la maison. Même langage que la télé Sony.
final class Partout {
    static let commun = Partout()
    typealias Reponse = (Int, String, Data)
    var repond: ((String, String, String) async -> Reponse)?
    static let relais: [String] = ProcessInfo.processInfo.environment["ANDTV_RELAIS"].map { $0.components(separatedBy: ",") } ?? ["wss://broker.emqx.io:8084/mqtt", "wss://broker.hivemq.com:8884/mqtt"]
    private static let D = UserDefaults.standard, abc = Array("23456789ABCDEFGHJKLMNPQRSTUVWXYZ"), bloc = 60000, fraicheur = 300_000.0
    private let file = DispatchQueue(label: "partout"); private var liens: [Lien] = [], cle: SymmetricKey?, canal = "", tour = 0, deja: [String: Rep] = [:]
    private(set) var vu = Date.distantPast
    private final class Rep { let t = Date(); var s = 502, y = "", h = "", z = false, b: Data?, fini = false }

    static var code: String { let c = D.string(forKey: "partoutCode") ?? ""; return c.count == 16 ? c : "" }
    static var joli: String { stride(from: 0, to: code.count, by: 4).map { i in String(Array(code)[i..<min(code.count, i + 4)]) }.joined(separator: "-") }
    static func ouvre() -> String { if code.isEmpty { change() }; return code }
    static func change() { D.set(String((0..<16).map { _ in abc[Int.random(in: 0..<32)] }), forKey: "partoutCode"); commun.demarre() }
    static func ferme() { D.removeObject(forKey: "partoutCode"); commun.arrete() }
    var relie: Bool { file.sync { liens.contains { $0.ok } } }

    func demarre() {
        let c = Self.code
        file.async { [self] in
            coupe(); guard !c.isEmpty else { return }; tour += 1; let n = tour
            var o = [UInt8](repeating: 0, count: 48); let sel = Array("andtv-loin-1".utf8), r = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), c, c.utf8.count, sel, sel.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 100_000, &o, 48)
            guard r == kCCSuccess else { return }; cle = SymmetricKey(data: Data(o[0..<32])); canal = "andtv/" + o[32...].map { String(format: "%02x", $0) }.joined()
            for u in Self.relais { relie(u, n, 0) }
        }
    }
    func arrete() { file.async { self.coupe() } }
    private func coupe() { tour += 1; liens.forEach { $0.ferme() }; liens = []; cle = nil }
    private func relie(_ u: String, _ n: Int, _ rate: Int) {
        guard n == tour, let l = Lien(u, canal + "/q", file) else { return }; liens.append(l)
        l.recu = { [weak self, weak l] d in guard let s = self, let l, n == s.tour else { return }; s.demande(d, l) }
        l.fini = { [weak self, weak l] in guard let s = self, let l else { return }; let bon = l.ok; l.ok = false; s.liens.removeAll { $0 === l }; guard n == s.tour else { return }
            let k = bon ? 0 : rate + 1; s.file.asyncAfter(deadline: .now() + min(30, 1.5 * Double(k + 1))) { [weak s] in s?.relie(u, n, k) } }
        l.va()
    }

    private func ouvre(_ d: Data) -> Data? { guard d.count > 28, let cle, let b = try? AES.GCM.SealedBox(combined: d) else { return nil }; return try? AES.GCM.open(b, using: cle, authenticating: Data("q".utf8)) }
    private func scelle(_ d: Data) -> Data? { guard let cle else { return nil }; return try? AES.GCM.seal(d, using: cle, authenticating: Data("r".utf8)).combined }
    private func tete(_ o: [String: Any]) -> Data { ((try? JSONSerialization.data(withJSONObject: o)) ?? Data()) + Data([10]) }

    /// une demande du téléphone. La même arrive par deux relais, ou une seconde fois après une perte : elle n'est exécutée qu'une fois
    private func demande(_ d: Data, _ l: Lien) {
        guard let x = ouvre(d), let q = (try? JSONSerialization.jsonObject(with: x)) as? [String: Any], let id = q["i"] as? String, let c = q["c"] as? String, Self.nom(id), Self.nom(c), let t = (q["t"] as? NSNumber)?.doubleValue else { return }
        let ca = canal + "/r/" + c, m = Date().timeIntervalSince1970 * 1000; vu = Date()
        if abs(m - t) > Self.fraicheur { if let y = scelle(tete(["i": id, "n": 0, "k": 1, "s": 498, "t": Int64(m)])) { l.publie(ca, y) }; return }
        for (k, r) in deja where r.t.timeIntervalSinceNow < -660 { deja[k] = nil }; if deja.count > 14 { for r in deja.values.sorted(by: { $0.t > $1.t }).dropFirst(12) where r.fini { r.b = nil } }
        if let r = deja[id] { if r.fini { rend(id, r, ca, l, q["n"] as? [Int]) }; return }
        let r = Rep(), u = q["u"] as? String ?? "", b = q["b"] as? String ?? "", h = q["h"] as? String ?? "", me = q["m"] as? String ?? "GET", n = tour; deja[id] = r
        guard Self.permis(u), let repond else { r.s = 403; r.b = Data(); r.fini = true; return rend(id, r, ca, l, nil) }
        Task.detached { [weak self, weak l] in
            let z = await repond(me, u, b); let p = Self.prepare(z, h)
            self?.file.async { [weak self] in guard let s = self, n == s.tour else { return }; (r.s, r.y, r.h, r.z, r.b) = p; r.fini = true
                guard let v = l.flatMap({ $0.ok ? $0 : nil }) ?? s.liens.first(where: { $0.ok }) else { return }; s.rend(id, r, ca, v, nil) }
        }
    }
    private static func nom(_ s: String) -> Bool { (8...24).contains(s.count) && s.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) } }
    static func permis(_ u: String) -> Bool { u.count < 6000 && u.range(of: "^/api/[a-z]+(\\?.*)?$", options: .regularExpression) != nil && u.range(of: "^/api/(tel|loin|lie|adbpair|psk|ici|touche)\\b", options: .regularExpression) == nil }
    /// empreinte (le téléphone garde les grandes listes : si rien n'a changé, rien ne repart) puis compression
    private static func prepare(_ z: Reponse, _ h: String) -> (Int, String, String, Bool, Data?) {
        let c = z.2.withUnsafeBytes { p in crc32(0, p.bindMemory(to: UInt8.self).baseAddress, uInt(z.2.count)) }, e = String(c, radix: 16) + ".\(z.2.count)"
        if !z.2.isEmpty, e == h { return (304, z.1, e, false, Data()) }
        guard z.2.count > 500, let k = try? (z.2 as NSData).compressed(using: .zlib) as Data else { return (z.0, z.1, e, false, z.2) }
        var g = Data([31, 139, 8, 0, 0, 0, 0, 0, 0, 3]) + k; for v in [UInt32(truncatingIfNeeded: c), UInt32(truncatingIfNeeded: z.2.count)] { withUnsafeBytes(of: v.littleEndian) { g.append(contentsOf: $0) } }
        return (z.0, z.1, e, true, g)
    }
    private func rend(_ id: String, _ r: Rep, _ ca: String, _ l: Lien, _ veut: [Int]?) {
        guard let b = r.b else { return }; let k = max(1, (b.count + Self.bloc - 1) / Self.bloc)
        for j in 0..<k where veut?.contains(j) ?? true { let d = b.startIndex + j * Self.bloc, f = min(b.endIndex, d + Self.bloc); if let y = scelle(tete(["i": id, "n": j, "k": k, "s": r.s, "y": r.y, "h": r.h, "z": r.z ? 1 : 0]) + b[d..<f]) { l.publie(ca, y) } }
    }

    /* ---------- MQTT 3.1.1 dans une connexion Web sécurisée, juste ce qu'il faut ---------- */
    private final class Lien {
        var ok = false, recu: ((Data) -> Void)?, fini: (() -> Void)?
        private let w: URLSessionWebSocketTask, s: URLSession, sujet: String, file: DispatchQueue; private var t = Data(), der = Date(), mort = false, tic: DispatchSourceTimer?
        init?(_ u: String, _ sujet: String, _ file: DispatchQueue) { guard let x = URL(string: u) else { return nil }; let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 60; s = URLSession(configuration: c); w = s.webSocketTask(with: x, protocols: ["mqtt"]); w.maximumMessageSize = 4 << 20; self.sujet = sujet; self.file = file }
        func va() {
            w.resume(); lis(); envoie(0x10, Self.txt("MQTT") + Data([4, 2, 0, 60]) + Self.txt("atv" + (0..<18).map { _ in String("abcdefghijklmnopqrstuvwxyz".randomElement()!) }.joined()))
            let q = DispatchSource.makeTimerSource(queue: file); q.schedule(deadline: .now() + 5, repeating: 5); var n = 0
            q.setEventHandler { [weak self] in guard let s = self else { return }; n += 1; let a = -s.der.timeIntervalSinceNow; if a > (s.ok ? 32 : 12) { return s.tombe() }; if s.ok, a > 9 || n % 4 == 0 { s.envoie(0xc0, Data()) } }
            q.resume(); tic = q
        }
        private static func txt(_ x: String) -> Data { let d = Data(x.utf8); return Data([UInt8(d.count >> 8), UInt8(d.count & 255)]) + d }
        private func envoie(_ type: UInt8, _ x: Data) { var h = Data([type]), l = x.count; repeat { let b = UInt8(l & 127); l >>= 7; h.append(l > 0 ? b | 128 : b) } while l > 0; w.send(.data(h + x)) { [weak self] e in if e != nil { self?.file.async { [weak self] in self?.tombe() } } } }
        func publie(_ sujet: String, _ x: Data) { envoie(0x30, Self.txt(sujet) + x) }
        private func lis() { w.receive { [weak self] r in guard let s = self else { return }; s.file.async { [weak self] in guard let s = self, !s.mort else { return }; guard case .success(let m) = r else { return s.tombe() }; if case .data(let d) = m { s.t.append(d); s.der = Date(); s.lit() }; s.lis() } } }
        private func lit() {
            while t.count >= 2 { let B = [UInt8](t.prefix(5)); var l = 0, d = 0, p = 1; while true { guard p < B.count else { return }; let x = Int(B[p]); p += 1; l |= (x & 127) << d; d += 7; if x & 128 == 0 { break }; if d > 21 { return tombe() } }
                guard l < 1 << 20 else { return tombe() }; guard t.count >= p + l else { return }; let c = Data(t.dropFirst(p).prefix(l)); t = Data(t.dropFirst(p + l))
                switch B[0] >> 4 { case 2: if l < 2 || c[1] != 0 { return tombe() }; envoie(0x82, Data([0, 1]) + Self.txt(sujet) + Data([0])); case 9: ok = true
                case 3: guard l > 2 else { break }; var a = Int(c[0]) << 8 + Int(c[1]) + 2; if B[0] & 6 != 0 { a += 2 }; if l > a { recu?(Data(c.dropFirst(a))) }; default: break } }
        }
        private func tombe() { guard !mort else { return }; fin(); fini?() }
        private func fin() { mort = true; tic?.cancel(); tic = nil; w.cancel(with: .goingAway, reason: nil); s.invalidateAndCancel() }
        func ferme() { ok = false; fini = nil; recu = nil; if !mort { fin() } }
    }
}
