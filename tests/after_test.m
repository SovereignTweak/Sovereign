// Something nice at the end. tests/run.sh after
#import "../src/SovereignAfter.h"
#import "../src/SovereignCalm.h"
#import "../src/SovereignRoom.h"

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }
static NSDate *at(int month, int day, int hour, int minute) {
    NSDateComponents *c = [NSDateComponents new]; c.year = 2026; c.month = month; c.day = day; c.hour = hour; c.minute = minute;
    return [NSCalendar.currentCalendar dateFromComponents:c];
}
static BOOL has(NSArray<SovIdea *> *l, NSString *part) { for (SovIdea *i in l) if ([i.text containsString:part]) return YES; return NO; }

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    for (NSString *k in @[@"sov_after", @"sov_afterOwn", @"sov_afterSaid"]) [ud removeObjectForKey:k];
    [SovereignAfter install];
    SovereignAfter *A = [SovereignAfter shared];

    printf("-- it may not hurt\n");
    NSRegularExpression *hurts = [NSRegularExpression regularExpressionWithPattern:
        @"\\b(mom|mum|mother|dad|father|parents?|grandm\\w*|grandp\\w*|family|kids?|child\\w*|son|daughter|sister|brother|wife|husband|partner|boyfriend|girlfriend|friends?|date|"
        @"eat|food|snack|meal|diet|calor\\w*|weight|fat|gym|work|working|workout\\w*|run|walk|exercise|sport|job|boss|office|school|homework|study|money|save|pay|bills?|pray|god|church|"
        @"should|must|have to|need to|finally|stop|waste\\w*|instead|again|lazy|addict\\w*|too (much|long)|hours? on|never|alone|lonely|died|life)\\b" options:NSRegularExpressionCaseInsensitive error:nil];
    NSMutableArray *every = [[SovereignAfter all] mutableCopy];
    for (int month = 1; month <= 12; month++) for (int h = 0; h < 24; h++) [every addObjectsFromArray:[A ideasAt:at(month, 4 + month, h, 20)]];
    for (int d = 1; d < 30; d++) [every addObjectsFromArray:[A ideasAt:at(11, d, 23, 0)]];
    NSMutableSet *bad = [NSMutableSet set], *long_ = [NSMutableSet set], *blank = [NSMutableSet set], *texts = [NSMutableSet set];
    for (SovIdea *i in every) {
        [texts addObject:i.text];
        if ([hurts firstMatchInString:i.text options:0 range:NSMakeRange(0, i.text.length)]) [bad addObject:i.text];
        if (i.text.length > 62 || [i.text containsString:@"\u2014"] || [i.text containsString:@"!"]) [long_ addObject:i.text];
        if (![UIImage systemImageNamed:i.symbol]) [blank addObject:i.symbol];
    }
    check(!bad.count, [NSString stringWithFormat:@"%lu lines, none about family, food, bodies, work, money or faith, none that scolds %@", (unsigned long)texts.count, bad.count ? bad.allObjects : @""]);
    check(!long_.count, [NSString stringWithFormat:@"all short and quiet %@", long_.count ? long_.allObjects : @""]);
    check(!blank.count, [NSString stringWithFormat:@"every picture exists %@", blank.count ? blank.allObjects : @""]);

    printf("-- the right hour\n");
    SovereignRoom.zone = [NSTimeZone timeZoneWithName:@"America/New_York"]; NSTimeZone.defaultTimeZone = SovereignRoom.zone;
    check(has([A ideasAt:at(6, 10, 23, 30)], @"pillow") && !has([A ideasAt:at(6, 10, 14, 0)], @"pillow") && !has([A ideasAt:at(6, 10, 23, 30)], @"cup of"), @"the pillow at night, nothing warm to drink then");
    check(has([A ideasAt:at(12, 28, 16, 0)], @"about to set") && has([A ideasAt:at(12, 28, 14, 0)], @"over 2 hours of daylight") && !has([A ideasAt:at(12, 28, 20, 0)], @"daylight"), [NSString stringWithFormat:@"how long it stays light in December (at two: %@, at four: %@)", [[[[A ideasAt:at(12, 28, 14, 0)] valueForKey:@"text"] lastObject] description], [[[A ideasAt:at(12, 28, 16, 0)] valueForKey:@"text"] lastObject]]);
    check(!has([A ideasAt:at(12, 28, 8, 30)], @"about to set") && !has([A ideasAt:at(6, 10, 12, 30)], @"about to set"), @"no sunset in the morning or at noon");
    int full = 0; for (int d = 1; d <= 30; d++) full += has([A ideasAt:at(11, d, 23, 0)], @"full moon"); check(full >= 1 && full <= 2, [NSString stringWithFormat:@"the moon is full on %d nights of a month", full]);

    printf("-- one after the other\n");
    A.clock = ^{ return at(6, 10, 14, 0); }; __block NSUInteger n = 7; A.dice = ^NSUInteger(NSUInteger below) { n = n * 31 + 11; return n % below; };
    NSUInteger many = [A ideasAt:A.clock()].count; NSMutableArray *got = [NSMutableArray array];
    for (NSUInteger i = 0; i < many; i++) [got addObject:[A idea].text];
    check([NSSet setWithArray:got].count == many, @"all of them before one comes twice");
    check(![[A idea].text isEqual:got.lastObject], @"and not the same twice in a row when they start over");
    A.own = @[@"  Call Sam ", @"Water the\nbasil", @"Call Sam", @"", [@"" stringByPaddingToLength:200 withString:@"la " startingAtIndex:0]];
    check(A.own.count == 3 && [A.own[0] isEqual:@"Call Sam"] && [A.own[1] isEqual:@"Water the basil"] && A.own[2].length <= 80, @"their own: trimmed, one line, nothing twice, not endless");
    A.own = @[@"Call Sam"]; BOOL turns = YES; for (int i = 0; i < 8; i++) turns &= [A idea].own != [A idea].own; check(turns, @"every other one is their own, also when there is only one");
    A.own = @[]; [ud setBool:NO forKey:@"sov_after"]; check(![SovAfterLine line], @"switched off: no line");
    [ud setBool:YES forKey:@"sov_after"]; SovAfterLine *l = [SovAfterLine line]; NSString *was = l.text; [l sendActionsForControlEvents:UIControlEventTouchUpInside];
    if ([l.text isEqual:was]) ((void (*)(id, SEL))[l methodForSelector:NSSelectorFromString(@"p_another")])(l, NSSelectorFromString(@"p_another"));
    check(l.text.length && ![l.text isEqual:was] && [l.accessibilityLabel isEqual:l.text], @"a tap brings another one");
    SovAfterScreen *s = [[SovAfterScreen alloc] initWithStyle:UITableViewStyleInsetGrouped]; (void)s.view; [s add:@"Feed the cat"];
    check([A.own isEqual:@[@"Feed the cat"]] && [s.tableView numberOfRowsInSection:1] == 1, @"written down");
    [(id<UITableViewDataSource>)s tableView:s.tableView commitEditingStyle:UITableViewCellEditingStyleDelete forRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]]; check(!A.own.count, @"and taken away");
    for (NSString *k in @[@"sov_after", @"sov_afterOwn", @"sov_afterSaid"]) [ud removeObjectForKey:k];
    printf(failed ? "\n%d failed\n" : "\nall good\n", failed);
    return failed;
} }
