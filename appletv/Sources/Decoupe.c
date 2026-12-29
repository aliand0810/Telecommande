#include "Decoupe.h"
#include <stdlib.h>
#include <string.h>
#include <time.h>
#define P 188
#define TOUR 0x1ffffffffLL

typedef struct { int pmt, v, a, vt, at, aPat, aPmt; uint8_t pat[P], pmtP[P]; } Ts;
typedef struct { uint8_t *b; size_t n, cap; } Tas;
struct Decoupe { DecoupeSortie s; void *ctx; Ts t; uint8_t reste[P * 3]; size_t nr; Tas o, vx; int aO, aVx, saut, vs, attente, nb; double vd; int64_t deb, der, suite; double mur, passe; uint8_t vus[1024]; };

static double horloge(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static int pid(const uint8_t *b) { return (b[1] & 31) << 8 | b[2]; }
static int charge(const uint8_t *b) { int af = b[3] >> 4 & 3; return af == 1 ? 4 : af == 3 ? 5 + b[4] : P; }
static void ajoute(Tas *t, const uint8_t *p, size_t n) { if (t->n + n > t->cap) { t->cap = (t->n + n) * 2 + (1 << 20); t->b = realloc(t->b, t->cap); } memcpy(t->b + t->n, p, n); t->n += n; }
static void ts_neuf(Ts *t) { memset(t, 0, sizeof *t); t->pmt = t->v = t->a = -1; }

/* vrai si le paquet décrit le flux (PAT ou PMT) */
static int table(Ts *t, const uint8_t *b) {
    int p = pid(b); if (p != 0 && p != t->pmt) return 0; if (!(b[1] & 0x40)) return 1;
    int i = charge(b); if (i >= 180) return 1; i += 1 + b[i]; if (i > 175) return 1; int n = (b[i + 1] & 15) << 8 | b[i + 2], f = i + 3 + n - 4; if (f > P) f = P;
    if (p == 0) { for (int k = i + 8; k + 4 <= f; k += 4) if (b[k] << 8 | b[k + 1]) { t->pmt = (b[k + 2] & 31) << 8 | b[k + 3]; break; } memcpy(t->pat, b, P); t->aPat = 1; return 1; }
    memcpy(t->pmtP, b, P); t->aPmt = 1; int k = i + 12 + ((b[i + 10] & 15) << 8 | b[i + 11]);
    while (k + 5 <= f) { int y = b[k], e = (b[k + 1] & 31) << 8 | b[k + 2], l = (b[k + 3] & 15) << 8 | b[k + 4], s = y == 3 || y == 4 || y == 0x0f || y == 0x11 || y == 0x81 || y == 0x87 ? y : 0;
        if (t->v < 0 && (y == 0x1b || y == 0x24 || y == 2 || y == 1 || y == 0x10)) { t->v = e; t->vt = y; }
        if (y == 6) for (int d = k + 5; d + 2 <= f && d + 2 <= k + 5 + l; d += 2 + b[d + 1]) { if (b[d] == 0x6a) s = 0x81; if (b[d] == 0x7a) s = 0x87; }
        if (t->a < 0 && s) { t->a = e; t->at = s; } k += 5 + l; }
    return 1;
}
static int64_t pts(const uint8_t *b) { if (!(b[1] & 0x40)) return -1; int i = charge(b); if (i + 14 > P || b[i] || b[i + 1] || b[i + 2] != 1 || !(b[i + 7] & 0x80)) return -1; return (int64_t)(b[i + 9] >> 1 & 7) << 30 | (int64_t)b[i + 10] << 22 | (int64_t)(b[i + 11] >> 1 & 127) << 15 | b[i + 12] << 7 | b[i + 13] >> 1; }
/* début d'une image complète */
static int cle(const Ts *t, const uint8_t *b) {
    if (!(b[1] & 0x40)) return 0; if ((b[3] & 0x20) && b[4] > 0 && (b[5] & 0x40)) return 1;
    for (int i = charge(b); i + 4 < P; i++) if (!b[i] && !b[i + 1] && b[i + 2] == 1) { int n = b[i + 3], h = n >> 1 & 63; if (t->vt == 0x1b ? (n & 31) == 5 || (n & 31) == 7 : t->vt == 0x24 ? (h >= 16 && h <= 21) || h == 32 : n == 0xb3) return 1; }
    return 0;
}
static int vu(Decoupe *d, int p) { return d->vus[p >> 3] >> (p & 7) & 1; }
static void marque(Decoupe *d, int p) { d->vus[p >> 3] |= 1 << (p & 7); }
static void sors(Decoupe *d, Tas *t, double duree, int saut) { if (t->n > P * 3 && duree > 0) { d->nb++; d->s(d->ctx, t->b, t->n, duree, saut); } t->n = 0; }

Decoupe *decoupe_neuf(DecoupeSortie s, void *ctx) { Decoupe *d = calloc(1, sizeof *d); d->s = s; d->ctx = ctx; ts_neuf(&d->t); d->deb = d->der = d->suite = -1; d->passe = horloge(); return d; }

static void paquet(Decoupe *d, const uint8_t *b) {
    Ts *t = &d->t; int p = pid(b); if (p == 0x1fff) return; if (table(t, b)) { if (d->aO) ajoute(&d->o, b, P); return; } if (!t->aPmt || !t->aPat) return;
    if (p == (t->v >= 0 ? t->v : t->a)) { int64_t q = pts(b);
        if (q >= 0) { int c = t->v < 0 || cle(t, b); double now = horloge();
            /* après une reconnexion, le serveur renvoie souvent les dernières secondes */
            if (!d->aO && c && d->suite >= 0) { int64_t e = (d->suite - q) & TOUR; if (e > 9000 && e < 90LL * 90000 && now - d->passe < 8) c = 0; else { int64_t g = (q - d->suite) & TOUR; if (g < 27000) d->saut = 0; d->suite = -1; } }
            double x = d->deb < 0 ? 0 : ((q - d->deb) & TOUR) / 90000.0; int rupt = d->deb >= 0 && x > 40 && ((d->deb - q) & TOUR) / 90000.0 > 3;
            if ((c && (!d->aO || rupt || x >= (d->nb < 3 ? 1.6 : 2.8))) || (d->aO && !rupt && x > 12)) {
                if (d->aO) { if (d->aVx) sors(d, &d->vx, d->vd, d->vs); Tas z = d->vx; d->vx = d->o; d->o = z; d->o.n = 0; d->aVx = 1; d->vd = rupt ? (now - d->mur < 1 ? 1 : now - d->mur > 12 ? 12 : now - d->mur) : x; d->vs = d->saut; d->attente = 0; d->saut = rupt; }
                memset(d->vus, 0, sizeof d->vus); marque(d, p); d->aO = 1; d->o.n = 0; ajoute(&d->o, t->pat, P); ajoute(&d->o, t->pmtP, P); d->deb = q; d->mur = now; }
            d->der = q; } }
    /* la fin du son commencé avant la coupure reste dans le morceau précédent */
    if (d->aO && !vu(d, p)) { if (b[1] & 0x40) marque(d, p); else { if (d->aVx) ajoute(&d->vx, b, P); return; } }
    if (d->aVx && (t->a < 0 || vu(d, t->a) || ++d->attente > 4000)) { sors(d, &d->vx, d->vd, d->vs); d->aVx = 0; }
    if (d->aO) { ajoute(&d->o, b, P); if (d->o.n > 48u << 20) { d->o.n = 0; d->aO = 0; d->deb = -1; d->saut = 1; } }
}

void decoupe_donne(Decoupe *d, const uint8_t *p, size_t n) {
    while (n) {
        if (d->nr) { size_t k = P - d->nr; if (k > n) k = n; memcpy(d->reste + d->nr, p, k); d->nr += k; p += k; n -= k; if (d->nr < P) return; d->nr = 0; if (d->reste[0] == 0x47) { paquet(d, d->reste); continue; } }
        while (n >= P && p[0] == 0x47 && (n < 2 * P || p[P] == 0x47)) { paquet(d, p); p += P; n -= P; }
        if (!n) return;
        if (p[0] != 0x47 || (n >= 2 * P && p[P] != 0x47)) { p++; n--; while (n && p[0] != 0x47) { p++; n--; } continue; }
        if (n < P) { memcpy(d->reste, p, n); d->nr = n; return; }
    }
}
/* coupure en plein milieu d'une image : l'image et le son incomplets sont retirés */
static void entier(Decoupe *d) { size_t lv = d->o.n, la = lv, w = 0; for (size_t i = 0; i + P <= d->o.n; i += P) if (d->o.b[i + 1] & 0x40) { int p = pid(d->o.b + i); if (p == d->t.v) lv = i; else if (p == d->t.a) la = i; }
    for (size_t i = 0; i + P <= d->o.n; i += P) { int p = pid(d->o.b + i); if ((p == d->t.v && i >= lv) || (p == d->t.a && i >= la)) continue; memmove(d->o.b + w, d->o.b + i, P); w += P; } d->o.n = w; }
void decoupe_coupure(Decoupe *d) {
    if (d->aVx) { sors(d, &d->vx, d->vd, d->vs); d->aVx = 0; } if (d->deb >= 0) d->suite = d->deb;
    if (d->aO) { double x = ((d->der - d->deb) & TOUR) / 90000.0; if (x >= .4 && x < 40) { entier(d); sors(d, &d->o, x, d->saut); d->suite = d->der; } }
    d->aO = 0; d->o.n = 0; d->nr = 0; d->deb = d->der = -1; d->saut = 1; d->passe = horloge(); ts_neuf(&d->t); }
void decoupe_libere(Decoupe *d) { if (d) { free(d->o.b); free(d->vx.b); free(d); } }
void decoupe_types_flux(const Decoupe *d, int *v, int *a) { *v = d->t.v < 0 ? 0 : d->t.vt; *a = d->t.a < 0 ? 0 : d->t.at; }
void decoupe_types(const uint8_t *p, size_t n, int *v, int *a) { Ts t; ts_neuf(&t); size_t i = 0; while (i + P < n && !(p[i] == 0x47 && p[i + P] == 0x47)) i++; for (int k = 0; i + P <= n && k < 6000 && !t.aPmt; i += P, k++) if (p[i] == 0x47) table(&t, p + i); *v = t.v < 0 ? 0 : t.vt; *a = t.a < 0 ? 0 : t.at; }
