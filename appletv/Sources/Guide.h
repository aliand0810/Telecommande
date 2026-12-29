#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Lecture d'un guide XMLTV (compressé ou non) sans le charger en mémoire. Dates en millisecondes.
@interface Guide : NSObject
+ (NSArray *)chaines:(NSString *)fichier;
/// ids nil = toutes ; bas = identifiants en minuscules ; clés s e t d c ra i u (titre, description, catégorie, âge, image, sous-titre)
+ (NSDictionary<NSString *, NSMutableArray *> *)programmes:(NSString *)fichier ids:(nullable NSSet<NSString *> *)ids bas:(BOOL)bas de:(double)de a:(double)a texte:(int)texte image:(BOOL)image;
+ (NSArray *)affiches:(NSString *)fichier maintenant:(double)n;
@end
NS_ASSUME_NONNULL_END
