#import "Guide.h"
#import <zlib.h>
#import <time.h>

typedef struct { const char *p; size_t n; } Bout;
static const char *cherche(const char *p, size_t n, const char *m) { return n < strlen(m) ? NULL : memmem(p, n, m, strlen(m)); }

/// appelle f pour chaque élément <nom …>…</nom> du fichier ; f rend NO pour s'arrêter
static void balaye(NSString *fichier, const char *nom, BOOL (^f)(Bout)) {
    gzFile g = gzopen(fichier.fileSystemRepresentation, "rb"); if (!g) return; gzbuffer(g, 262144);
    char deb[32], fin[32]; snprintf(deb, 32, "<%s ", nom); snprintf(fin, 32, "</%s>", nom);
    size_t cap = 1 << 20, n = 0; char *b = malloc(cap); BOOL va = YES; int r;
    while (va && (r = gzread(g, b + n, (unsigned)(cap - n))) > 0) {
        n += r; size_t i = 0;
        @autoreleasepool {
            while (va) {
                const char *d = cherche(b + i, n - i, deb); if (!d) { if (n > 32 && n - 32 > i) i = n - 32; break; }
                const char *e = cherche(d, b + n - d, fin); if (!e) { i = d - b; break; }
                va = f((Bout){d, (size_t)(e - d) + strlen(fin)}); i = e - b + strlen(fin);
            }
        }
        memmove(b, b + i, n - i); n -= i;
        if (n == cap) { if (cap > (8 << 20)) n = 0; else { cap *= 2; b = realloc(b, cap); } }
    }
    free(b); gzclose(g);
}
static NSString *net(const char *p, size_t n) {
    NSString *s = [[NSString alloc] initWithBytes:p length:n encoding:NSUTF8StringEncoding] ?: [[NSString alloc] initWithBytes:p length:n encoding:NSISOLatin1StringEncoding];
    if ([s hasPrefix:@"<![CDATA["] && [s hasSuffix:@"]]>"]) s = [s substringWithRange:NSMakeRange(9, s.length - 12)];
    if ([s containsString:@"&"]) for (NSArray *r in @[@[@"&lt;", @"<"], @[@"&gt;", @">"], @[@"&quot;", @"\""], @[@"&apos;", @"'"], @[@"&#39;", @"'"], @[@"&#10;", @" "], @[@"&amp;", @"&"]]) s = [s stringByReplacingOccurrencesOfString:r[0] withString:r[1]];
    return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}
static Bout attr(Bout x, const char *nom) {
    const char *f = memchr(x.p, '>', x.n); size_t n = f ? (size_t)(f - x.p) : x.n; char m[32]; snprintf(m, 32, " %s=\"", nom);
    const char *d = cherche(x.p, n, m); if (!d) return (Bout){NULL, 0}; d += strlen(m); const char *e = memchr(d, '"', x.p + n - d); return e ? (Bout){d, (size_t)(e - d)} : (Bout){NULL, 0};
}
static NSString *balise(Bout x, const char *nom) {
    char o[32], f[32]; snprintf(o, 32, "<%s", nom); snprintf(f, 32, "</%s>", nom); const char *p = x.p, *z = x.p + x.n;
    while ((p = cherche(p, z - p, o))) { char c = p[strlen(o)]; if (c == '>' || c == ' ') break; p++; }
    if (!p) return @""; p = memchr(p, '>', z - p); if (!p || p[-1] == '/') return @""; p++; const char *e = cherche(p, z - p, f); return e ? net(p, e - p) : @"";
}
static NSString *image(Bout x) { const char *p = cherche(x.p, x.n, "<icon "); if (!p) return nil; Bout s = attr((Bout){p, (size_t)(x.p + x.n - p)}, "src"); return s.p ? net(s.p, s.n) : nil; }
static int chiffres(const char *p, int n) { int v = 0; while (n--) { if (*p < '0' || *p > '9') return -1; v = v * 10 + *p++ - '0'; } return v; }
static double heure(Bout b) {
    while (b.n && *b.p == ' ') { b.p++; b.n--; } if (b.n < 12) return 0;
    struct tm t = {0}; t.tm_year = chiffres(b.p, 4) - 1900; t.tm_mon = chiffres(b.p + 4, 2) - 1; t.tm_mday = chiffres(b.p + 6, 2); t.tm_hour = chiffres(b.p + 8, 2); t.tm_min = chiffres(b.p + 10, 2);
    if (t.tm_mon < 0 || t.tm_mday < 1 || t.tm_hour < 0) return 0; if (b.n >= 14 && chiffres(b.p + 12, 2) >= 0) t.tm_sec = chiffres(b.p + 12, 2);
    for (size_t i = 12; i + 4 < b.n; i++) if (b.p[i] == '+' || b.p[i] == '-') { size_t k = i + 3; if (b.p[k] == ':') k++; if (k + 2 > b.n) break; int h = chiffres(b.p + i + 1, 2), m = chiffres(b.p + k, 2); if (h < 0 || m < 0) break; double d = (h * 60 + m) * 60; return ((double)timegm(&t) - (b.p[i] == '+' ? d : -d)) * 1000; }
    t.tm_isdst = -1; return (double)mktime(&t) * 1000;
}
static NSString *coupe(NSString *s, int n) { if ((int)s.length <= n) return s; return [[s substringToIndex:[s rangeOfComposedCharacterSequenceAtIndex:n - 1].location] stringByAppendingString:@"…"]; }

@implementation Guide
+ (NSArray *)chaines:(NSString *)f {
    NSMutableArray *L = [NSMutableArray new];
    balaye(f, "channel", ^BOOL(Bout x) { Bout i = attr(x, "id"); NSString *n = balise(x, "display-name"); if (i.p && n.length) [L addObject:@{@"id": net(i.p, i.n), @"n": n, @"icon": image(x) ?: @""}]; return L.count < 20000; });
    return L;
}
+ (NSDictionary *)programmes:(NSString *)f ids:(NSSet *)ids bas:(BOOL)bas de:(double)de a:(double)a texte:(int)texte image:(BOOL)im {
    NSMutableDictionary *R = [NSMutableDictionary new];
    balaye(f, "programme", ^BOOL(Bout x) {
        double s = heure(attr(x, "start")), e = heure(attr(x, "stop")); if (e <= de || s >= a || e <= s) return YES;
        Bout c = attr(x, "channel"); if (!c.p) return YES; NSString *id = net(c.p, c.n); if (bas) id = id.lowercaseString; if (ids && ![ids containsObject:id]) return YES;
        NSMutableDictionary *o = [NSMutableDictionary dictionaryWithObjectsAndKeys:@(s), @"s", @(e), @"e", balise(x, "title"), @"t", nil];
        NSString *d = balise(x, "desc"); if (d.length || !im) o[@"d"] = coupe(d, texte); NSString *k = balise(x, "category"); if (k.length) o[@"c"] = k;
        if (im) { NSString *i = image(x); if (i.length) o[@"i"] = i; }
        else { const char *r = cherche(x.p, x.n, "<rating"); if (r) { NSString *v = balise((Bout){r, (size_t)(x.p + x.n - r)}, "value"); if (v.length) o[@"ra"] = v; } }
        NSMutableArray *L = R[id]; if (!L) R[id] = L = [NSMutableArray new]; [L addObject:o]; return YES;
    });
    return R;
}
static BOOL a(NSRegularExpression *r, NSString *s) { return [r firstMatchInString:s options:0 range:NSMakeRange(0, s.length)] != nil; }
+ (NSArray *)affiches:(NSString *)f maintenant:(double)n {
    NSRegularExpression *(^R)(NSString *) = ^(NSString *p) { return [NSRegularExpression regularExpressionWithPattern:p options:NSRegularExpressionCaseInsensitive error:nil]; };
    NSRegularExpression *CAT = R(@"sport|foot|rugby|basket|tennis|handball|hockey|boxe|mma|arts martiaux|combat|formule|moto|automobil|cyclis|volley|\\bski|biathlon|athl|golf|natation|judo"),
        *TIT = R(@"^(?:foot|rugby|basket|tennis|hand|hockey|boxe|mma|ufc|formule|moto|cyclis|volley|biathlon|ski |golf|athl|natation|nba|nfl|ligue|multiplex)|\\S / \\S"),
        *NON = R(@"^(?:sommaire|le journal|jt|essai|[aà] bord|v6)|magazine|r[ée]sum[ée]|rediff|best of|highlights|avant-match|apr[èe]s-match"),
        *DUO = R(@"\\S / \\S"), *DIT = R(@"\\S / \\S|\\S - \\S|:|\\S vs"),
        *HORS = R(@"^(?:LuckyJack|ES1|ChevalTV|MotorVisionTV|Equidia|TopSanteTV|AutoPlusTV|FuelTV|NauticalChannel|France3[A-Z]\\w+)\\.fr$");
    NSMutableArray *L = [NSMutableArray new]; double H = 3600000;
    balaye(f, "programme", ^BOOL(Bout x) {
        double s = heure(attr(x, "start")), e = heure(attr(x, "stop")), d = e - s; if (e < n - 3 * H || s > n + 216 * H || d < 40 * 60000 || d > 7 * H) return YES;
        Bout c = attr(x, "channel"); if (!c.p) return YES; NSString *id = net(c.p, c.n), *t = balise(x, "title"), *u = balise(x, "sub-title"), *tu = [NSString stringWithFormat:@"%@ %@", t, u];
        NSMutableString *cat = [NSMutableString new]; const char *p = x.p; while ((p = cherche(p, x.p + x.n - p, "<category"))) { [cat appendFormat:@"%@ ", balise((Bout){p, (size_t)(x.p + x.n - p)}, "category")]; p++; }
        if (!(a(CAT, cat) || a(TIT, t)) || a(NON, t) || !a(DIT, tu) || a(HORS, id)) return YES;
        [L addObject:@[id, @(s), @(e), t, u, a(DUO, tu) ? @"" : coupe(balise(x, "desc"), 420)]]; return YES;
    });
    return L;
}
@end
