import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(CommonCrypto)
import CommonCrypto
#endif
#if canImport(Glibc)
import Glibc
#endif

/// Une chaîne en direct, enregistrée au fur et à mesure et rejouée avec de l'avance.
/// Le lecteur ne parle jamais au fournisseur : il lit ici, et une coupure du serveur est réparée pendant que la réserve joue.
final class Reserve: NSObject, URLSessionDataDelegate {
    struct Morceau { let id: Int, debut: Double, duree: Double, saut: Bool, carte: Int?, ext: String, taille: Int }
    static let agent = "VLC/3.0.20 LibVLC/3.0.20", base = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970)), racine = FileManager.default.temporaryDirectory.appendingPathComponent("reserve")
    static let place = 1_400_000_000

    let adresse: URL, dossier: URL
    private let v = NSLock(), avance: Double
    private var M: [Morceau] = [], suite = 0, cumul = 0.0, octets = 0, sauts = 0, cible = 4, fini = false, _erreur: String?, arrive = Date(), _reprises = 0, _video = 0, _son = 0, prise: Int32 = -1, _port = 0
    private var session: URLSession!, tache: URLSessionDataTask?, attend: CheckedContinuation<Issue, Never>?, tampon = Data(), genre = Genre.inconnu, decoupe: OpaquePointer?, derniere: Int?, recu = 0, refus = ""
    private enum Genre { case inconnu, liste, flux }
    private enum Issue { case liste(String, URL), flux, rate(String) }

    init(_ u: URL, avance a: Double) {
        adresse = u; avance = a; dossier = Reserve.racine.appendingPathComponent(UUID().uuidString); super.init()
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 12; c.requestCachePolicy = .reloadIgnoringLocalCacheData; c.httpAdditionalHeaders = ["User-Agent": Reserve.agent, "Accept-Encoding": "identity"]
        let q = OperationQueue(); q.maxConcurrentOperationCount = 1; session = URLSession(configuration: c, delegate: self, delegateQueue: q)
    }
    static func menage() { try? FileManager.default.removeItem(at: racine) }

    /* ---- ce que voit le lecteur ---- */
    private func lu<T>(_ f: () -> T) -> T { v.lock(); defer { v.unlock() }; return f() }
    var total: Double { lu { cumul } }
    var debut: Double { lu { M.first?.debut ?? cumul } }
    var erreur: String? { lu { _erreur } }
    var video: Int { lu { _video } }
    var son: Int { lu { _son } }
    var reprises: Int { lu { _reprises } }
    /// secondes depuis le dernier morceau reçu
    var silence: Double { lu { -arrive.timeIntervalSinceNow } }
    var port: Int { lu { _port } }
    func numero(_ t: Double) -> Int { lu { M.last { $0.debut <= t + 0.05 }?.id ?? M.first?.id ?? 0 } }
    func debut(de k: Int) -> Double { lu { M.first { $0.id >= k }?.debut ?? cumul } }
    func liste(_ k: Int) -> URL { URL(string: "http://127.0.0.1:\(port)/l\(k).m3u8")! }
    func flux(_ k: Int) -> URL { URL(string: "http://127.0.0.1:\(port)/f\(k).ts")! }
    /// ce qui est déjà vu ne sert plus
    func purge(_ t: Double) { jette { $0.debut + $0.duree < t } }
    private func jette(_ f: (Morceau) -> Bool) {
        var X: [Morceau] = []; v.lock(); while M.count > 4, let m = M.first, f(m) || octets > Reserve.place { M.removeFirst(); octets -= m.taille; if m.saut { sauts += 1 }; X.append(m) }; v.unlock()
        for m in X { try? FileManager.default.removeItem(at: dossier.appendingPathComponent("\(m.id).\(m.ext)")) }
    }

    func demarre() { try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true); ecoute(); Task.detached { [self] in await suit() } }
    func arrete() {
        v.lock(); if fini { v.unlock(); return }; fini = true; let p = prise; prise = -1; v.unlock()
        if p >= 0 { shutdown(p, Int32(SHUT_RDWR)); close(p) }; session.invalidateAndCancel(); let d = dossier; DispatchQueue.global().asyncAfter(deadline: .now() + 1) { try? FileManager.default.removeItem(at: d) }
    }
    /* ---- mesures ---- */
    private var _recus = 0, pris: URLSessionDataTask?, _garde = 0
    /// octets reçus du fournisseur, morceau en cours compris
    var recus: Double { lu { Double(_recus) + Double(pris?.countOfBytesReceived ?? 0) } }
    /// débit moyen du flux, en bits par seconde
    var debit: Double { lu { cumul > 0 ? Double(_garde) * 8 / cumul : 0 } }
    var garde: Int { lu { octets } }
    /// durée du dernier morceau
    var pas: Double { lu { M.last?.duree ?? 3 } }
    private var ouverte: Bool { lu { !fini } }

    /* ---- secours : la source est rechargée ou changée pendant que la réserve joue ---- */
    /// une rupture : à partir de ce morceau, l'image ou le son ont un autre format, le lecteur doit repartir de là
    struct Rupture { let id: Int, video: Int, son: Int }
    private var R: [Rupture] = [], voulu: Voulu?, ailleurs: [URL] = [], ou = -1, neuve = false, mises: [URL: Date] = [:], retard0 = -1e9, _recharges = 0, _changes = 0
    private enum Voulu { case recharge, change }
    /// les autres sources de la même chaîne
    func secours(_ L: [URL]) { lu { ailleurs = L.filter { $0 != adresse } } }
    var recharges: Int { lu { _recharges } }
    var changes: Int { lu { _changes } }
    /// première rupture après le morceau k
    func rupture(apres k: Int) -> Int? { lu { R.first { $0.id > k }?.id } }
    func types(_ k: Int) -> (Int, Int) { lu { R.last { $0.id <= k }.map { ($0.video, $0.son) } ?? (_video, _son) } }
    var source: URL { lu { ou >= 0 && ou < ailleurs.count ? ailleurs[ou] : adresse } }
    private var presse: Bool { lu { voulu != nil } }
    /// lâche la connexion tout de suite ; faux s'il n'y a pas d'autre source
    @discardableResult func bouge(change c: Bool) -> Bool {
        v.lock(); if c, ailleurs.isEmpty || fini { v.unlock(); return false }; voulu = c ? .change : .recharge; if c { _changes += 1 } else { _recharges += 1 }; let t = tache, p = pris; v.unlock(); t?.cancel(); p?.cancel(); return true
    }
    /// secondes perdues sur le direct : ce qu'il faut redemander au serveur pour garder la suite
    private var retard: Double { lu { min(60, max(0, retard0 - (cumul - ProcessInfo.processInfo.systemUptime))) } }

    private func range(_ d: Data, _ duree: Double, saut: Bool, carte: Int? = nil, ext: String = "ts") {
        guard ouverte, duree > 0 else { return }; let k = lu { suite }; do { try d.write(to: dossier.appendingPathComponent("\(k).\(ext)")) } catch { return }
        if k == 0 || saut, ext == "ts" { var a: Int32 = 0, b: Int32 = 0; d.withUnsafeBytes { decoupe_types($0.bindMemory(to: UInt8.self).baseAddress, d.count, &a, &b) }; lu { if neuve || k == 0, a > 0 || b > 0 { let q = R.last; if q == nil || q!.video != Int(a) || q!.son != Int(b) { R.append(Rupture(id: k, video: Int(a), son: Int(b))) }; neuve = false }; if a > 0 { _video = Int(a) }; if b > 0 { _son = Int(b) } } }
        v.lock(); M.append(Morceau(id: k, debut: cumul, duree: duree, saut: saut && k > 0, carte: carte, ext: ext, taille: d.count)); suite += 1; cumul += duree; octets += d.count; _garde += d.count; cible = max(cible, Int(duree.rounded(.up))); arrive = Date(); retard0 = max(retard0, cumul - ProcessInfo.processInfo.systemUptime); v.unlock(); jette { _ in false }
    }

    /* ---- suivre le fournisseur, sans jamais lâcher ---- */
    private var sources: [URL] {
        let adresse = source, s = adresse.absoluteString, n = s.components(separatedBy: "?")[0]; guard n.contains("/live/") else { return [adresse] }
        let b = n.replacingOccurrences(of: "\\.(m3u8|ts)$", with: "", options: .regularExpression); return [b + ".m3u8", b + ".ts"].compactMap { URL(string: $0) }
    }
    private func dors(_ s: Double) async { let f = Date().addingTimeInterval(s); while !presse, ouverte { let r = f.timeIntervalSinceNow; if r <= 0 { return }; try? await Task.sleep(nanoseconds: UInt64(min(r, 0.2) * 1e9)) } }
    private func suit() async {
        var S = sources, i = 0, marche = 0, change = false, rates = 0, mot = ""
        while ouverte {
            let avant = total; let r = await ouvre(S[i % S.count]); guard ouverte else { return }
            switch r { case .liste(let t, let u): if let m = await suisListe(t, u) { mot = m }; case .flux: mot = "Le serveur coupe la vidéo"; case .rate(let m): mot = m }
            guard ouverte else { return }
            /* le lecteur a demandé du secours : on repart tout de suite */
            if let w = lu({ let w = voulu; voulu = nil; return w }) { rates = 0; if w == .change { ailleur(); S = sources; i = marche; change = true; derniere = nil } else if S.count > 1, total == avant { i += 1; derniere = nil }; continue }
            let gagne = total > avant + 1
            if gagne { rates = 0; marche = i % S.count; change = false; lu { _reprises += 1 } } else { rates += 1 }
            if total > 0, rates >= (change ? S.count : 4), lu({ !ailleurs.isEmpty }) { trace2("source muette"); lu { _changes += 1 }; ailleur(); S = sources; i = marche; change = true; rates = 0; derniere = nil; continue }
            if total == 0, rates >= S.count + 1 { lu { _erreur = mot }; return }
            let connue = total > 0; if !gagne, !connue || change || rates % 4 == 0 { i += 1; if S.count > 1 { derniere = nil } }; await dors(gagne ? 0.2 : connue ? min(rates > 20 ? 5 : 1, 0.3 * Double(rates)) : min(5, 0.4 * Double(rates)))
        }
    }

    /// la source suivante, en gardant pour la fin celles qui viennent de lâcher
    private func ailleur() {
        lu { let L = [adresse] + ailleurs, i = ou + 1; mises[L[i]] = Date(); let o = (1...L.count).map { (i + $0) % L.count }; ou = (o.first { mises[L[$0]].map { $0.timeIntervalSinceNow < -90 } ?? true } ?? o[0]) - 1; neuve = true }
    }
    private func trace2(_ s: String) { NSLog("%@", "ANDTV réserve : " + s) }

    private func ouvre(_ u: URL) async -> Issue {
        await withCheckedContinuation { c in
            let t = session.dataTask(with: u); v.lock(); attend = c; tampon = Data(); genre = .inconnu; recu = 0; refus = ""; tache = t; let f = fini; v.unlock(); if f { rends(.rate("")) } else { t.resume() }
        }
    }
    private func rends(_ i: Issue) { v.lock(); let c = attend; attend = nil; v.unlock(); c?.resume(returning: i) }

    func urlSession(_ s: URLSession, dataTask t: URLSessionDataTask, didReceive r: URLResponse, completionHandler f: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard t === tache, let h = r as? HTTPURLResponse, h.statusCode >= 400 else { return f(.allow) }; let c = h.statusCode
        refus = c == 401 || c == 403 ? "Le serveur refuse cette chaîne (\(c)). Ton abonnement est peut-être déjà utilisé sur un autre écran." : c == 404 || c == 410 ? "Cette chaîne n'existe plus chez ton fournisseur (\(c))." : c == 429 || c == 458 || c == 509 ? "Trop de connexions en même temps pour ton abonnement (\(c))." : "Le serveur répond par une erreur (\(c))."; f(.cancel)
    }
    func urlSession(_ s: URLSession, dataTask t: URLSessionDataTask, didReceive d: Data) {
        guard t === tache else { return }; recu += d.count; lu { _recus += d.count }
        if genre == .flux { donne(d); return }; tampon.append(d); guard genre == .inconnu, tampon.count >= 600 else { return }
        reconnait(); if genre == .flux { ouvreDecoupe(); donne(tampon); tampon = Data() } else if genre == .inconnu, tampon.count > 4096 { refus = "Format non reconnu"; t.cancel() }
    }
    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError e: Error?) {
        guard t === tache else { return }
        if genre == .flux { if let d = decoupe { decoupe_coupure(d) }; return rends(.flux) }; reconnait()
        if refus.isEmpty, e == nil, genre == .liste { return rends(.liste(String(decoding: tampon, as: UTF8.self), t.response?.url ?? t.currentRequest?.url ?? adresse)) }
        rends(.rate(!refus.isEmpty ? refus : e != nil ? "Le serveur ne répond pas" : "Le serveur ne renvoie aucune image"))
    }
    private func reconnait() {
        if tampon.starts(with: [0xEF, 0xBB, 0xBF]) { tampon.removeFirst(3); tampon = Data(tampon) }; if tampon.starts(with: Array("#EXTM3U".utf8)) { genre = .liste; return }
        let b = [UInt8](tampon.prefix(1024)); for i in 0..<188 where i + 376 < b.count && b[i] == 0x47 && b[i + 188] == 0x47 && b[i + 376] == 0x47 { genre = .flux; return }
    }

    /* flux continu : coupé aux images complètes */
    private func ouvreDecoupe() {
        guard decoupe == nil else { return }
        decoupe = decoupe_neuf({ c, p, n, d, s in guard let c, let p else { return }; Unmanaged<Reserve>.fromOpaque(c).takeUnretainedValue().range(Data(bytes: p, count: n), d, saut: s != 0) }, Unmanaged.passUnretained(self).toOpaque())
    }
    private func donne(_ d: Data) { guard let x = decoupe else { return }; d.withUnsafeBytes { p in if let b = p.bindMemory(to: UInt8.self).baseAddress { decoupe_donne(x, b, d.count) } } }
    deinit { if let d = decoupe { decoupe_libere(d) } }

    /* liste M3U8 : chaque morceau est pris dès sa sortie, à commencer par les plus anciens */
    private struct Piece { let n: Int, u: URL, d: Double, saut: Bool, cle: URL?, iv: String?, carte: URL? }
    private static func attr(_ l: String, _ k: String) -> String? { guard let r = l.range(of: "(?<=[:,])" + k + "=(\"[^\"]*\"|[^,]*)", options: .regularExpression) else { return nil }; return String(l[r].dropFirst(k.count + 1)).replacingOccurrences(of: "\"", with: "") }
    private func variantes(_ t: String, _ b: URL) -> [(URL, Int)] {
        var L: [(URL, Int)] = [], a: Int?; let sons = t.contains("#EXT-X-MEDIA:")
        for l in t.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) { if l.hasPrefix("#EXT-X-STREAM-INF") { a = sons && Reserve.attr(l, "AUDIO") != nil ? nil : Int(Reserve.attr(l, "BANDWIDTH") ?? "") ?? 1 } else if !l.hasPrefix("#"), !l.isEmpty { if let x = a, let u = URL(string: l, relativeTo: b)?.absoluteURL { L.append((u, x)) }; a = nil } }
        return L.sorted { $0.1 > $1.1 }
    }
    private func lis(_ t: String, _ b: URL) -> (L: [Piece], cible: Double, fin: Bool, non: Bool) {
        var L: [Piece] = [], n = 0, d = 0.0, saut = false, cle: URL?, iv: String?, carte: URL?, c = 6.0, fin = false, non = false
        for l in t.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) where !l.isEmpty {
            if !l.hasPrefix("#") { if let u = URL(string: l, relativeTo: b)?.absoluteURL { L.append(Piece(n: n, u: u, d: d > 0 ? d : c, saut: saut, cle: cle, iv: iv, carte: carte)) }; n += 1; saut = false; d = 0 }
            else if l.hasPrefix("#EXTINF:") { d = Double(l.dropFirst(8).prefix { $0 != "," }.trimmingCharacters(in: .whitespaces)) ?? 0 }
            else if l.hasPrefix("#EXT-X-TARGETDURATION:") { c = Double(l.dropFirst(22)) ?? 6 } else if l.hasPrefix("#EXT-X-MEDIA-SEQUENCE:") { n = Int(l.dropFirst(22)) ?? 0 }
            else if l == "#EXT-X-DISCONTINUITY" { saut = true } else if l.hasPrefix("#EXT-X-ENDLIST") { fin = true } else if l.hasPrefix("#EXT-X-BYTERANGE") { non = true }
            else if l.hasPrefix("#EXT-X-KEY") { let m = Reserve.attr(l, "METHOD") ?? "NONE"; if m == "NONE" { cle = nil } else if m == "AES-128", let u = Reserve.attr(l, "URI").flatMap({ URL(string: $0, relativeTo: b)?.absoluteURL }) { cle = u; iv = Reserve.attr(l, "IV") } else { non = true } }
            else if l.hasPrefix("#EXT-X-MAP") { if l.contains("BYTERANGE") { non = true }; carte = Reserve.attr(l, "URI").flatMap { URL(string: $0, relativeTo: b)?.absoluteURL } }
        }
        return (L, c, fin, non)
    }
    private func prend(_ u: URL) async -> (Data, URL)? { guard ouverte else { return nil }
        let x: (Data?, URLResponse?) = await withCheckedContinuation { c in
            let t = session.dataTask(with: u) { [weak self] d, r, _ in self?.lu { self?._recus += d?.count ?? 0; self?.pris = nil }; c.resume(returning: (d, r)) }
            lu { pris = t }; t.resume()
        }
        guard let d = x.0, let r = x.1, ((r as? HTTPURLResponse)?.statusCode ?? 200) < 400, !d.isEmpty else { return nil }; return (d, r.url ?? u) }

    /// rend le motif de l'arrêt
    private func suisListe(_ t0: String, _ u0: URL) async -> String? {
        var t = t0, u = u0, V: [(URL, Int)] = [], choix = 0
        if t.contains("#EXT-X-STREAM-INF") { V = variantes(t, u); guard let x = V.first else { lu { if cumul == 0 { _erreur = "non" } }; return "Format non reconnu" }; guard let r = await prend(x.0) else { return "Le serveur ne répond pas" }; t = String(decoding: r.0, as: UTF8.self); u = r.1 }
        var der = derniere, rates = 0, neuf = Date(), lent = 0, cles: [URL: Data] = [:], cartes: [URL: Int] = [:], source = V.first?.0 ?? u0, saut = total > 0
        defer { derniere = der }
        while ouverte {
            if presse { return nil }; let x = lis(t, u); if x.non || x.fin && total == 0 { lu { if cumul == 0 { _erreur = "non" } }; return "Format non reconnu" }
            var L = x.L
            if let d = der { if let m = L.last?.n, m < d - 1 { saut = true } else { L = L.filter { $0.n > d }; if let f = L.first { saut = f.n != d + 1 } } }
            else if saut { /* reprise : la suite, sans remontrer ce qui est déjà gardé */ let trou = min(max(silence, retard), 60); var s = 0.0, k = L.count; while k > 0, s < trou { k -= 1; s += L[k].d }; L = Array(L[min(k, max(0, L.count - 1))...]) }
            else { var s = 0.0, k = L.count; while k > 0, s < max(12, avance) { k -= 1; s += L[k].d }; L = Array(L[k...]) }
            for p in L { guard ouverte else { return nil }; let h = Date()
                guard var (d, _) = await prend(p.u) else { if presse { return nil }; rates += 1; saut = true; if rates > 3 { return "Le serveur ne répond pas" }; der = p.n; continue }; rates = 0
                if let c = p.cle { if cles[c] == nil { cles[c] = await prend(c)?.0 }; guard let k = cles[c], let y = Reserve.ouvre(d, k, p.iv, p.n) else { lu { if cumul == 0 { _erreur = "non" } }; return "Chaîne protégée" }; d = y }
                var m: Int?; if let c = p.carte { if cartes[c] == nil, let y = await prend(c)?.0 { let k = lu { suite } * 1000 + cartes.count; try? y.write(to: dossier.appendingPathComponent("c\(k).mp4")); cartes[c] = k }; m = cartes[c]; if m == nil { saut = true; continue } }
                let e = p.u.pathExtension.lowercased(); range(d, p.d, saut: saut || p.saut, carte: m, ext: m != nil ? "m4s" : e == "aac" ? "aac" : "ts"); saut = false; der = p.n; neuf = Date()
                lent = -h.timeIntervalSinceNow > p.d * 0.9 ? lent + 1 : 0; if lent >= 3, choix + 1 < V.count { choix += 1; lent = 0; source = V[choix].0; saut = true; break } }
            if -neuf.timeIntervalSinceNow > max(15, x.cible * 3) { return "Le serveur n'envoie plus rien" }
            await dors(max(1, L.isEmpty ? x.cible / 3 : x.cible / 2)); guard ouverte else { return nil }
            if let r = await prend(source), r.0.starts(with: Array("#EXTM3U".utf8)) { t = String(decoding: r.0, as: UTF8.self); u = r.1; rates = 0 } else { rates += 1; if rates > 1 { return "Le serveur ne répond pas" } }
        }
        return nil
    }
    private static func ouvre(_ d: Data, _ k: Data, _ iv: String?, _ n: Int) -> Data? {
        #if canImport(CommonCrypto)
        var I = [UInt8](repeating: 0, count: 16); if let s = iv?.dropFirst(2) { let h = String(repeating: "0", count: max(0, 32 - s.count)) + s; for i in 0..<16 { let a = h.index(h.startIndex, offsetBy: i * 2); I[i] = UInt8(h[a..<h.index(a, offsetBy: 2)], radix: 16) ?? 0 } } else { for i in 0..<8 { I[15 - i] = UInt8(truncatingIfNeeded: n >> (i * 8)) } }
        guard k.count == 16 else { return nil }; var o = Data(count: d.count + 16), z = 0; let c = o.count
        let r = o.withUnsafeMutableBytes { a in d.withUnsafeBytes { b in k.withUnsafeBytes { q in CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding), q.baseAddress, 16, I, b.baseAddress, d.count, a.baseAddress, c, &z) } } }
        return r == kCCSuccess ? o.prefix(z) : nil
        #else
        return nil
        #endif
    }

    /* ---- le petit serveur, visible de l'appareil seulement ---- */
    private func ecoute() {
        #if canImport(Glibc)
        let s = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        let s = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        guard s >= 0 else { return }; var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_port = 0; a.sin_addr.s_addr = inet_addr("127.0.0.1"); var n = socklen_t(MemoryLayout<sockaddr_in>.size)
        let ok = withUnsafeMutablePointer(to: &a) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, n) == 0 && listen(s, 16) == 0 && getsockname(s, $0, &n) == 0 } }; guard ok else { close(s); return }
        lu { prise = s; _port = Int(UInt16(bigEndian: a.sin_port)) }
        Thread.detachNewThread { [weak self] in while true { let c = accept(s, nil, nil); if c < 0 { if errno == EINTR || errno == ECONNABORTED { continue }; return }; guard let m = self, m.ouverte else { close(c); return }; Thread.detachNewThread { m.sert(c) } } }
    }
    private func envoie(_ c: Int32, _ d: Data) -> Bool {
        d.withUnsafeBytes { p in var o = 0; while o < d.count {
            #if canImport(Glibc)
            let n = send(c, p.baseAddress! + o, d.count - o, Int32(MSG_NOSIGNAL))
            #else
            let n = send(c, p.baseAddress! + o, d.count - o, 0)
            #endif
            if n <= 0 { return false }; o += n }; return true }
    }
    private func sert(_ c: Int32) {
        defer { close(c) }
        #if !canImport(Glibc)
        var un: Int32 = 1; setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &un, 4); setsockopt(c, Int32(IPPROTO_TCP), TCP_NODELAY, &un, 4)
        #endif
        var t = Data(), b = [UInt8](repeating: 0, count: 4096)
        while ouverte {
            while t.range(of: Data("\r\n\r\n".utf8)) == nil { let n = recv(c, &b, b.count, 0); if n <= 0 || t.count > 16384 { return }; t.append(contentsOf: b[0..<n]) }
            let f = t.range(of: Data("\r\n\r\n".utf8))!, q = String(decoding: t[t.startIndex..<f.lowerBound], as: UTF8.self); t = Data(t[f.upperBound...]); let w = q.split(separator: " "); guard w.count > 1 else { return }
            let nom = String(w[1].dropFirst()), i = (nom as NSString).deletingPathExtension, tete = w[0] == "HEAD"; var corps: Data?, type = "video/mp2t"
            if nom.hasPrefix("l"), let k = Int(i.dropFirst()) { corps = Data(texte(k).utf8); type = "application/vnd.apple.mpegurl" }
            else if nom.hasPrefix("f"), let k = Int(i.dropFirst()) { return coule(c, k) }
            else if nom.range(of: "^c?[0-9]+\\.(ts|m4s|mp4|aac)$", options: .regularExpression) != nil { corps = try? Data(contentsOf: dossier.appendingPathComponent(nom), options: .mappedIfSafe); type = nom.hasSuffix("ts") ? type : nom.hasSuffix("aac") ? "audio/aac" : "video/mp4" }
            guard let d = corps else { if !envoie(c, Data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n".utf8)) { return }; continue }
            var x = d, h = "HTTP/1.1 200 OK\r\n"; if let r = q.range(of: "(?i)(?<=\nrange: bytes=)[0-9]+-[0-9]*", options: .regularExpression) { let y = q[r].split(separator: "-"), a = min(Int(y[0]) ?? 0, d.count), z = min(d.count - 1, y.count > 1 ? Int(y[1]) ?? d.count : d.count); if a <= z { x = d[(d.startIndex + a)...(d.startIndex + z)]; h = "HTTP/1.1 206 Partial Content\r\nContent-Range: bytes \(a)-\(z)/\(d.count)\r\n" } }
            h += "Content-Type: \(type)\r\nContent-Length: \(x.count)\r\nCache-Control: no-store\r\nAccept-Ranges: bytes\r\n\r\n"; if !envoie(c, Data(h.utf8)) || !tete && !envoie(c, x) { return }
        }
    }
    private static let iso: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"; return f }()
    func texte(_ k: Int) -> String {
        v.lock(); defer { v.unlock() }; let bout = R.first { $0.id > k }?.id ?? Int.max, L = M.filter { $0.id >= k && $0.id < bout }; var carte: Int?, avant = sauts; for m in M where m.id < k && m.saut { avant += 1 }
        var o = "#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:\(cible)\n#EXT-X-MEDIA-SEQUENCE:\(L.first?.id ?? suite)\n#EXT-X-DISCONTINUITY-SEQUENCE:\(avant)\n#EXT-X-START:TIME-OFFSET=0,PRECISE=YES\n"
        for m in L { if m.saut { o += "#EXT-X-DISCONTINUITY\n" }; if m.carte != carte { carte = m.carte; if let c = carte { o += "#EXT-X-MAP:URI=\"c\(c).mp4\"\n" } }; o += "#EXT-X-PROGRAM-DATE-TIME:\(Reserve.iso.string(from: Reserve.base.addingTimeInterval(m.debut)))\n#EXTINF:\(String(format: "%.3f", m.duree)),\n\(m.id).\(m.ext)\n" }
        return o
    }
    /// pour VLC : les morceaux bout à bout, sans fin
    private func coule(_ c: Int32, _ k0: Int) {
        guard envoie(c, Data("HTTP/1.1 200 OK\r\nContent-Type: video/mp2t\r\nConnection: close\r\n\r\n".utf8)) else { return }; var k = k0
        while ouverte { let m = lu { M.first { $0.id >= k } }; guard let m, rupture(apres: k0).map({ m.id < $0 }) ?? true else { usleep(200_000); continue }; k = m.id + 1; if let d = try? Data(contentsOf: dossier.appendingPathComponent("\(m.id).\(m.ext)"), options: .mappedIfSafe), !envoie(c, d) { return } }
    }
}
