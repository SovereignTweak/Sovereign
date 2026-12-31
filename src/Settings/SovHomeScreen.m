#import "../SovereignNews.h"
#import "SovHomeScreen.h"
#import "SovHomeAsk.h"
#import "SovHomeAskScreen.h"
#import "SovHomeHealth.h"
#import "SovHomeToday.h"
#import "../SovereignGuard.h"
#import "../SovereignJournal.h"
#import "../SovereignWelcome.h"

@implementation SovHomeScreen {
    UISearchController *_search;
    SovHomeHealth *_health;
}

- (void)viewDidLoad {
    self.title = @"Sovereign";
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    _search = [[UISearchController alloc] initWithSearchResultsController:nil];
    _search.searchResultsUpdater = self;
    _search.obscuresBackgroundDuringPresentation = NO;
    _search.searchBar.placeholder = @"Search settings";
    self.navigationItem.searchController = _search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    [super viewDidLoad];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)search { [self rebuild]; }

- (NSArray *)build {
    NSString *text = [_search.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    return text.length ? [self found:text] : [self home];
}

- (NSArray *)found:(NSString *)text {
    NSMutableArray *all = [NSMutableArray array], *asks = [NSMutableArray array];
    for (NSDictionary *q in [SovHomeAsk search:text]) {
        [asks addObject:@{@"title": q[@"ask"], @"detail": [q[@"now"] length] ? q[@"now"] : q[@"page"], @"push": ^UIViewController *{ return [[SovHomeAskScreen alloc] initWithPage:q[@"page"] at:q[@"ask"]]; }}];
    }
    if (asks.count) [all addObject:@{@"title": @"Questions", @"rows": asks}];
    [all addObjectsFromArray:[SovHomeCatalog search:text]];
    NSMutableArray *screens = [NSMutableArray array];
    for (NSDictionary *r in [self tools]) {
        NSString *hay = [NSString stringWithFormat:@"%@ %@ %@", r[@"title"], r[@"detail"] ?: @"", r[@"was"] ?: @""];
        if ([hay rangeOfString:text options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].length) [screens addObject:r];
    }
    if (screens.count) [all addObject:@{@"title": @"Screens", @"rows": screens}];
    if (!all.count) [all addObject:@{@"rows": @[@{@"title": @"Nothing found", @"detail": @"Try a shorter word, like \"ads\" or \"speed\".", @"glyph": @"magnifyingglass", @"color": UIColor.secondaryLabelColor}]}];
    return all;
}

- (NSArray *)home {
    __weak typeof(self) me = self;
    NSMutableArray *all = [NSMutableArray array];
    if (SovereignGuard.isOff) {
        [all addObjectsFromArray:[self guardSections]];
    } else {
        SovHomeToday *today = [SovHomeToday shared];
        NSMutableDictionary *card = [@{@"cell": sovTodayCard(today)} mutableCopy];
        if (today.total) card[@"push"] = ^UIViewController *{
            return [SovereignJournal isOn] ? [SovJournalBlocked new] : [[SovHomeTodayScreen alloc] initWithToday:today];
        };
        [all addObject:@{@"rows": @[card]}];
    }

    NSMutableArray *attention = [NSMutableArray array];
    SovereignNews *news = SovereignNews.shared;
    SovAnnouncement *note = [SovereignNews on] ? news.announcement : nil;
    if (note) {
        [attention addObject:@{@"title": note.title, @"detail": note.text ?: @"", @"glyph": @"megaphone.fill", @"color": UIColor.systemBlueColor,
            @"action": ^(UIViewController *from) { [news read:note from:from]; [me rebuild]; }}];
    }
    if ([SovereignNews on] && news.newer) {
        [attention addObject:@{@"title": [NSString stringWithFormat:@"Sovereign %@ is available", news.newer], @"detail": news.line ?: @"You can download it from GitHub.",
            @"glyph": @"arrow.down.circle.fill", @"color": UIColor.systemBlueColor, @"action": ^(UIViewController *_) { [news open]; }}];
    }
    NSDictionary *better = SovereignGuard.isOff ? nil : [SovereignWelcome offer];
    if (better) {
        [attention addObject:@{@"title": @"Sovereign has new recommended settings", @"detail": @"Your own settings didn\u2019t change. You can see the differences and switch over any you like.",
            @"glyph": @"sparkles", @"color": UIColor.systemYellowColor, @"push": ^UIViewController *{
                [SovereignWelcome offered];
                return [[SovHomeChangesScreen alloc] initWithName:@"New recommended settings" intro:@"These are the settings new people start with, where yours are different." changes:[SovHomeCatalog changesTo:better] leftAlone:nil];
            }}];
    }
    NSInteger fights = [SovHomeCatalog conflicts].count;
    if (fights) {
        [attention addObject:@{@"title": @"Settings that conflict", @"detail": fights == 1 ? @"Two of your settings work against each other. Choose which one to keep." : [NSString stringWithFormat:@"%ld pairs of settings work against each other. Choose which ones to keep.", (long)fights],
            @"glyph": @"arrow.left.arrow.right.circle.fill", @"color": UIColor.systemOrangeColor, @"push": ^UIViewController *{ return [SovHomeConflictsScreen new]; }}];
    }
    // Only what is in use: a missing piece of something switched off can wait in Health.
    NSInteger hurt = [[self health].broken filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"used == YES"]].count;
    if (hurt) {
        [attention addObject:@{@"title": hurt == 1 ? @"1 thing you use isn\u2019t fully working" : [NSString stringWithFormat:@"%ld things you use aren\u2019t fully working", (long)hurt],
            @"detail": @"TikTok changed something these features need.", @"glyph": @"stethoscope", @"color": UIColor.systemOrangeColor,
            @"push": ^UIViewController *{ return [me healthScreen]; }}];
    }
    if (attention.count) [all addObject:@{@"rows": attention}];

    NSMutableArray *groups = [NSMutableArray array];
    for (SovHomeGroup *g in [SovHomeCatalog groups]) {
        // How it is now says more than what is in there.
        BOOL asks = [SovHomeAsk questionsFor:g.title].count > 0;
        [groups addObject:@{@"title": g.title, @"detail": [SovHomeAsk summaryFor:g.title] ?: g.summary ?: @"", @"symbol": g.symbol, @"color": g.color,
            @"push": ^UIViewController *{ return asks ? [[SovHomeAskScreen alloc] initWithPage:g.title] : [[SovHomeGroupScreen alloc] initWithGroup:g.title]; }}];
    }
    [all addObject:@{@"title": @"Settings", @"rows": groups}];
    [all addObject:@{@"title": @"Tools", @"rows": [self tools]}];
    if (!SovereignGuard.isOff) {
        [all addObject:@{@"rows": @[@{@"title": @"Turn Sovereign off", @"tint": UIColor.systemRedColor, @"action": ^(UIViewController *_) { [me askToTurnOff]; }}],
            @"footer": @"TikTok works as if you didn\u2019t have Sovereign. Your settings are saved, and you can still open this screen."}];
    }
    return all;
}

- (NSArray *)tools {
    __weak typeof(self) me = self;
    return @[
        @{@"title": @"Presets", @"detail": @"Change many settings at once: Recommended, Just the ads, Calm, Private or Everything on.", @"symbol": @"slider.horizontal.3", @"color": UIColor.systemBlueColor, @"push": ^UIViewController *{ return [SovHomePresetsScreen new]; }},
        @{@"title": @"Backup", @"detail": @"Save your settings and rules, restore them or start over.", @"was": @"export import reset", @"symbol": @"externaldrive.fill", @"color": UIColor.systemGreenColor, @"push": ^UIViewController *{ return [SovHomeBackupScreen new]; }},
        @{@"title": @"Health", @"detail": @"Shows what works in this version of TikTok.", @"was": @"broken missing version", @"symbol": @"stethoscope", @"color": UIColor.systemPinkColor, @"push": ^UIViewController *{ return [me healthScreen]; }},
        @{@"title": @"About", @"detail": @"Your version of Sovereign, and who made it.", @"was": @"credits thanks raul saeed bhtiktok", @"symbol": @"heart.fill", @"color": UIColor.systemGrayColor, @"push": ^UIViewController *{ return [SovHomeAboutScreen new]; }},
    ];
}

- (SovHomeHealth *)health { return _health ?: (_health = [SovHomeHealth check]); }
- (UIViewController *)healthScreen {
    _health = nil;   // look again: reads fail one by one as the app is used
    return [[SovHomeHealthScreen alloc] initWithHealth:[self health]];
}

#pragma mark - Off

- (void)askToTurnOff {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Turn Sovereign off?"
        message:@"Ads and everything else come back until you turn Sovereign back on here." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Turn off" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [SovereignGuard turnOff]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (NSArray *)guardSections {
    BOOL itself = SovereignGuard.turnedItselfOff;
    NSDictionary *good = SovereignGuard.lastGoodSettings;
    // Only what a switch shows: a button that moved did not close TikTok.
    NSArray<SovHomeChange *> *back = itself && good ? [[SovHomeCatalog changesTo:good] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"title != nil"]] : @[];
    NSMutableArray *rows = [NSMutableArray array];
    [rows addObject:@{@"title": @"Sovereign is off", @"glyph": @"shield.slash.fill", @"color": UIColor.systemOrangeColor,
        @"detail": !itself ? @"You turned Sovereign off. TikTok is running without it."
            : back.count ? @"TikTok crashed twice while it was opening. Here\u2019s what you changed since it last worked."
            : @"TikTok crashed twice while it was opening. You haven\u2019t changed any settings since it last worked, so the problem may be TikTok itself."}];
    if (back.count) {
        [rows addObject:@{@"title": @"Undo my changes and turn Sovereign back on", @"tint": UIColor.systemBlueColor, @"action": ^(UIViewController *_) {
            [SovHomeCatalog apply:back named:@"Goes back to your settings from the last time TikTok worked"];
            [SovereignGuard turnOn];
        }}];
    }
    [rows addObject:@{@"title": back.count ? @"Turn Sovereign on anyway" : @"Turn Sovereign on", @"tint": UIColor.systemBlueColor, @"action": ^(UIViewController *_) { [SovereignGuard turnOn]; }}];
    NSMutableArray *all = [@[@{@"rows": rows, @"footer": itself ? @"If TikTok crashes twice again, Sovereign turns itself off again." : @"Lock TikTok is off, too."}] mutableCopy];
    if (back.count) {
        NSMutableArray *list = [NSMutableArray array];
        for (SovHomeChange *c in back) {
            // The change is written as the way back, so what happened is the opposite.
            [list addObject:@{@"title": c.title, @"value": c.turnsOn ? @"Turned off" : c.turnsOff ? @"Turned on" : @"Changed"}];
        }
        [all addObject:@{@"title": @"Changed since it last worked", @"rows": list}];
    }
    return all;
}
@end
