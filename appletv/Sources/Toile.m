#import "Toile.h"
#import <dlfcn.h>
#import <objc/message.h>

/* Les méthodes de WebKit utilisées, déclarées sous des noms à nous : le SDK de tvOS n'a pas ces en-têtes. */
@protocol TContenu - (void)addUserScript:(id)s; - (void)addScriptMessageHandler:(id)h name:(NSString *)n; @end
@protocol TReglages - (void)setJavaScriptCanOpenWindowsAutomatically:(BOOL)b; @end
@protocol TConfig
- (id<TContenu>)userContentController; - (id<TReglages>)preferences; - (void)setURLSchemeHandler:(id)h forURLScheme:(NSString *)s;
- (void)setAllowsInlineMediaPlayback:(BOOL)b; - (void)setMediaTypesRequiringUserActionForPlayback:(NSUInteger)m;
@end
@protocol TScript - (id)initWithSource:(NSString *)s injectionTime:(NSInteger)t forMainFrameOnly:(BOOL)m; @end
@protocol TVue
- (id)initWithFrame:(CGRect)f configuration:(id)c; - (id)loadRequest:(NSURLRequest *)r; - (id)loadHTMLString:(NSString *)h baseURL:(NSURL *)u;
- (void)evaluateJavaScript:(NSString *)s completionHandler:(void (^)(id, NSError *))b; - (void)setUIDelegate:(id)d; - (void)setNavigationDelegate:(id)d;
- (void)setPageZoom:(CGFloat)z; - (UIScrollView *)scrollView; - (id)reload;
@end
@protocol TTache - (NSURLRequest *)request; - (void)didReceiveResponse:(NSURLResponse *)r; - (void)didReceiveData:(NSData *)d; - (void)didFinish; - (void)didFailWithError:(NSError *)e; @end
@protocol TMessage - (id)body; @end

/// WebKit garde ses gestionnaires en mémoire : ce relais évite de garder aussi la toile.
@interface Relais : NSObject @property (nonatomic, weak) Toile *t; @end

@interface Toile () { id<TVue> _w; NSHashTable *_arretees; void (^_fichiers)(NSURL *, ToileReponse); }
- (void)tache:(id<TTache>)t; - (void)arrete:(id)t; - (void)recu:(id)m;
@end

@implementation Relais
- (void)webView:(id)w startURLSchemeTask:(id)t { [self.t tache:t]; }
- (void)webView:(id)w stopURLSchemeTask:(id)t { [self.t arrete:t]; }
- (void)userContentController:(id)c didReceiveScriptMessage:(id)m { [self.t recu:m]; }
@end

static Class WK(NSString *n) {
    static dispatch_once_t une; dispatch_once(&une, ^{
        if (NSClassFromString(@"WKWebView")) return;
        NSString *r = NSProcessInfo.processInfo.environment[@"SIMULATOR_ROOT"] ?: @"";
        for (NSString *p in @[@"/System/Library/Frameworks/WebKit.framework/WebKit", @"/System/Library/PrivateFrameworks/WebKit.framework/WebKit"]) {
            if (r.length && dlopen([r stringByAppendingString:p].UTF8String, RTLD_NOW | RTLD_GLOBAL)) break;
            if (dlopen(p.UTF8String, RTLD_NOW | RTLD_GLOBAL)) break;
        }
    });
    return NSClassFromString(n);
}

@implementation Toile
+ (BOOL)disponible { return WK(@"WKWebView") && WK(@"WKWebViewConfiguration"); }

- (instancetype)initAvecScript:(NSString *)script zoom:(CGFloat)zoom fichiers:(void (^)(NSURL *, ToileReponse))fichiers {
    if (!(self = [super init]) || !Toile.disponible) return nil;
    _fichiers = [fichiers copy]; _arretees = [NSHashTable weakObjectsHashTable];
    Relais *r = [Relais new]; r.t = self;
    id<TConfig> c = (id)[WK(@"WKWebViewConfiguration") new];
    [c setURLSchemeHandler:r forURLScheme:@"andtv"];
    if ([(id)c respondsToSelector:@selector(setAllowsInlineMediaPlayback:)]) [c setAllowsInlineMediaPlayback:YES];
    if ([(id)c respondsToSelector:@selector(setMediaTypesRequiringUserActionForPlayback:)]) [c setMediaTypesRequiringUserActionForPlayback:0];
    id<TContenu> u = [c userContentController];
    [u addScriptMessageHandler:r name:@"andtv"];
    if (script.length) [u addUserScript:[(id<TScript>)[WK(@"WKUserScript") alloc] initWithSource:script injectionTime:0 forMainFrameOnly:YES]];
    _w = [(id<TVue>)[WK(@"WKWebView") alloc] initWithFrame:UIScreen.mainScreen.bounds configuration:c];
    if (!_w) return nil;
    [_w setUIDelegate:self]; [_w setNavigationDelegate:self];
    UIView *v = (UIView *)_w; v.opaque = NO; v.backgroundColor = UIColor.clearColor; v.userInteractionEnabled = NO; v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    UIScrollView *s = [_w scrollView]; s.backgroundColor = UIColor.clearColor; s.scrollEnabled = NO;
    if ([s respondsToSelector:@selector(setContentInsetAdjustmentBehavior:)]) s.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    if (zoom != 1 && [(id)_w respondsToSelector:@selector(setPageZoom:)]) [_w setPageZoom:zoom];
    return self;
}
- (UIView *)vue { return (UIView *)_w; }
- (void)ouvre:(NSString *)a { [_w loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:a]]]; }
- (void)page:(NSString *)h { [_w loadHTMLString:h baseURL:[NSURL URLWithString:@"andtv://app/"]]; }
- (void)js:(NSString *)c { [self js:[c stringByAppendingString:@"\n;0"] retour:^(id r, NSError *e) { if (e) NSLog(@"ANDTV js : %@ | %@", e.userInfo[@"WKJavaScriptExceptionMessage"] ?: e.localizedDescription, [c substringToIndex:MIN(c.length, 120)]); }]; }
- (void)js:(NSString *)c retour:(void (^)(id, NSError *))b {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self js:c retour:b]; }); return; }
    [_w evaluateJavaScript:c completionHandler:b];
}

/* ---- adresses andtv:// ---- */
- (void)tache:(id<TTache>)t {
    NSURL *u = [t request].URL; __weak Toile *moi = self;
    _fichiers(u, ^(NSInteger code, NSString *type, NSData *corps) {
        dispatch_async(dispatch_get_main_queue(), ^{
            Toile *m = moi; if (!m || [m->_arretees containsObject:(id)t]) return;
            @try {
                NSDictionary *h = @{@"Content-Type": type, @"Content-Length": @(corps.length).stringValue, @"Access-Control-Allow-Origin": @"*", @"Cache-Control": @"no-store"};
                [t didReceiveResponse:[[NSHTTPURLResponse alloc] initWithURL:u statusCode:code HTTPVersion:@"HTTP/1.1" headerFields:h]];
                [t didReceiveData:corps]; [t didFinish];
            } @catch (NSException *x) { }
        });
    });
}
- (void)arrete:(id)t { [_arretees addObject:t]; }
- (void)recu:(id<TMessage>)m { id b = [m body]; if ([b isKindOfClass:NSString.class] && self.message) self.message(b); }

/* ---- délégués ---- */
- (void)webView:(id)w runJavaScriptTextInputPanelWithPrompt:(NSString *)p defaultText:(NSString *)d initiatedByFrame:(id)f completionHandler:(void (^)(NSString *))fin { fin(self.question ? self.question(p) : @""); }
- (void)webView:(id)w runJavaScriptAlertPanelWithMessage:(NSString *)p initiatedByFrame:(id)f completionHandler:(void (^)(void))fin { fin(); }
- (void)webView:(id)w runJavaScriptConfirmPanelWithMessage:(NSString *)p initiatedByFrame:(id)f completionHandler:(void (^)(BOOL))fin { fin(NO); }
- (void)webView:(id)w didFinishNavigation:(id)n { if (self.charge) self.charge(); }
- (void)webView:(id)w didFailProvisionalNavigation:(id)n withError:(NSError *)e { NSLog(@"ANDTV page : %@", e); }
- (void)webViewWebContentProcessDidTerminate:(id)w { NSLog(@"ANDTV page arrêtée"); if (self.mort) self.mort(); }
@end
