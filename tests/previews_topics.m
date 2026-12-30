// Sample data for rules by topic and by time of day.
#import "../src/SovereignLens.h"
#import "../src/SovereignTopics.h"

@interface SovLessController : UITableViewController
- (instancetype)initWithModel:(id)model;
@end
@interface SovRulesController : UITableViewController @end
@interface SovRuleEditController : UITableViewController
- (instancetype)initWithRule:(SovRule *)rule;
@end

static double soon(double days) { return NSDate.date.timeIntervalSince1970 + days * 86400; }
static NSDictionary *topicVideo(void) {
    static NSDictionary *v;
    if (!v) v = @{@"itemID": @"7412", @"descriptionString": @"the city council meeting got out of hand again, watch to the end #localnews #fyp",
        @"descriptionLanguage": @"en", @"createTime": @(soon(-0.1)), @"video": @{@"interestSelectionTags": @[@"Current Affairs", @"Comedy", @"Funny", @"Memes"]},
        @"author": @{@"customID": @"town.hall.tapes", @"nickname": @"Town Hall Tapes", @"userID": @"11", @"followStatus": @0},
        @"music": @{@"musicID": @"900", @"musicName": @"original sound", @"authorName": @"Town Hall Tapes"}, @"textExtras": @[]};
    return v;
}
static SovRule *topic(NSString *name, NSInteger every, double days) {
    SovRule *r = [SovRule topic:name];
    r.every = every;
    r.expires = days ? soon(days) : 0;
    return r;
}
static SovRule *hours(SovRule *r, NSInteger from, NSInteger to, NSInteger days) { r.timed = YES; r.starts = from; r.ends = to; r.days = days; return r; }
static SovereignRules *clean(NSArray<SovRule *> *rules) {
    [SovereignRules registerDefaults];
    [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
    SovereignRules *R = SovereignRules.shared;
    [R remove:R.rules saying:nil];
    [R add:rules saying:nil];
    NSMutableDictionary *hidden = [NSMutableDictionary dictionary];
    for (SovRule *r in rules) hidden[r.ruleID] = @[@(r.label.length * 7), @(soon(-0.05))];
    [R setValue:hidden forKey:@"hidden"];
    [R setValue:@412 forKey:@"hiddenTotal"];
    return R;
}
static NSArray<SovRule *> *some(void) {
    return @[topic(@"Comedy", 5, 0), hours(topic(@"Current Affairs", 0, 0), 1320, 420, 127), topic(@"Beauty & Style", 2, 4), topic(@"Pranks", 0, 0),
             hours([SovRule ruleFromText:@"#gymtok"], 540, 1020, 0x3e), [SovRule ruleFromText:@"giveaway"], [SovRule ruleFromText:@"@deal.dungeon"]];
}
static SovTopicsSeen *seen(void) {
    return [SovTopicsSeen from:@[@[NSNull.null, @268], @[@"Comedy\nFunny\nMemes", @211], @[@"Comedy", @97], @[@"Current Affairs", @84], @[@"Science & Education\nLearning", @61],
        @[@"Food & Drink", @58], @[@"Animals", @47], @[@"Music\nPerformance", @40], @[@"Beauty & Style", @22], @[@"Travel", @9], @[@"Outdoors", @1]]];
}
static UIViewController *sheet(UIViewController *root, BOOL half) {
    UINavigationController *n = [[NSClassFromString(@"SovRulesNav") alloc] initWithRootViewController:root];
    if (half) {
        n.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        n.sheetPresentationController.prefersGrabberVisible = YES;
        sovHalfSheet(n);
    }
    return n;
}

@interface SovLessTopics : NSObject @end
@implementation SovLessTopics
+ (UIViewController *)sovPreview { clean(@[]); return sheet([[SovLessController alloc] initWithModel:topicVideo()], YES); }
@end
@interface SovLessTopicsTall : NSObject @end
@implementation SovLessTopicsTall
+ (UIViewController *)sovPreview {
    clean(@[topic(@"Comedy", 10, 7), hours(topic(@"Current Affairs", 0, 0), 1320, 420, 127), topic(@"Memes", 0, 7)]);
    return sheet([[SovLessController alloc] initWithModel:topicVideo()], NO);
}
@end
@implementation SovTopicsController (SovPreview)
+ (UIViewController *)sovPreview { clean([some() arrayByAddingObject:topic(@"True Crime", 0, 0)]); return sheet([[SovTopicsController alloc] initWithSeen:seen()], NO); }
@end
@interface SovTopicsEmpty : NSObject @end
@implementation SovTopicsEmpty
+ (UIViewController *)sovPreview { clean(@[]); return sheet([[SovTopicsController alloc] initWithSeen:[SovTopicsSeen from:@[]]], NO); }
@end
// Typing one that has not come by, with most of the feed muted.
@interface SovTopicsTyped : NSObject @end
@implementation SovTopicsTyped
+ (UIViewController *)sovPreview {
    clean(@[topic(@"Comedy", 0, 0), topic(@"Current Affairs", 0, 0), topic(@"Food & Drink", 0, 0)]);
    SovTopicsController *c = [[SovTopicsController alloc] initWithSeen:seen()];
    UIViewController *n = sheet(c, NO);
    [c loadViewIfNeeded];
    c.navigationItem.searchController.searchBar.text = @"an";
    [c performSelector:@selector(refresh)];
    return n;
}
@end
@interface SovTopicsMuted : NSObject @end
@implementation SovTopicsMuted
+ (UIViewController *)sovPreview {
    clean(@[topic(@"Comedy", 0, 0), topic(@"Current Affairs", 0, 0), topic(@"Food & Drink", 0, 0)]);
    SovTopicsController *c = [[SovTopicsController alloc] initWithSeen:seen()];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3e8), dispatch_get_main_queue(), ^{ [c.tableView setContentOffset:CGPointMake(0, 600) animated:NO]; });
    return sheet(c, NO);
}
@end
@interface SovTopicsBig : NSObject @end
@implementation SovTopicsBig
+ (UIViewController *)sovPreview {
    clean(some());
    UIViewController *n = sheet([[SovTopicsController alloc] initWithSeen:seen()], NO);
    n.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    return n;
}
@end
@interface SovTopicEdit : NSObject @end
@implementation SovTopicEdit
+ (UIViewController *)sovPreview {
    SovRule *r = hours(topic(@"Current Affairs", 5, 0), 1320, 420, 0x3e);
    clean(@[r]);
    return sheet([[SovRuleEditController alloc] initWithRule:r], NO);
}
@end
@interface SovRulesTopics : NSObject @end
@implementation SovRulesTopics
+ (UIViewController *)sovPreview { clean(some()); return sheet([SovRulesController new], NO); }
@end
@interface SovRulesFirst : NSObject @end
@implementation SovRulesFirst
+ (UIViewController *)sovPreview { clean(@[]); [SovereignRules.shared setValue:@0 forKey:@"hiddenTotal"]; return sheet([SovRulesController new], NO); }
@end

// Presses the buttons and checks the store. The result is what the picture shows.
@interface SovTopicsPress : NSObject @end
@implementation SovTopicsPress
static NSMutableString *said;
static void ok(BOOL yes, NSString *what) { [said appendFormat:@"%@  %@\n", yes ? @"ok" : @"FAIL", what]; }
static void cells(UITableViewController *c, void (^each)(UITableViewCell *, NSIndexPath *)) {
    for (NSInteger s = 0; s < [c numberOfSectionsInTableView:c.tableView]; s++) for (NSInteger r = 0; r < [c tableView:c.tableView numberOfRowsInSection:s]; r++) {
        NSIndexPath *p = [NSIndexPath indexPathForRow:r inSection:s];
        each([c tableView:c.tableView cellForRowAtIndexPath:p], p);
    }
}
static NSString *titleOf(UITableViewCell *c) {
    if (![c.contentConfiguration isKindOfClass:UIListContentConfiguration.class]) return nil;
    UIListContentConfiguration *k = (UIListContentConfiguration *)c.contentConfiguration;
    return k.text ?: k.attributedText.string;
}
static UITableViewCell *cell(UITableViewController *c, NSString *title) {
    __block UITableViewCell *found = nil;
    cells(c, ^(UITableViewCell *x, NSIndexPath *p) { if (!found && [titleOf(x) isEqual:title]) found = x; });
    return found;
}
static void tap(UITableViewController *c, NSString *title) {
    __block NSIndexPath *at = nil;
    cells(c, ^(UITableViewCell *x, NSIndexPath *p) { if (!at && [titleOf(x) isEqual:title]) at = p; });
    if (at) [c tableView:c.tableView didSelectRowAtIndexPath:at]; else ok(NO, [@"no row " stringByAppendingString:title]);
}
static UIButton *button(UIView *v, NSString *label) {
    if ([v isKindOfClass:UIButton.class] && [v.accessibilityLabel isEqual:label]) return (UIButton *)v;
    for (UIView *s in v.subviews) { UIButton *b = button(s, label); if (b) return b; }
    return nil;
}
static UIButton *anywhere(UITableViewController *c, NSString *label) {
    __block UIButton *b = nil;
    cells(c, ^(UITableViewCell *x, NSIndexPath *p) { b = b ?: button(x, label); });
    return b;
}
static void pick(UIButton *b, NSString *title) {
    for (UIMenu *g in b.menu.children) for (UIAction *a in g.children) if ([a.title hasPrefix:title]) { [a performWithSender:nil target:nil]; return; }
    ok(NO, [@"not in the menu: " stringByAppendingString:title]);
}
static void setTime(UITableViewController *c, NSString *title, NSInteger h, NSInteger m) {
    UIDatePicker *p = (UIDatePicker *)cell(c, title).accessoryView;
    p.date = [NSCalendar.currentCalendar dateBySettingHour:h minute:m second:0 ofDate:NSDate.date options:0];
    [p sendActionsForControlEvents:UIControlEventValueChanged];
    [p sendActionsForControlEvents:UIControlEventEditingDidEnd];
}
static void flip(UITableViewController *c, NSString *title) {
    UISwitch *s = (UISwitch *)cell(c, title).accessoryView;
    s.on = !s.on;
    [s sendActionsForControlEvents:UIControlEventValueChanged];
}
+ (UIViewController *)sovPreview {
    said = [NSMutableString string];
    SovereignRules *R = clean(@[]);
    SovLessController *less = [[SovLessController alloc] initWithModel:topicVideo()];
    UINavigationController *nav = (UINavigationController *)sheet(less, NO);
    nav.view.frame = CGRectMake(0, 0, 390, 760);
    [less loadViewIfNeeded];
    pick(anywhere(less, @"Comedy"), @"At most 1 in 10");
    SovRule *r = [R ruleLike:[SovRule topic:@"Comedy"]];
    ok(r.every == 10 && fabs(r.expires - soon(7)) < 5, @"a pill in the sheet: 1 in 10 for a week");
    UIButton *b = anywhere(less, @"Comedy: 1 in 10");
    ok(b.selected && b.showsMenuAsPrimaryAction, @"it lights up and says so");
    pick(b, @"Mute from");
    ok([R ruleLike:r].timed && anywhere(less, [@"Comedy: " stringByAppendingString:sovRuleHours([R ruleLike:r])]) != nil, @"changed to muted at night");
    UISegmentedControl *span = nil;
    for (UIView *v in [less tableView:less.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]].contentView.subviews) if ([v isKindOfClass:UISegmentedControl.class]) span = (id)v;
    span.selectedSegmentIndex = 2;
    [span sendActionsForControlEvents:UIControlEventValueChanged];
    ok([R ruleLike:r].expires == 0, @"For good changes it too");
    pick(anywhere(less, [@"Comedy: " stringByAppendingString:sovRuleHours([R ruleLike:r])]), @"The usual amount");
    ok(!R.rules.count && anywhere(less, @"Comedy"), @"and as usual again");

    SovTopicsController *all = [[SovTopicsController alloc] initWithSeen:seen()];
    [nav pushViewController:all animated:NO];
    [all loadViewIfNeeded];
    pick(anywhere(all, @"Animals"), @"Never two");
    ok([R ruleLike:[SovRule topic:@"Animals"]].every == 2 && [anywhere(all, @"Animals").accessibilityValue hasPrefix:@"Never two in a row"], @"the list sets one and shows it");
    all.navigationItem.searchController.searchBar.text = @"True Crime";
    [all performSelector:@selector(refresh)];
    pick(anywhere(all, @"True Crime"), @"Mute");
    ok([R ruleLike:[SovRule topic:@"true crime"]] != nil, @"a typed one works");
    all.navigationItem.searchController.searchBar.text = @"";
    [all performSelector:@selector(refresh)];
    ok(anywhere(all, @"True Crime") != nil, @"and stays in the list");

    SovRulesController *rules = [SovRulesController new];
    [nav pushViewController:rules animated:NO];
    [rules loadViewIfNeeded];
    tap(rules, @"Animals");
    UITableViewController *edit = (UITableViewController *)nav.topViewController;
    [edit loadViewIfNeeded];
    tap(edit, @"At most 1 in 20");
    ok(!cell(edit, @"Starts"), @"no hours yet");
    flip(edit, @"Only at certain times");
    setTime(edit, @"Starts", 23, 30);
    setTime(edit, @"Ends", 6, 15);
    [anywhere(edit, NSCalendar.currentCalendar.standaloneWeekdaySymbols[0]) sendActionsForControlEvents:UIControlEventTouchUpInside];
    SovRule *a = [R ruleLike:[SovRule topic:@"Animals"]];
    ok(a.every == 20 && a.timed && a.starts == 1410 && a.ends == 375 && a.days == 126, @"the editor: 1 in 20, 23:30 to 06:15, not on Sunday");
    flip(edit, @"Only in quiet hours");
    a = [R ruleLike:a];
    ok(a.quietOnly && !a.timed, @"quiet hours instead of its own");
    flip(edit, @"Only at certain times");
    a = [R ruleLike:a];
    ok(!a.quietOnly && a.timed && a.starts == 1410, @"and back, with its hours");
    tap(edit, @"Don\u2019t show me any");
    ok(![R ruleLike:a].every, @"muted");
    tap(edit, @"Delete rule");
    ok(![R ruleLike:a], @"deleted");
    [R flush];
    NSLog(@"[Sovereign] press: %@", [said containsString:@"FAIL"] ? said : @"all good");
    UIViewController *show = [UIViewController new];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(20, 90, 360, 640)];
    l.numberOfLines = 0;
    l.text = said;
    show.view.backgroundColor = UIColor.systemBackgroundColor;
    [show.view addSubview:l];
    return show;
}
@end
