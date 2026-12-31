import Foundation
#if canImport(Glibc)
import Glibc
#endif

/// La télécommande du téléphone : une page servie sur le Wi-Fi de la maison, http://adresse-de-l'Apple-TV:8899.
/// Rien n'est accepté sans la clé donnée par le QR code (ou par le code à 6 chiffres affiché à l'écran).
final class Telephone {
    static let commun = Telephone(); static let port: UInt16 = 8899
    typealias Reponse = (Int, String, Data)
    /// action, paramètres → réponse JSON
    var agit: ((String, [String: Any]) async -> Data)?
    var page: () -> Data = { Data() }, icone: () -> Data = { Data() }
    private let v = NSLock(); private var prise: Int32 = -1, _code = "", essais = 0, bloque = Date.distantPast, _vu = Date.distantPast
    private static let D = UserDefaults.standard
    /// clé de ce foyer, gardée d'un démarrage à l'autre
    static var cle: String { if let c = D.string(forKey: "telCle"), c.count == 32 { return c }; return neuve() }
    @discardableResult static func neuve() -> String { let c = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined(); D.set(c, forKey: "telCle"); return c }
    private func lu<T>(_ f: () -> T) -> T { v.lock(); defer { v.unlock() }; return f() }
    /// le code n'est valable que pendant qu'il est affiché
    func code(_ montre: Bool) -> String { lu { _code = montre ? String(format: "%06d", Int.random(in: 0...999_999)) : ""; essais = 0; return _code } }
    var vu: Date { lu { _vu } }

    /// adresse encore prise par la session précédente : on réessaie au lieu de rester muet
    private var rate = 0, veut = false
    func demarre() {
        coupe(); veut = true
        #if canImport(Glibc)
        let s = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        let s = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        guard s >= 0 else { return }; var un: Int32 = 1; setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &un, 4)
        var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_port = Self.port.bigEndian; a.sin_addr.s_addr = 0; let n = socklen_t(MemoryLayout<sockaddr_in>.size)
        let ok = withUnsafePointer(to: &a) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, n) == 0 && listen(s, 24) == 0 } }; guard ok else { close(s); rate += 1; if rate < 20 { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in guard let m = self, m.veut, m.lu({ m.prise < 0 }) else { return }; m.demarre() } }; return }; rate = 0
        lu { prise = s }
        Thread.detachNewThread { [weak self] in while true { let c = accept(s, nil, nil); if c < 0 { if errno == EINTR || errno == ECONNABORTED { continue }; return }; guard let m = self, m.lu({ m.prise == s }) else { close(c); return }; Thread.detachNewThread { m.sert(c) } } }
    }
    func arrete() { veut = false; rate = 0; coupe() }
    /// toutes les 8 secondes, l'application frappe à sa propre porte : si personne n'ouvre alors qu'elle devrait répondre, le service repart
    func veille() {
        guard veut, rate == 0 || rate >= 20 else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            #if canImport(Glibc)
            let s = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
            #else
            let s = socket(AF_INET, SOCK_STREAM, 0)
            #endif
            guard s >= 0 else { return }; defer { close(s) }; var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_port = Self.port.bigEndian; a.sin_addr.s_addr = inet_addr("127.0.0.1"); let n = socklen_t(MemoryLayout<sockaddr_in>.size)
            let r = withUnsafePointer(to: &a) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(s, $0, n) } }; guard r != 0, errno == ECONNREFUSED else { return }
            DispatchQueue.main.async { [weak self] in guard let m = self, m.veut else { return }; NSLog("ANDTV télécommande locale relancée"); m.rate = 0; m.demarre() }
        }
    }
    private func coupe() { let s: Int32 = lu { let p = prise; prise = -1; return p }; if s >= 0 { shutdown(s, Int32(SHUT_RDWR)); close(s) } }

    private func envoie(_ c: Int32, _ r: Reponse) -> Bool {
        let t = [200: "OK", 403: "Forbidden", 404: "Not Found", 429: "Too Many Requests"][r.0] ?? "Error"; var d = Data("HTTP/1.1 \(r.0) \(t)\r\nContent-Type: \(r.1)\r\nContent-Length: \(r.2.count)\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\n\r\n".utf8); d.append(r.2)
        return d.withUnsafeBytes { p in var o = 0; while o < d.count {
            #if canImport(Glibc)
            let n = send(c, p.baseAddress! + o, d.count - o, Int32(MSG_NOSIGNAL))
            #else
            let n = send(c, p.baseAddress! + o, d.count - o, 0)
            #endif
            if n <= 0 { return false }; o += n }; return true }
    }
    private func sert(_ c: Int32) {
        defer { close(c) }; var t = Data(), b = [UInt8](repeating: 0, count: 8192), d = timeval(tv_sec: 40, tv_usec: 0); setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &d, socklen_t(MemoryLayout<timeval>.size))
        #if !canImport(Glibc)
        var un: Int32 = 1; setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &un, 4); setsockopt(c, Int32(IPPROTO_TCP), TCP_NODELAY, &un, 4)
        #endif
        let vide = Data("\r\n\r\n".utf8)
        while true {
            while t.range(of: vide) == nil { let n = recv(c, &b, b.count, 0); if n <= 0 || t.count > 16384 { return }; t.append(contentsOf: b[0..<n]) }
            let f = t.range(of: vide)!, L = String(decoding: t[t.startIndex..<f.lowerBound], as: UTF8.self).components(separatedBy: "\r\n"); t = Data(t[f.upperBound...])
            var H: [String: String] = [:]; for l in L.dropFirst() { if let i = l.firstIndex(of: ":") { H[l[..<i].lowercased()] = l[l.index(after: i)...].trimmingCharacters(in: .whitespaces) } }
            let long = Int(H["content-length"] ?? "0") ?? 0; guard long >= 0, long <= 65536 else { return }
            while t.count < long { let n = recv(c, &b, b.count, 0); if n <= 0 { return }; t.append(contentsOf: b[0..<n]) }
            let corps = Data(t.prefix(long)); t = Data(t.dropFirst(long)); let w = L[0].split(separator: " "); guard w.count > 1 else { return }
            if !envoie(c, repond(String(w[0]), String(w[1]).components(separatedBy: "?")[0], H, corps)) { return }
        }
    }
    private static let js = "application/json; charset=utf-8"
    private func dit(_ c: Int, _ o: [String: Any]) -> Reponse { (c, Self.js, (try? JSONSerialization.data(withJSONObject: o)) ?? Data()) }
    private func repond(_ m: String, _ u: String, _ H: [String: String], _ corps: Data) -> Reponse {
        if m == "GET" { switch u { case "/": return (200, "text/html; charset=utf-8", page()); case "/icone.png", "/apple-touch-icon.png", "/favicon.ico": return (200, "image/png", icone()); default: return (404, "text/plain", Data()) } }
        guard m == "POST", let o = (try? JSONSerialization.jsonObject(with: corps)) as? [String: Any] else { return dit(404, ["err": "demande inconnue"]) }
        if u == "/api/lie" {
            let r: Int = lu { if bloque > Date() { return 429 }; if _code.isEmpty { return 404 }; if o["code"] as? String == _code { essais = 0; return 200 }; essais += 1; if essais >= 5 { bloque = Date().addingTimeInterval(60); essais = 0 }; return 403 }
            return r == 200 ? dit(200, ["cle": Self.cle]) : dit(r, ["err": r == 429 ? "Trop d'essais, attends une minute" : r == 404 ? "Affiche d'abord le code sur la télé" : "Code incorrect"])
        }
        guard u == "/api", H["x-cle"] == Self.cle else { return dit(403, ["err": "cle"]) }; lu { _vu = Date() }
        guard let f = o["f"] as? String, let agit else { return dit(404, ["err": "demande inconnue"]) }
        let s = DispatchSemaphore(value: 0); var r = Data(); let a = o["a"] as? [String: Any] ?? [:]
        Task.detached { r = await agit(f, a); s.signal() }; if s.wait(timeout: .now() + 25) == .timedOut { return dit(504, ["err": "La télé met trop de temps à répondre"]) }
        return (200, Self.js, r)
    }
}
