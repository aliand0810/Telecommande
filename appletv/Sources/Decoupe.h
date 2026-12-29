#ifndef DECOUPE_H
#define DECOUPE_H
#include <stddef.h>
#include <stdint.h>
/* Un direct MPEG-TS continu, coupé en morceaux qui commencent tous par une image complète. */
typedef struct Decoupe Decoupe;
/// donnees : le morceau ; duree en secondes ; saut : l'horloge du flux n'est plus continue avant lui
typedef void (*DecoupeSortie)(void *ctx, const uint8_t *donnees, size_t n, double duree, int saut);
Decoupe *decoupe_neuf(DecoupeSortie s, void *ctx);
void decoupe_donne(Decoupe *d, const uint8_t *p, size_t n);
/// la connexion est tombée : range ce qui est complet, et évite de montrer deux fois ce que le serveur renverra
void decoupe_coupure(Decoupe *d);
void decoupe_libere(Decoupe *d);
/// types du flux (0 = inconnu) : 0x1b H.264, 0x24 HEVC ; 0x0f AAC, 0x81 AC3, 0x87 E-AC3, 3 et 4 MPEG audio
void decoupe_types(const uint8_t *p, size_t n, int *video, int *audio);
void decoupe_types_flux(const Decoupe *d, int *video, int *audio);
#endif
