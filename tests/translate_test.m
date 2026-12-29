// Translate on this phone: which comments get a button, and the answer TikTok's list gets. tests/run.sh translate
#import "../src/SovereignTranslate.h"
#import "../src/SovereignCore.h"
#import "../src/SovereignManager.h"
#import "../src/SovereignNote.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWECommentModel, @property NSString *content, *commentID, *commentLanguage; @property BOOL isReplyWithVideo; @property id originAdInfo;)
MODEL(AWEGlobalTranslationContentTranslationInfo, @property NSString *content, *contentID;)
MODEL(AWEContentTranslationModel, @property NSString *contentID, *originalContent, *translatedContent, *sourceLanguage;)
MODEL(AWEUserModel, @property NSString *customID;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property AWEUserModel *author;)

static NSSet *sovNot;
@interface TTKCommentModelUtil : NSObject @end
@implementation TTKCommentModelUtil
+ (NSString *)targetLanguageCode { return @"en"; }
+ (NSSet *)doNotTranslateLanguageCodes { return sovNot; }
@end

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static void pump(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static int number = 700;
static AWECommentModel *say(NSString *text) {
    AWECommentModel *c = [AWECommentModel new];
    c.content = text; c.commentID = @(number++).stringValue;
    return c;
}
static AWEGlobalTranslationContentTranslationInfo *info(AWECommentModel *c, NSString *text) {
    AWEGlobalTranslationContentTranslationInfo *i = [AWEGlobalTranslationContentTranslationInfo new];
    i.contentID = c.commentID; i.content = text ?: c.content;
    return i;
}

int main(void) { @autoreleasepool {
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [NSUserDefaults.standardUserDefaults setObject:@[@"en-US"] forKey:@"AppleLanguages"];
    [SovereignManager registerDefaults];
    [SovereignTranslate install];
    check([SovereignTranslate on], @"on from the start");
    NSString *at = nil;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) if ([[g.rows valueForKey:@"key"] containsObject:@"sov_translate"]) at = g.title;
    check([at isEqual:@"Comments and profiles"], [NSString stringWithFormat:@"the switch is under %@", at]);

    printf("-- which language\n");
    NSArray *said = @[@"es|JAJAJA no puede ser, mi mamá hace exactamente lo mismo 😭😭", @"es|bro se paso de verga con esa edición 🔥", @"es|alguien sabe cómo se llama la canción? pls", @"es|q onda con el perrito del fondo jajaj es todo un personaje",
        @"es|Lo hice con pollo en vez de carne y quedó buenísimo, 10/10", @"es|muuuuy bueno 😍", @"es|@maria.lopez mira esto, somos nosotras el viernes [laughwithtears]", @"de|Alter was geht bei dir ab 😂 ich kann nicht mehr",
        @"de|Hab das gestern nachgekocht, war mega lecker aber viel zu salzig", @"de|Digga der Hund ist einfach mein Spirit Animal", @"de|wie heißt das Lied", @"pt|mano eu tô passando mal de rir kkkkkkkk", @"pt|Gente alguém me explica o contexto pfv",
        @"pt|que vontade de comer isso agora, moro no interior e não acho em lugar nenhum 😩", @"id|anjir ngakak banget wkwkwk 🤣", @"id|kak spill harga sama link nya dong 🙏", @"id|gue udah coba 3x tetep gagal, apa yang salah ya?",
        @"hi|bhai ye toh mere ghar ki kahani hai 😂😂", @"hi|yaar kitna sundar gaya hai, dil jeet liya aapne ❤️", @"hi|mummy ko dikhaya toh bolti hai kaam karle pehle", @"hi|mujhe samajh nahi aaya koi batao please", @"hi|kya baat hai", @"hi|सुंदर",
        @"fr|mdr jsuis morte, le chat il s'en fout complètement 💀", @"tr|abi bu ne ya gülmekten öldüm 😂", @"ar|والله العظيم ضحكت من قلبي 😂 الله يسعدك", @"ja|かわいい", @"ja|これマジで美味しそう、今度作ってみます！", @"ko|귀여워", @"zh-Hans|可爱", @"ru|я так и не понял, он жив вообще? 😅"];
    NSMutableArray *bad = [NSMutableArray array];
    for (NSString *s in said) {
        NSArray *p = [s componentsSeparatedByString:@"|"];
        NSString *l = [SovereignTranslate foreign:p[1]];
        if (![l isEqual:p[0]]) [bad addObject:[NSString stringWithFormat:@"%@ -> %@", p[1], l]];
    }
    check(!bad.count, [NSString stringWithFormat:@"%lu comments in ten languages%@", (unsigned long)said.count, bad.count ? [@", but not " stringByAppendingString:[bad componentsJoinedByString:@"; "]] : @""]);
    NSArray *not = @[@"LMAOOO im deaddd 😭😭", @"no cap this ate fr fr", @"she ate and left no crumbs", @"W rizz bro", @"gyattttt", @"Jordan Baker is him", @"slayyyy queen", @"omg stoppp", @"i cant 💀💀", @"period.", @"HELP THE DOG 😭", @"skibidi ohio sigma",
        @"mama mia that looks good", @"que? lol", @"first", @"aww", @"ngl kinda fire", @"ion even know what to say", @"tyyy ily", @"Sofia Martinez", @"yessirrr", @"pov: ur mom", @"on god", @"la la la la", @"hola from Texas!! love this", @"sksksk and i oop",
        @"Taylor Swift Eras Tour", @"W", @"link?", @"song??", @"im crine", @"chile anyways", @"purrr", @"bet", @"Tokyo drift", @"ayo what", @"nah fr tho", @"Bella ciao", @"tf is dis", @"finna cry rn", @"yall are wild lmaoo", @"omw to buy", @"gm besties",
        @"sheeeesh", @"Ratatouille vibes", @"Kendrick vs Drake", @"wya", @"ts pmo sm icl", @"bro is NOT him 💀", @"Lionel Messi Cristiano Ronaldo", @"@anna @maria @jose", @"😂😂😂", @"", @"10/10", @"jajajaja", @"kkkkk", @"te amo", @"main character energy",
        @"do re mi fa so la ti", @"Bhai is so funny", @"Dolce and Gabbana", @"le sigh", @"Chicago deep dish pizza", @"Minnesota Vikings", @"https://es.wikipedia.org/wiki/Perro", @"RIP grandma", @"Naruto Uzumaki", @"oui oui baguette", @"noooo not the lasagna", @"ate that uppppp",
        @"delulu is the solulu", @"it's giving mother", @"ok boomer", @"bffr rn", @"Ariana Grande", @"sus af", @"yo quiero taco bell lol", @"hes so fineee", @"Louis Vuitton bag", @"Los Angeles California", @"San Francisco Giants"];
    [bad removeAllObjects];
    for (NSString *s in not) if ([SovereignTranslate foreign:s]) [bad addObject:[NSString stringWithFormat:@"%@ -> %@", s, [SovereignTranslate foreign:s]]];
    check(!bad.count, [NSString stringWithFormat:@"%lu that get no button%@", (unsigned long)not.count, bad.count ? [@", except " stringByAppendingString:[bad componentsJoinedByString:@"; "]] : @""]);

    printf("-- under a comment\n");
    AWECommentModel *es = say(@"alguien sabe cómo se llama la canción? @maria [laughwithtears]");
    check(![SovereignTranslate offers:es], @"nothing before the phone has said what it can");
    SovereignTranslate.abilities = @{@"es": @"here", @"de": @"model", @"en": @"here"};
    check([SovereignTranslate offers:es] && ![SovereignTranslate offers:say(@"does anyone know what the song is called")], @"a button under Spanish, none under English");
    check(![SovereignTranslate offers:say(@"abi bu ne ya gülmekten öldüm")], @"none for a language this phone cannot do");
    sovNot = [NSSet setWithObject:@"es"];
    check(![SovereignTranslate offers:es], @"none for one you told TikTok not to translate");
    sovNot = nil;
    AWECommentModel *video = say(@"alguien sabe cómo se llama la canción?"); video.isReplyWithVideo = YES;
    check(![SovereignTranslate offers:video], @"none for a video as an answer");
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"sov_translate"];
    check(![SovereignTranslate offers:es] && ![SovereignTranslate draws], @"none with the switch off");
    __block int asked = 0;
    void (^rest)(NSArray *, NSArray *, id) = ^(NSArray *c, NSArray *i, void (^done)(NSArray *, NSNumber *, NSError *)) {
        asked++;
        NSMutableArray *out = [NSMutableArray array];
        for (AWECommentModel *x in c) { AWEContentTranslationModel *m = [AWEContentTranslationModel new]; m.contentID = x.commentID; m.translatedContent = @"by TikTok"; [out addObject:m]; }
        done(out, @0, nil);
    };
    check(![SovereignTranslate answer:@[es] infos:@[info(es, nil)] to:@"en" rest:rest done:^(NSArray *a, NSNumber *b, NSError *c) {}] && !asked, @"and TikTok asks for itself");
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"sov_translate"];

    printf("-- the answer\n");
    __block NSMutableArray *went = [NSMutableArray array];
    SovereignTranslate.translator = ^(NSString *text, NSString *from, NSString *to, void (^done)(NSString *, NSString *)) {
        [went addObject:[NSString stringWithFormat:@"%@>%@ %@", from, to, text]];
        dispatch_async(dispatch_get_main_queue(), ^{ [text containsString:@"nope"] ? done(nil, @"no") : done([text containsString:@"canción"] ? @"does anyone know what the song is called? @Mary [laugh with tears]" : [@"in English: " stringByAppendingString:text], nil); });
    };
    __block NSArray *got = nil; __block NSError *error = nil;
    void (^done)(NSArray *, NSNumber *, NSError *) = ^(NSArray *a, NSNumber *b, NSError *c) { got = a; error = c; };
    BOOL took = [SovereignTranslate answer:@[es] infos:@[info(es, @"alguien sabe cómo se llama la canción? @maria <no_trans>[laughwithtears]</no_trans>")] to:@"en" rest:rest done:done];
    pump(0.1);
    AWEContentTranslationModel *m = got.firstObject;
    check(took && got.count == 1 && [m.contentID isEqual:es.commentID] && [m.sourceLanguage isEqual:@"es"] && !asked, @"TikTok's list gets its own kind of answer, and nobody was asked");
    check([m.translatedContent isEqual:@"does anyone know what the song is called? @maria [laughwithtears]"], [@"names and TikTok's emoji stay: " stringByAppendingString:m.translatedContent ?: @""]);
    check([went.lastObject hasPrefix:@"es>en alguien"] && ![went.lastObject containsString:@"no_trans"], @"without TikTok's own tags");
    AWECommentModel *turkish = say(@"abi bu ne ya gülmekten öldüm"); turkish.commentLanguage = @"tr";
    AWECommentModel *few = say(@"que lindo"); few.commentLanguage = @"es";
    got = nil;
    [SovereignTranslate answer:@[few, turkish] infos:@[info(few, nil), info(turkish, nil)] to:@"en" rest:rest done:done];
    pump(0.1);
    check(got.count == 2 && asked == 1 && [[got[1] contentID] isEqual:turkish.commentID] && [[got[1] translatedContent] isEqual:@"by TikTok"], @"what this phone cannot do is left to TikTok, and only that");
    check([[got[0] translatedContent] isEqual:@"in English: que lindo"], @"two words, by what TikTok says they are");
    asked = 0;
    check(![SovereignTranslate answer:@[turkish] infos:@[info(turkish, nil)] to:@"en" rest:rest done:done], @"nothing for us: TikTok does it as always");
    AWECommentModel *nope = say(@"nope esto no se puede traducir de ninguna manera");
    got = nil; error = nil;
    [SovereignTranslate answer:@[nope] infos:@[info(nope, nil)] to:@"en" rest:rest done:done];
    pump(0.1);
    check(got && !got.count && !error, @"a translation that fails goes back to the original, without TikTok's \"no network\"");

    printf("-- a whole text\n");
    NSArray *lines = @[@"Hola a todos, hoy les voy a enseñar a hacer una sopa.", @"Primero vamos a picar la cebolla y el ajo.", @"#sopa #receta", @""];
    SovTranslateItem *b = [SovTranslateItem itemFor:lines];
    __block NSArray *now = nil; __block NSMutableArray *titles = [NSMutableArray array];
    __weak SovTranslateItem *weak = b;
    b.onChange = ^(NSArray *l) { now = l; [titles addObject:weak.title]; };
    check(b && [b.title isEqual:@"Translate"] && ![SovTranslateItem itemFor:@[@"Hello everybody, today we make a soup."]], @"a button for Spanish, none for English");
    [went removeAllObjects];
    [b tap]; pump(0.1);
    check([titles.firstObject isEqual:@"1 of 4"] && [b.title isEqual:@"Original"] && b.shows && b.enabled, [@"it counts: " stringByAppendingString:[titles componentsJoinedByString:@", "]]);
    check(now.count == 4 && [now[1] hasPrefix:@"in English: Primero"] && [now[2] isEqual:lines[2]] && went.count == 2, @"line by line; hashtags and empty lines are left alone");
    [b tap]; check([now isEqual:lines] && [b.title isEqual:@"Translate"], @"and back to the original");
    [b tap]; check([now[0] hasPrefix:@"in English"] && went.count == 2, @"and again without asking twice");
    AWEAwemeModel *v = [AWEAwemeModel new]; v.itemID = @"7300000000000000001"; v.descriptionString = @"La sopa de mi abuela, la mejor del mundo #sopa"; v.author = [AWEUserModel new]; v.author.customID = @"abuela";
    SovNoteScreen *note = [[SovNoteScreen alloc] initWithNote:[SovNote noteFor:v lines:@[[SovSaidLine at:1 text:lines[0]], [SovSaidLine at:4 text:lines[1]]]]];
    [note loadViewIfNeeded];
    SovTranslateItem *n = (SovTranslateItem *)note.navigationItem.rightBarButtonItem;
    [n tap]; pump(0.1);
    SovNote *after = [note valueForKey:@"_note"];
    check([after.text containsString:@"in English: La sopa"] && [after.text containsString:@"in English: Primero"] && [after.text containsString:@"tiktok.com/@abuela"] && went.count == 3, @"the note too, with its caption and its link");
    [n tap]; check([[note valueForKey:@"_note"] text] && ![[[note valueForKey:@"_note"] text] containsString:@"in English"], @"and back");

    printf("%s\n", failed ? "FAILED" : "all good");
    return failed != 0;
} }
