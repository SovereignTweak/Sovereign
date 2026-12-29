// Sample data for the rules screens.
#import "../src/SovereignRules.h"
#import "../src/SovereignLens.h"

@interface SovLessController : UITableViewController
- (instancetype)initWithModel:(id)model;
@end
@interface SovRulesController : UITableViewController
@property (nonatomic) NSInteger page;
@end
@interface NSObject (SovRefresh)
- (void)refresh;
@end
@interface SovRuleEditController : UITableViewController
- (instancetype)initWithRule:(SovRule *)rule;
@end
@interface SovLanguagesController : UITableViewController @end

static NSDictionary *sovSampleVideo(NSInteger follows) {
    static NSMutableArray *keep;   // the sheet holds the video weakly
    if (!keep) keep = [NSMutableArray array];
    NSDictionary *v = @{@"itemID": @"7412", @"descriptionString": @"3am ramen hack you need, trust the crispy egg #ramen #noodles #mukbang #lateNightEats #fyp #viral",
        @"descriptionLanguage": @"en", @"createTime": @(NSDate.date.timeIntervalSince1970 - 7200),
        @"author": @{@"customID": @"noodle.nook", @"nickname": @"Noodle Nook", @"userID": @"11", @"followStatus": @(follows)},
        @"music": @{@"musicID": @"900", @"musicName": @"Midnight Kitchen", @"authorName": @"Lo Fi Pantry"}, @"textExtras": @[]};
    [keep addObject:v];
    return v;
}
static void sovSampleRules(void) {
    [SovereignRules registerDefaults];
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
    SovereignRules *R = SovereignRules.shared;
    [R remove:R.rules saying:nil];
    double now = NSDate.date.timeIntervalSince1970;
    NSMutableArray *rules = [NSMutableArray array];
    NSMutableDictionary *hidden = [NSMutableDictionary dictionary];
    for (NSArray *s in @[@[@"@deal.dungeon", @0, @184], @[@"@sigma.mindset", @(now + 5 * 86400), @12], @[@"#fitcheck", @(now + 3 * 86400), @31],
                         @[@"#grwm", @0, @77], @[@"giveaway", @0, @9], @[@"pricing mistake", @(now + 86400), @0], @[@"politics", @0, @46], @[@"#haul", @(now - 86400), @20]]) {
        SovRule *r = [SovRule ruleFromText:s[0]];
        r.expires = [s[1] doubleValue];
        r.created = now - rules.count * 90000;
        r.quietOnly = [s[0] isEqual:@"politics"];
        if ([s[2] intValue]) hidden[r.ruleID] = @[s[2], @(now - 4000)];
        [rules addObject:r];
    }
    for (SovRule *r in [SovereignRules suggestionsForModel:sovSampleVideo(0)]) {
        if (r.kind != SovRuleSimilar && r.kind != SovRuleSound) continue;
        r.created = now - 6e5;
        hidden[r.ruleID] = @[@(r.kind * 2), @(now - 9000)];
        [rules addObject:r];
    }
    hidden[@"old"] = @[@214, @(now)];
    [R add:rules saying:nil];
    [R setValue:hidden forKey:@"hidden"];
    [R setValue:@603 forKey:@"hiddenTotal"];
}
static UIViewController *sovSheet(UIViewController *root, BOOL half) {
    UINavigationController *n = [[NSClassFromString(@"SovRulesNav") alloc] initWithRootViewController:root];
    if (half) {
        n.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        n.sheetPresentationController.prefersGrabberVisible = YES;
        sovHalfSheet(n);
    }
    return n;
}

@implementation SovLessController (SovPreview)
+ (UIViewController *)sovPreview {
    sovSampleRules();
    NSDictionary *video = sovSampleVideo(0);
    [SovereignRules.shared remove:SovereignRules.shared.rules saying:nil];
    for (SovRule *r in [SovereignRules suggestionsForModel:video]) {
        if (![@[@"@noodle.nook", @"#mukbang"] containsObject:r.label]) continue;
        r.expires = NSDate.date.timeIntervalSince1970 + 7 * 86400;
        [SovereignRules.shared add:@[r] saying:@"Muted"];
    }
    return sovSheet([[SovLessController alloc] initWithModel:video], YES);
}
@end
@interface SovLessTall : NSObject @end
@implementation SovLessTall
+ (UIViewController *)sovPreview {
    sovSampleRules();
    [NSUserDefaults.standardUserDefaults setDouble:NSDate.date.timeIntervalSince1970 + 3600 forKey:@"sov_rulesPausedUntil"];
    [SovereignRules.shared add:@[[SovRule ruleFromText:@"#mukbang"], [SovRule ruleFromText:@"crispy"]] saying:nil];
    return sovSheet([[SovLessController alloc] initWithModel:sovSampleVideo(1)], NO);
}
@end
@implementation SovRulesController (SovPreview)
+ (UIViewController *)sovPreview {
    sovSampleRules();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3e8), dispatch_get_main_queue(), ^{
        [SovereignRules.shared remove:@[SovereignRules.shared.rules[3]] saying:@"Deleted #grwm"];
    });
    return sovSheet([SovRulesController new], NO);
}
@end
@interface SovRulesEmpty : NSObject @end
@implementation SovRulesEmpty
+ (UIViewController *)sovPreview {
    sovSampleRules();
    SovereignRules *R = SovereignRules.shared;
    [R remove:R.rules saying:nil];
    [R setValue:@0 forKey:@"hiddenTotal"];
    [NSUserDefaults.standardUserDefaults setObject:@"giveaway, free iphone" forKey:@"sov_kw_block"];
    return sovSheet([SovRulesController new], NO);
}
@end
// A thousand rules, with the search bar.
@interface SovRulesMany : NSObject @end
@implementation SovRulesMany
+ (UIViewController *)sovPreview {
    sovSampleRules();
    NSMutableArray *rules = [NSMutableArray array];
    for (int i = 0; i < 1000; i++) [rules addObject:[SovRule ruleFromText:[NSString stringWithFormat:@"%@sample%d", @[@"@", @"#", @""][i % 3], i]]];
    [SovereignRules.shared add:rules saying:@"Imported 1,000 new rules"];
    double t = CACurrentMediaTime();
    SovRulesController *c = [SovRulesController new];
    UIViewController *n = sovSheet(c, NO);
    [c loadViewIfNeeded];
    [c.tableView layoutIfNeeded];
    NSLog(@"[Sovereign] rules screen with 1000 rules: %.0f ms", (CACurrentMediaTime() - t) * 1000);
    return n;
}
@end
@interface SovFilters : NSObject @end
@implementation SovFilters
+ (UIViewController *)sovPreview {
    sovSampleRules();
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d setBool:YES forKey:@"sov_rulesQuiet"];
    [d setDouble:15552000 forKey:@"sov_rulesMaxAge"];
    [d setObject:@[@"en", @"hi"] forKey:@"sov_rulesLanguages"];
    [d setInteger:0x3e forKey:@"sov_rulesQuietDays"];
    SovRulesController *c = [SovRulesController new];
    c.page = 1;
    return sovSheet(c, NO);
}
@end
@implementation SovRuleEditController (SovPreview)
+ (UIViewController *)sovPreview {
    sovSampleRules();
    SovRule *r = [SovereignRules.shared ruleLike:[SovRule ruleFromText:@"#fitcheck"]];
    return sovSheet([[SovRuleEditController alloc] initWithRule:r], NO);
}
@end
@implementation SovLanguagesController (SovPreview)
+ (UIViewController *)sovPreview {
    sovSampleRules();
    [NSUserDefaults.standardUserDefaults setObject:@[@"en", @"hi"] forKey:@"sov_rulesLanguages"];
    return sovSheet([SovLanguagesController new], NO);
}
@end
// The sheet with the text size turned all the way up.
@interface SovLessBigText : NSObject @end
@implementation SovLessBigText
+ (UIViewController *)sovPreview {
    sovSampleRules();
    UIViewController *n = sovSheet([[SovLessController alloc] initWithModel:sovSampleVideo(0)], NO);
    n.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return n;
}
@end

// Presses the buttons: finds a row by its title, taps or swipes it, and checks the
// store. The result is what the screenshot shows.
@interface SovRulesPress : NSObject @end
@implementation SovRulesPress
static NSMutableString *out;
static void ok(BOOL yes, NSString *what) { [out appendFormat:@"%@  %@\n", yes ? @"ok" : @"FAIL", what]; }
static NSString *titleOf(UITableViewCell *c) {
    if (![c.contentConfiguration isKindOfClass:UIListContentConfiguration.class]) return nil;
    UIListContentConfiguration *k = (UIListContentConfiguration *)c.contentConfiguration;
    return k.text ?: k.attributedText.string;
}
static NSIndexPath *find(UITableViewController *c, NSString *title) {
    UITableView *t = c.tableView;
    for (NSInteger s = 0; s < [c numberOfSectionsInTableView:t]; s++) for (NSInteger r = 0; r < [c tableView:t numberOfRowsInSection:s]; r++) {
        NSIndexPath *p = [NSIndexPath indexPathForRow:r inSection:s];
        if ([titleOf([c tableView:t cellForRowAtIndexPath:p]) isEqual:title]) return p;
    }
    return nil;
}
static UITableViewCell *cellFor(UITableViewController *c, NSString *title) { NSIndexPath *p = find(c, title); return p ? [c tableView:c.tableView cellForRowAtIndexPath:p] : nil; }
static void tap(UITableViewController *c, NSString *title) {
    NSIndexPath *p = find(c, title);
    if (!p) { ok(NO, [@"no row " stringByAppendingString:title]); return; }
    [c tableView:c.tableView didSelectRowAtIndexPath:p];
}
static id inside(UIView *v, Class k, NSString *label) {
    if ([v isKindOfClass:k] && (!label || [v.accessibilityLabel isEqual:label])) return v;
    for (UIView *s in v.subviews) { id f = inside(s, k, label); if (f) return f; }
    return nil;
}
// Asks the data source, because a table with no window draws no cells.
static id onScreen(UITableViewController *c, Class k, NSString *label) {
    UITableView *t = c.tableView;
    for (NSInteger s = 0; s < [c numberOfSectionsInTableView:t]; s++) for (NSInteger r = 0; r < [c tableView:t numberOfRowsInSection:s]; r++) {
        id v = inside([c tableView:t cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:s]], k, label);
        if (v) return v;
    }
    ok(NO, [@"not there: " stringByAppendingString:label]);
    return nil;
}
static void pill(UITableViewController *c, NSString *label) { [onScreen(c, UIButton.class, label) sendActionsForControlEvents:UIControlEventTouchUpInside]; }
static void flip(UITableViewController *c, NSString *title) {
    UISwitch *s = (UISwitch *)cellFor(c, title).accessoryView;
    s.on = !s.on;
    [s sendActionsForControlEvents:UIControlEventValueChanged];
}
+ (UIViewController *)sovPreview {
    out = [NSMutableString string];
    sovSampleRules();
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    SovereignRules *R = SovereignRules.shared;
    [R remove:R.rules saying:nil];
    NSDictionary *video = sovSampleVideo(0);
    double week = NSDate.date.timeIntervalSince1970 + 7 * 86400;

    SovLessController *less = [[SovLessController alloc] initWithModel:video];
    UINavigationController *nav = (UINavigationController *)sovSheet(less, NO);
    nav.view.frame = CGRectMake(0, 0, 390, 760);
    [less loadViewIfNeeded];
    [less.tableView layoutIfNeeded];
    tap(less, @"@noodle.nook");
    ok(R.rules.count == 1 && fabs(R.rules[0].expires - week) < 5, @"Mute adds a rule for a week");
    pill(less, @"#ramen");
    ok(R.rules.count == 2, @"a hashtag pill adds one");
    UISegmentedControl *span = onScreen(less, UISegmentedControl.class, @"Mute for");
    span.selectedSegmentIndex = 2;
    [span sendActionsForControlEvents:UIControlEventValueChanged];
    ok(R.rules[0].expires == 0 && R.rules[1].expires == 0, @"For good changes both");
    pill(less, @"#ramen");
    tap(less, @"@noodle.nook");
    ok(R.rules.count == 0, @"a second tap undoes each");
    tap(less, @"Videos like this one");
    ok(R.rules.count == 1 && [R hitForModel:video], @"Videos like this one matches its own video");

    SovRulesController *all = [SovRulesController new];
    [nav pushViewController:all animated:NO];
    [all loadViewIfNeeded];
    [R add:@[[SovRule ruleFromText:@"#grwm"]] saying:@"x"];
    NSIndexPath *p = find(all, @"#grwm");
    UIContextualAction *del = [all tableView:all.tableView trailingSwipeActionsConfigurationForRowAtIndexPath:p].actions.firstObject;
    del.handler(del, all.view, ^(BOOL done) {});
    ok(R.rules.count == 1 && [R.undoTitle isEqual:@"Deleted #grwm"], @"swipe deletes");
    [R undo];
    ok(find(all, @"#grwm") != nil, @"undo brings the row back");
    tap(all, @"#grwm");
    SovRuleEditController *edit = (SovRuleEditController *)nav.topViewController;
    [edit loadViewIfNeeded];
    tap(edit, @"A day from now");
    flip(edit, @"Only in quiet hours");
    SovRule *r = [R ruleLike:[SovRule ruleFromText:@"#grwm"]];
    ok(r.quietOnly && r.expires > 0 && r.expires < week, @"the editor changes length and quiet hours");
    UIDatePicker *date = (UIDatePicker *)cellFor(edit, @"Ends").accessoryView;
    date.date = [NSDate dateWithTimeIntervalSince1970:week + 86400];
    [date sendActionsForControlEvents:UIControlEventValueChanged];
    [date sendActionsForControlEvents:UIControlEventEditingDidEnd];
    ok([R ruleLike:r].expires > week, @"and takes a date");
    tap(edit, @"Delete rule");
    ok([R ruleLike:r] == nil, @"and deletes");

    [d setObject:@"giveaway" forKey:@"sov_kw_block"];
    UISegmentedControl *pages = onScreen(all, UISegmentedControl.class, @"Show");
    pages.selectedSegmentIndex = 1;
    [pages sendActionsForControlEvents:UIControlEventValueChanged];
    ok(find(all, @"Never block people I follow") && !find(all, @"Starts"), @"the filters page opens");
    flip(all, @"Never block people I follow");
    flip(all, @"Quiet hours");
    ok(![d boolForKey:@"sov_rulesKeepFollowed"] && [d boolForKey:@"sov_rulesQuiet"], @"its switches save");
    [(id)all refresh];
    UIDatePicker *starts = (UIDatePicker *)cellFor(all, @"Starts").accessoryView;
    starts.date = [NSCalendar.currentCalendar dateBySettingHour:21 minute:30 second:0 ofDate:NSDate.date options:0];
    [starts sendActionsForControlEvents:UIControlEventValueChanged];
    ok([d integerForKey:@"sov_rulesQuietStart"] == 1290, @"quiet hours start at 21:30");
    SovLanguagesController *lang = [SovLanguagesController new];
    [lang loadViewIfNeeded];
    tap(lang, @"English"); tap(lang, @"Hindi"); tap(lang, @"English");
    ok([[d arrayForKey:@"sov_rulesLanguages"] isEqual:@[@"hi"]], @"languages toggle");
    tap(lang, @"Any language");
    ok(![d arrayForKey:@"sov_rulesLanguages"].count, @"and clear");

    [R flush];
    NSLog(@"[Sovereign] press: %@", [out containsString:@"FAIL"] ? out : @"all good");
    UIViewController *show = [UIViewController new];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(20, 90, 360, 600)];
    l.numberOfLines = 0;
    l.text = out;
    show.view.backgroundColor = UIColor.systemBackgroundColor;
    [show.view addSubview:l];
    return show;
}
@end
