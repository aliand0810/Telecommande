import Foundation

/// Retrouve AND TV sur la télé Sony de la maison et lit son catalogue actif et ses favoris.
enum Sony {
    static func ici() -> String? {
        var p: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&p) == 0 else { return nil }; defer { freeifaddrs(p) }; var r: String?
        var i = p; while let x = i { let a = x.pointee
            if let s = a.ifa_addr, s.pointee.sa_family == UInt8(AF_INET), String(cString: a.ifa_name).hasPrefix("en") {
                var b = [CChar](repeating: 0, count: Int(NI_MAXHOST)); if getnameinfo(s, socklen_t(s.pointee.sa_len), &b, socklen_t(b.count), nil, 0, NI_NUMERICHOST) == 0 { let t = String(cString: b); if !t.hasPrefix("169.") { r = t } } }
            i = a.ifa_next }
        return r
    }
    private static let session: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 8; c.connectionProxyDictionary = [:]; return URLSession(configuration: c) }()
    private static func essaie(_ ip: String) async -> Bool {
        var q = URLRequest(url: URL(string: "http://\(ip):8899/api/status")!); q.timeoutInterval = 2.5
        guard let (d, r) = try? await session.data(for: q), (r as? HTTPURLResponse)?.statusCode == 200 else { return false }
        return (try? JSONSerialization.jsonObject(with: d)) is [String: Any]
    }
    static func cherche() async -> String? {
        guard let moi = ici() else { return nil }; let b = moi.split(separator: ".").dropLast().joined(separator: ".")
        return await withTaskGroup(of: String?.self) { g in
            var n = 1; func suivant() { while n < 255, "\(b).\(n)" == moi { n += 1 }; if n < 255 { let ip = "\(b).\(n)"; n += 1; g.addTask { await essaie(ip) ? ip : nil } } }
            for _ in 0..<60 { suivant() }
            for await r in g { if let r { g.cancelAll(); return r }; suivant() }
            return nil
        }
    }
    /* ---- même historique sur les deux télés : l'Apple TV envoie son relevé, la Sony rend les deux réunis ---- */
    enum Echange { case fait(String), absente, vieille }
    static var synchro: Bool { get { UserDefaults.standard.bool(forKey: "syn") } set { UserDefaults.standard.set(newValue, forKey: "syn") } }
    static var derniere: Date? { get { UserDefaults.standard.object(forKey: "synT") as? Date } set { UserDefaults.standard.set(newValue, forKey: "synT") } }
    private static var cherchee = Date.distantPast, enCours = false
    static func retient(_ ip: String) { UserDefaults.standard.set(ip, forKey: "synIp") }
    @MainActor static func echange(_ j: String, main: Bool) async -> Echange {
        guard !enCours else { return .absente }; enCours = true; defer { enCours = false }
        func envoie(_ ip: String) async -> Echange? {
            var q = URLRequest(url: URL(string: "http://\(ip.contains(":") ? ip : ip + ":8899")/api/synchro")!); q.httpMethod = "POST"; q.httpBody = Data(j.utf8); q.timeoutInterval = 7; q.setValue("application/json", forHTTPHeaderField: "Content-Type")
            guard let (d, r) = try? await session.data(for: q), let h = r as? HTTPURLResponse else { return nil }
            guard h.statusCode == 200, let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], o["P"] is [String: Any] else { return .vieille }
            derniere = Date(); return .fait(String(decoding: d, as: UTF8.self))
        }
        if let ip = UserDefaults.standard.string(forKey: "synIp"), let r = await envoie(ip) { return r }
        guard main || -cherchee.timeIntervalSinceNow > 900 else { return .absente }; cherchee = Date(); guard let ip = await cherche() else { return .absente }; retient(ip); return await envoie(ip) ?? .absente
    }
    static func lit(_ ip: String) async throws -> (String, String) {
        let b = "http://\(ip):8899"; let (d, _) = try await session.data(from: URL(string: b + "/api/cat")!)
        var q = URLRequest(url: URL(string: b + "/api/cats")!); q.httpMethod = "POST"; q.httpBody = Data("{\"apercu\":1}".utf8); q.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let v = (try? await session.data(for: q))?.0 ?? Data()
        // la liste des films est rechargée depuis le fournisseur : seuls le nom et l'accès au catalogue sont repris
        guard let o = try JSONSerialization.jsonObject(with: d) as? [String: Any] else { throw Refus("réponse illisible") }
        let c = o.filter { ["type", "name", "xb", "xu", "xp"].contains($0.key) }
        return (String(decoding: try JSONSerialization.data(withJSONObject: c), as: UTF8.self), String(decoding: v, as: UTF8.self))
    }
}
