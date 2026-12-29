#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
/// Réponse à une adresse andtv://app/… : code HTTP, type, contenu. À appeler une seule fois, depuis n'importe quel fil.
typedef void (^ToileReponse)(NSInteger code, NSString *type, NSData *corps);

/// La page web d'AND TV. WebKit existe sur tvOS sans être documenté : il est chargé à l'exécution, rien n'est lié à la compilation.
@interface Toile : NSObject
@property (nonatomic, readonly) UIView *vue;
/// message envoyé par la page (texte JSON)
@property (nonatomic, copy, nullable) void (^message)(NSString *);
/// question de la page : la réponse est immédiate
@property (nonatomic, copy, nullable) NSString * (^question)(NSString *);
@property (nonatomic, copy, nullable) void (^charge)(void);
@property (nonatomic, copy, nullable) void (^mort)(void);
+ (BOOL)disponible;
- (nullable instancetype)initAvecScript:(NSString *)script zoom:(CGFloat)zoom fichiers:(void (^)(NSURL *, ToileReponse))fichiers;
- (void)ouvre:(NSString *)adresse;
- (void)page:(NSString *)html;
- (void)js:(NSString *)code;
- (void)js:(NSString *)code retour:(void (^)(id _Nullable, NSError *_Nullable))retour;
@end
NS_ASSUME_NONNULL_END
