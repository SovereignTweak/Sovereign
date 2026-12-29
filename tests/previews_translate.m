// Translate on this phone, with a translator of its own: the simulator has none.
//   SovTranslateSaid  SovTranslateNow  SovTranslateNote  SovTranslateRow
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignNote.h"
#import "../src/SovereignTranslate.h"
#import "../src/Settings/SovHomeUI.h"

static NSDictionary *sovSoup(void) {
    return @{@"Hola a todos, hoy les voy a enseñar a hacer una sopa de lentejas.": @"Hello everyone, today I'm going to teach you how to make a lentil soup.",
             @"Primero vamos a picar la cebolla y el ajo.": @"First we are going to chop the onion and the garlic.",
             @"Cuando la cebolla esté transparente, añadimos las lentejas.": @"When the onion is transparent, we add the lentils.",
             @"Yo siempre le pongo comino y pimentón.": @"I always put cumin and paprika in it.",
             @"Mi abuela le ponía chorizo, pero esta es vegetariana.": @"My grandmother used to put chorizo in it, but this one is vegetarian.",
             @"Si te gustó, sígueme para la parte dos.": @"If you liked it, follow me for part two.",
             @"La sopa de mi abuela, pero sin carne": @"My grandmother's soup, but without meat"};
}
static NSArray<SovSaidLine *> *sovSoupLines(void) {
    NSArray *t = @[@"Hola a todos, hoy les voy a enseñar a hacer una sopa de lentejas.", @"Primero vamos a picar la cebolla y el ajo.", @"Cuando la cebolla esté transparente, añadimos las lentejas.",
                   @"Yo siempre le pongo comino y pimentón.", @"Mi abuela le ponía chorizo, pero esta es vegetariana.", @"Si te gustó, sígueme para la parte dos."];
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger i = 0; i < t.count; i++) [out addObject:[SovSaidLine at:1 + 5 * i text:t[i]]];
    return out;
}
static void sovReady(NSUInteger most) {
    [SovereignManager registerDefaults]; [SovereignSpoken install]; [SovNote install]; [SovereignTranslate install];
    SovereignTranslate.abilities = @{@"es": @"here"};
    __block NSUInteger n = 0;
    SovereignTranslate.translator = ^(NSString *text, NSString *from, NSString *to, void (^done)(NSString *, NSString *)) { if (n++ < most) dispatch_async(dispatch_get_main_queue(), ^{ done(sovSoup()[text], nil); }); };
}
static UIViewController *sovSaidScreen(BOOL tap, NSUInteger most) {
    sovReady(most);
    SovSaidScreen *s = [SovSaidScreen new];
    UINavigationController *nav = sovNav(s);
    [s loadViewIfNeeded];
    SovSaidVideo *v = [SovSaidVideo new];
    v.state = SovSaidReady; v.lines = sovSoupLines();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{
        [s performSelector:NSSelectorFromString(@"p_got:") withObject:v];
        if (tap) [(SovTranslateItem *)s.navigationItem.rightBarButtonItems.lastObject tap];
    });
    return nav;
}
#define SCREEN(name, ...) @interface name : NSObject @end @implementation name + (UIViewController *)sovPreview { __VA_ARGS__ } @end
SCREEN(SovTranslateSaid, return sovSaidScreen(NO, 0);)
SCREEN(SovTranslateBusy, return sovSaidScreen(YES, 3);)
SCREEN(SovTranslateNow, return sovSaidScreen(YES, 99);)
SCREEN(SovTranslateNote,
    sovReady(99);
    SovNote *n = [SovNote new]; n.caption = @"La sopa de mi abuela, pero sin carne"; n.handle = @"cocinaconana"; n.link = @"https://www.tiktok.com/@cocinaconana/video/42"; n.lines = sovSoupLines();
    SovNoteScreen *s = [[SovNoteScreen alloc] initWithNote:n];
    UINavigationController *nav = sovNav(s);
    [s loadViewIfNeeded];
    [(SovTranslateItem *)s.navigationItem.rightBarButtonItem tap];
    return nav;)
SCREEN(SovTranslateRow, sovReady(0); return sovNav([[SovHomeGroupScreen alloc] initWithGroup:@"Comments and profiles"]);)
