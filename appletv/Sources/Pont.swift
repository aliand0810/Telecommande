import UIKit
import ImageIO
import Security

struct Refus: Error { let m: String; init(_ m: String) { self.m = m } }

/// Ce que la page demande au natif : réseau sans restriction d'origine, guide TV, images, fichiers gardés.
enum Pont {
    static let agent = "Mozilla/5.0 (Linux; Android 9; BRAVIA) OndaTV/1.0"
    static let dossier: URL = {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("andtv")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }()
    static let session: URLSession = {
        let c = URLSessionConfiguration.default; c.timeoutIntervalForRequest = 30; c.timeoutIntervalForResource = 240; c.httpMaximumConnectionsPerHost = 6
        c.requestCachePolicy = .reloadIgnoringLocalCacheData; c.httpAdditionalHeaders = ["User-Agent": agent]; return URLSession(configuration: c)
    }()
    static let images: URLSession = {
        let c = URLSessionConfiguration.default; c.urlCache = URLCache(memoryCapacity: 20 << 20, diskCapacity: 150 << 20); c.timeoutIntervalForRequest = 15; return URLSession(configuration: c)
    }()

    static func sert(_ u: URL, _ rep: @escaping ToileReponse) {
        Task.detached(priority: .userInitiated) {
            do {
                if u.path.hasPrefix("/__") {
                    let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    let v = { (k: String) in q.first { $0.name == k }?.value ?? "" }
                    rep(200, "text/plain; charset=utf-8", try await demande(String(u.path.dropFirst(3)), v))
                } else { let (d, t) = try await fichier(u); rep(200, t, d) }
            } catch let e as Refus { rep(599, "text/plain; charset=utf-8", Data(e.m.utf8)) }
            catch { rep(599, "text/plain; charset=utf-8", Data(error.localizedDescription.utf8)) }
        }
    }

    private static func demande(_ n: String, _ v: (String) -> String) async throws -> Data {
        switch n {
        case "net": return try await charge(v("u"))
        case "epg": return try json(try await Programmes.commun.epg(v("s")))
        case "chaines": return try json(try await Programmes.commun.chaines(v("u")))
        case "gi": return try await Programmes.commun.guide(v("q"), ids: liste(v("ids")))
        case "sonde": return try json(await sonde(v("u"), 0))
        case "teinte": return Data(try await Couleur.teinte(v("u")).utf8)
        case "tons": var o: [String: String] = [:]; for x in liste(v("l")) { o[x] = (try? await Couleur.ton(x)) ?? "l" }; return try json(o)
        default: throw Refus("demande inconnue")
        }
    }
    static func liste(_ s: String) -> [String] { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String] ?? [] }
    static func json(_ o: Any) throws -> Data { try JSONSerialization.data(withJSONObject: o) }

    static func adresse(_ s: String) -> URL? { URL(string: s) ?? URL(string: s.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? "") }
    static func charge(_ s: String) async throws -> Data {
        guard let u = adresse(s), let p = u.scheme, p == "http" || p == "https" else { throw Refus("adresse incorrecte") }
        var q = URLRequest(url: u); if s.contains("wikidata.org") { q.setValue("ANDTV/7.0 (lecteur IPTV personnel)", forHTTPHeaderField: "User-Agent") }
        let (d, r) = try await session.data(for: q); let c = (r as? HTTPURLResponse)?.statusCode ?? 0
        if c >= 400 { throw Refus("HTTP \(c)") }; return d
    }

    /// fichiers de la page : ceux de l'application, sinon ceux du site
    private static func fichier(_ u: URL) async throws -> (Data, String) {
        let c = u.path == "/" || u.path.isEmpty ? "/index.html" : u.path
        guard !c.contains("..") else { throw Refus("refusé") }
        let t = ["html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8", "css": "text/css; charset=utf-8", "json": "application/json; charset=utf-8", "png": "image/png", "jpg": "image/jpeg", "svg": "image/svg+xml", "woff2": "font/woff2", "mp3": "audio/mpeg", "mp4": "video/mp4", "webp": "image/webp"][(c as NSString).pathExtension.lowercased()] ?? "application/octet-stream"
        if c == "/index.html", let d = Interface.page() { return (d, t) }
        if let d = try? Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Page" + c), options: .mappedIfSafe) { return (d, t) }
        let (d, r) = try await images.data(from: URL(string: "https://aliand0810.github.io/Telecommande/essai")!.appendingPathComponent(c))
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw Refus("absent") }; return (d, t)
    }

    /// une chaîne répond-elle vraiment ? même contrôle que sur la Sony
    private static func sonde(_ s: String, _ n: Int) async -> [String: Any] {
        guard let u = adresse(s) else { return ["ok": false, "why": "adresse incorrecte"] }
        var q = URLRequest(url: u); q.timeoutInterval = 7
        do {
            let (o, r) = try await session.bytes(for: q); let c = (r as? HTTPURLResponse)?.statusCode ?? 0
            if c >= 400 { return ["ok": false, "why": "erreur HTTP \(c)"] }
            var d = Data(); let fin = Date().addingTimeInterval(6); for try await b in o { d.append(b); if d.count >= 65536 || Date() > fin { break } }
            o.task.cancel()
            if d.starts(with: Data("#EXTM3U".utf8)) {
                let t = String(decoding: d, as: UTF8.self)
                guard let l = t.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }).first(where: { !$0.isEmpty && !$0.hasPrefix("#") }) else { return ["ok": false, "why": "liste vide"] }
                return n < 2 ? await sonde(URL(string: l, relativeTo: r.url ?? u)?.absoluteString ?? l, n + 1) : ["ok": true]
            }
            let b = [UInt8](d.prefix(12)); if d.count >= 2048 || b.first == 0x47 || b.count >= 8 && b[4...7].elementsEqual([0x66, 0x74, 0x79, 0x70]) { return ["ok": true] }
            return ["ok": false, "why": "pas de vidéo"]
        } catch { return ["ok": false, "why": (error as? URLError)?.code == .timedOut ? "délai dépassé" : "pas de réponse"] }
    }

    /* ---- fichiers gardés ---- */
    static func cache(_ k: String) -> URL { dossier.appendingPathComponent("cat_" + k.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") } + ".json") }
    static func caches() -> [String: Double] {
        var o: [String: Double] = [:]
        for f in (try? FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where f.lastPathComponent.hasPrefix("cat_") {
            o[String(f.deletingPathExtension().lastPathComponent.dropFirst(4))] = ((try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0) * 1000
        }
        return o
    }
    static func place() -> String {
        var n = 0; for f in (try? FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: [.fileSizeKey])) ?? [] { n += (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        return "{\"cache\":\(images.configuration.urlCache?.currentDiskUsage ?? 0),\"files\":\(n)}"
    }
    static func vide(tout: Bool) {
        images.configuration.urlCache?.removeAllCachedResponses()
        for f in (try? FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)) ?? [] where !f.lastPathComponent.hasPrefix("ui-") && (tout || !f.lastPathComponent.hasPrefix("cat_")) { try? FileManager.default.removeItem(at: f) }
    }

    /// signature des mises à jour de l'interface (clé RSA publique au format SPKI)
    static func verifie(_ cle: String, _ sig: String, _ txt: String) -> Bool {
        guard let k = Data(base64Encoded: cle), let s = Data(base64Encoded: sig), let t = Data(base64Encoded: txt), k.count > 24 else { return false }
        for d in [k.dropFirst(24), k[...]] {
            if let c = SecKeyCreateWithData(Data(d) as CFData, [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic] as CFDictionary, nil) { return SecKeyVerifySignature(c, .rsaSignatureMessagePKCS1v15SHA256, t as CFData, s as CFData, nil) }
        }
        return false
    }
}

/// Le guide TV : téléchargé une fois toutes les six heures, lu au fur et à mesure. Chaque lecture se fait à part : les petites demandes n'attendent pas derrière.
actor Programmes {
    static let commun = Programmes()
    typealias Prog = [String: Any]
    private static let H = 3600000.0
    private static let sources = ["https://xmltvfr.fr/xmltv/xmltv_fr.xml.gz", "https://xmltvfr.fr/xmltv/xmltv_tnt.xml.gz"]
    private var taches: [String: (Date, Task<Any, Error>)] = [:], vus: Set<String> = []
    private static var now: Double { Date().timeIntervalSince1970 * 1000 }

    /// garde un résultat h heures ; une seule lecture à la fois pour la même demande ; un échec n'est pas gardé
    private func une(_ k: String, _ h: Double, _ f: @escaping () async throws -> Any) async throws -> Any {
        if let t = taches[k], -t.0.timeIntervalSinceNow < h * 3600 { return try await t.1.value }
        let t = Task<Any, Error>.detached(priority: .utility) { try await f() }; taches[k] = (Date(), t)
        do { return try await t.value } catch { taches[k] = (Date().addingTimeInterval(60 - h * 3600), t); throw error }
    }
    private func fichier(_ s: String) async throws -> String {
        try await une("f|" + s, 5.9) {
            var h: UInt64 = 14695981039346656037; for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
            let f = Pont.dossier.appendingPathComponent("epg_\(String(h, radix: 16)).xml"), a = (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if -a.timeIntervalSinceNow < 21600 { return f.path }
            guard let u = Pont.adresse(s) else { throw Refus("adresse incorrecte") }
            let (d, r) = try await Pont.session.download(from: u); let c = (r as? HTTPURLResponse)?.statusCode ?? 0
            if c >= 400 { throw Refus("HTTP \(c)") }
            try? FileManager.default.removeItem(at: f); try FileManager.default.moveItem(at: d, to: f); return f.path
        } as! String
    }
    func chaines(_ u: String) async throws -> Any { let f = try await fichier(u); return try await une("c|" + u, 1) { Guide.chaines(f) } }

    func epg(_ s: String) async throws -> Any {
        if s.hasPrefix("x|") {
            let p = s.dropFirst(2).components(separatedBy: "|"); let L = (try? await Self.court(p[0])) ?? []
            return !L.isEmpty || p.count < 3 || p[1].isEmpty || p[2].isEmpty ? L : try await xml(p[1], p[2])
        }
        guard s.hasPrefix("xml|"), let i = s.lastIndex(of: "|"), i > s.index(s.startIndex, offsetBy: 3) else { return [Any]() }
        return try await xml(String(s[s.index(s.startIndex, offsetBy: 4)..<i]), String(s[s.index(after: i)...]))
    }
    private static func court(_ u: String) async throws -> [Prog] {
        let o = try JSONSerialization.jsonObject(with: try await Pont.charge(u)) as? Prog, n = now
        let nb = { (x: Any?) -> Double in (x as? NSNumber)?.doubleValue ?? Double(x as? String ?? "") ?? 0 }, t = { (x: Any?) -> String in let s = x as? String ?? ""; return Data(base64Encoded: s).flatMap { String(data: $0, encoding: .utf8) } ?? s }
        return (o?["epg_listings"] as? [Prog] ?? []).compactMap { x in let e = nb(x["stop_timestamp"]) * 1000; return e > 0 && e < n ? nil : ["s": nb(x["start_timestamp"]) * 1000, "e": e, "t": t(x["title"]), "d": t(x["description"])] }
    }
    private func xml(_ u: String, _ id: String) async throws -> [Prog] {
        let f = try await fichier(u), r = try await une("x|" + u, 1) { Self.lis(f, nil, true, -1, 14, 300, false) } as? [String: [Prog]] ?? [:], n = Self.now
        return Array((r[id.lowercased()] ?? []).filter { ($0["e"] as? Double ?? 0) > n }.sorted { ($0["s"] as? Double ?? 0) < ($1["s"] as? Double ?? 0) }.prefix(16))
    }
    private static func lis(_ f: String, _ ids: Set<String>?, _ bas: Bool, _ de: Double, _ a: Double, _ texte: Int32, _ image: Bool) -> [String: [Prog]] {
        let n = now, t = Date(), r = Guide.programmes(f, ids: ids, bas: bas, de: n + de * H, a: n + a * H, texte: texte, image: image) as? [String: [Prog]] ?? [:]
        NSLog("ANDTV guide : %d chaînes en %.1f s", r.count, -t.timeIntervalSinceNow); return r
    }

    /// guide France : images des programmes, programmes passés pour le replay, affiches de sport
    func guide(_ q: String, ids: [String]) async throws -> Data {
        var x: Error = Refus("guide indisponible")
        for s in Self.sources { do {
            let f = try await fichier(s); var p: [String: [Prog]] = [:]
            switch q {
            case "ch": return try Pont.json(try await une("gc|" + s, 6) { Guide.chaines(f).compactMap { ($0 as? [String: String]).map { [$0["id"] ?? "", $0["n"] ?? "", $0["icon"] ?? ""] } } })
            case "sport": return try Pont.json(["at": Self.now, "#sport": try await une("gs|" + s, 14) { Guide.affiches(f, maintenant: Self.now) }] as Prog)
            case "prog": p = try await une("gp|" + s, 6) { Self.lis(f, nil, false, -1, 12, 220, true) } as? [String: [Prog]] ?? [:]
            default:
                if !Set(ids).isSubset(of: vus) { vus.formUnion(ids); taches["gv|" + s] = nil }; let S = vus
                p = try await une("gv|" + s, 6) { Self.lis(f, S, false, -96, 6, 320, true) } as? [String: [Prog]] ?? [:]
            }
            var o: Prog = [:]; for i in ids { o[i] = p[i] ?? [] }; return try Pont.json(o)
        } catch { x = error } }
        throw x
    }
}

/// Mises à jour de l'interface : la même version signée que la télé Sony, prise en compte au démarrage suivant.
enum Interface {
    private static let cle = "MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAubLxgyBnoSOfiO/T8CquYWw3KR+liQTwEsb4Cq2MJ+IGet22IZDCbBa9qzKqVZV53km6NV/epuGoyljDMq+9oQCPf/BAr8tXZzCSPZpA23U8sDThf8A43+u4e9hbikiliiGha+SZRPkQ2ZOKp5RxwIt975h5dPLOOwp+RtIO2ggehGv8wgwpXULXwkw80wC5mUWxLHm0fUnIecbK33PbJuE/5yGOfQpsrAdfUADUh9nDBkI8/SpQgTdtHszIORTq8pSglJW6ddw3+dUaXon0xqqt18Rokh1letZ/sUlBkPLpS1SpuBBzuqEpzU8g90sbELL6C3bxbPKlqvENiWO7PL9Ngqrv2IzE9X2zn7hUGZ/gb7Z1L9dZVloEtfz/mZwChuA95mtmCjG4qvHXw0OHSNfikPjJyWuoklVkOdxSgLNLcXn8mmpNN/FRlkaf27kRCyBNNgFi7u88Bn3swm6lF6lIgb0qH9iNP+9YgSkZX66oCfKEmyrNAMm0kYWq9BQxAgMBAAE="
    private static let base = "https://aliand0810.github.io/Telecommande/andtv/", D = UserDefaults.standard
    static let livree: Int = Int((try? String(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Page/version.txt"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
    private static func garde(_ n: Int) -> URL { Pont.dossier.appendingPathComponent("ui-\(n).html") }
    /// numéro de la page à montrer
    static var active: Int { let n = D.integer(forKey: "uiN"); return n > livree && FileManager.default.fileExists(atPath: garde(n).path) ? n : livree }
    static var enCours = 0
    static func page() -> Data? { let n = active; if n > livree, let d = try? Data(contentsOf: garde(n)) { return d }; return try? Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Page/index.html")) }
    /// deux démarrages ratés : retour à la page livrée avec l'application
    static func commence() { enCours = active; let a = D.integer(forKey: "atvN") > livreeAtv; guard enCours > livree || a else { return }; let e = D.integer(forKey: "uiEssai"); if e >= 2 { if a { D.set(D.integer(forKey: "atvN"), forKey: "atvMauvaise"); D.removeObject(forKey: "atvN") }; if enCours > livree { D.set(enCours, forKey: "uiMauvaise") }; D.removeObject(forKey: "uiN"); D.removeObject(forKey: "uiEssai"); enCours = livree } else { D.set(e + 1, forKey: "uiEssai") } }
    /* le script propre à l'Apple TV et la page du téléphone arrivent aussi de GitHub, signés */
    static let livreeAtv: Int = Int((try? String(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Page/atv.txt"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
    private static var gardeAtv: URL { Pont.dossier.appendingPathComponent("atv.json") }
    private static func atv() -> [String: Any]? { guard D.integer(forKey: "atvN") > livreeAtv, let d = try? Data(contentsOf: gardeAtv), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], o["n"] as? Int == D.integer(forKey: "atvN") else { return nil }; return o }
    static func script() -> String? { if let j = atv()?["js"] as? String { return j }; return Bundle.main.url(forResource: "tvos", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) } }
    static func telephone() -> Data { if let t = atv()?["tel"] as? String { return Data(t.utf8) }; return (try? Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Page/tel.html"))) ?? Data() }
    static var nom: String { let n = active; return "\(n / 100).\(n / 10 % 10)" }
    /// version de l'application annoncée sur GitHub, si elle est plus récente
    private(set) static var appli: String?
    private static func chercheAtv() async -> String? {
        guard let d = try? await Pont.charge(base + "atv.json?t=\(Int(Date().timeIntervalSince1970))"), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        let moi = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0; appli = (o["appB"] as? Int ?? 0) > moi ? o["app"] as? String : nil
        guard let n = o["n"] as? Int, let f = o["file"] as? String, let s = o["sig"] as? String, o["min"] as? Int ?? 0 <= moi, n > max(livreeAtv, D.integer(forKey: "atvN")), n != D.integer(forKey: "atvMauvaise"), f.range(of: "^atv-\\d+\\.json$", options: .regularExpression) != nil,
              let p = try? await Pont.charge(base + f), Pont.verifie(cle, s, p.base64EncodedString()), let j = (try? JSONSerialization.jsonObject(with: p)) as? [String: Any], j["n"] as? Int == n, (j["js"] as? String ?? "").count > 20_000 else { return nil }
        do { try p.write(to: gardeAtv, options: .atomic) } catch { return nil }; D.set(n, forKey: "atvN"); return o["name"] as? String ?? "\(n)"
    }
    static func bonne() { D.removeObject(forKey: "uiEssai") }
    /// rend le nom de la version si elle vient d'être téléchargée
    static func cherche() async -> String? { let a = await chercheAtv(), b = await cherchePage(); return b ?? a }
    private static func cherchePage() async -> String? {
        guard let d = try? await Pont.charge(base + "ui.json?t=\(Int(Date().timeIntervalSince1970))"), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let n = o["n"] as? Int, let f = o["file"] as? String, let s = o["sig"] as? String,
              f.range(of: "^ui-\\d+\\.json$", options: .regularExpression) != nil, n > active, n != D.integer(forKey: "uiMauvaise"), let p = try? await Pont.charge(base + f),
              Pont.verifie(cle, s, p.base64EncodedString()), let j = (try? JSONSerialization.jsonObject(with: p)) as? [String: Any], j["n"] as? Int == n, let h = j["h"] as? String, h.count > 100_000 else { return nil }
        let a = D.integer(forKey: "uiN"); do { try Data(h.utf8).write(to: garde(n), options: .atomic) } catch { return nil }
        D.set(n, forKey: "uiN"); if a > 0, a != n { try? FileManager.default.removeItem(at: garde(a)) }; NSLog("ANDTV interface %d prête", n); return j["name"] as? String ?? "\(n)"
    }
}

enum Couleur {
    private static func pixels(_ s: String, _ c: Int) async throws -> [UInt8] {
        guard let u = Pont.adresse(s) else { throw Refus("adresse incorrecte") }
        let (d, _) = try await Pont.images.data(from: u)
        guard let i = CGImageSourceCreateWithData(d as CFData, nil), let m = CGImageSourceCreateThumbnailAtIndex(i, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: c] as CFDictionary) else { throw Refus("image illisible") }
        var p = [UInt8](repeating: 0, count: m.width * m.height * 4)
        guard let x = CGContext(data: &p, width: m.width, height: m.height, bitsPerComponent: 8, bytesPerRow: m.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw Refus("image illisible") }
        x.draw(m, in: CGRect(x: 0, y: 0, width: m.width, height: m.height)); return p
    }
    /// la couleur vive qui domine l'image
    static func teinte(_ s: String) async throws -> String {
        let p = try await pixels(s, 32); var r = 0.0, g = 0.0, b = 0.0, n = 0.0
        for i in stride(from: 0, to: p.count, by: 4) where p[i + 3] > 120 { let a = Double(p[i]), c = Double(p[i + 1]), d = Double(p[i + 2]), h = max(a, c, d), v = h - min(a, c, d), w = 1 + v * v / 200 * (h > 40 ? 1 : 0.1); r += a * w; g += c * w; b += d * w; n += w }
        return n == 0 ? "" : String(format: "#%02x%02x%02x", Int(r / n), Int(g / n), Int(b / n))
    }
    /// logo plein (f), foncé (d) ou clair (l)
    static func ton(_ s: String) async throws -> String {
        let p = try await pixels(s, 64); var j = 0, f = 0
        for i in stride(from: 0, to: p.count, by: 4) where p[i + 3] >= 110 { j += 1; let a = Double(p[i + 3]) / 255; if (Double(p[i]) * 3 + Double(p[i + 1]) * 6 + Double(p[i + 2])) / a < 700 { f += 1 } }
        return j == 0 ? "l" : j * 100 > p.count / 4 * 93 ? "f" : f * 100 > j * 55 ? "d" : "l"
    }
}
