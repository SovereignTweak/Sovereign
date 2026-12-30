#import "SovereignAfter.h"
#import "SovereignWeather.h"
#import "SovereignCore.h"
#import "SovereignManager.h"
#import "SovereignRoom.h"

static NSString *const kOn = @"sov_after", *const kOwn = @"sov_afterOwn", *const kSaid = @"sov_afterSaid";
static const NSUInteger kMost = 20, kLong = 80;

typedef NS_OPTIONS(NSInteger, SovPartOfDay) { SovMorning = 1, SovDay = 2, SovEvening = 4, SovNight = 8, SovAnyTime = 15 };

@implementation SovIdea
+ (instancetype)idea:(NSString *)text symbol:(NSString *)symbol own:(BOOL)own { SovIdea *i = [self new]; i->_text = [text copy]; i->_symbol = [symbol copy]; i->_own = own; return i; }
@end

@implementation SovereignAfter

+ (instancetype)shared { static SovereignAfter *me; static dispatch_once_t once; dispatch_once(&once, ^{ me = [self new]; }); return me; }
- (instancetype)init {
    if ((self = [super init])) { _clock = ^{ return [NSDate date]; }; _dice = ^NSUInteger(NSUInteger below) { return arc4random_uniform((uint32_t)below); }; }
    return self;
}
+ (BOOL)on { return [SovereignManager on:kOn]; }
+ (void)install { [NSUserDefaults.standardUserDefaults registerDefaults:@{kOn: @YES}]; }

+ (NSArray<NSDictionary *> *)rows {
    return @[
        @{@"key": kOn, @"title": @"Suggest something else to do", @"detail": @"When your feed stops, the card has one small idea for what to do next. Tap it to get another idea.", @"was": @"kind nudge suggestion idea instead do something else"},
        @{@"title": @"Your own ideas", @"detail": @"Write your own, like \u201CCall Sam\u201D or \u201CWater the basil.\u201D", @"needs": kOn, @"was": @"mom dad friend custom reminder",
          @"value": ^NSString * { NSUInteger n = SovereignAfter.shared.own.count; return n ? @(n).stringValue : nil; }, @"action": ^(UIViewController *from) { [SovAfterScreen presentFrom:from]; }},
    ];
}

// When, symbol, text.
static NSArray<NSArray *> *sovLines(void) {
    return @[
        @[@(SovAnyTime), @"bubble.left", @"Text someone you like. Anything works."],
        @[@(SovAnyTime), @"drop", @"A glass of water would be nice right now."],
        @[@(SovAnyTime), @"music.note", @"Put on a song you know every word of."],
        @[@(SovAnyTime), @"wind", @"Take three slow breaths. No rush."],
        @[@(SovAnyTime), @"face.smiling", @"Unclench your jaw. There you go."],
        @[@(SovAnyTime), @"cloud", @"Drop your shoulders. A little more."],
        @[@(SovAnyTime), @"pawprint", @"If there\u2019s a pet around, go say hi."],
        @[@(SovAnyTime), @"heart", @"Think of someone who was kind to you."],
        @[@(SovAnyTime), @"quote.bubble", @"What was the last thing that made you laugh?"],
        @[@(SovAnyTime), @"book", @"Read two pages of whatever\u2019s lying around."],
        @[@(SovAnyTime), @"pencil.tip", @"Draw something badly."],
        @[@(SovMorning | SovDay | SovEvening), @"leaf", @"Let some fresh air in."],
        @[@(SovMorning | SovDay | SovEvening), @"cup.and.saucer", @"Make a cup of something warm."],
        @[@(SovMorning), @"sun.max", @"What would make today a good one?"],
        @[@(SovMorning), @"sparkles", @"Say good morning to someone."],
        @[@(SovDay), @"eye", @"Look at something far away for a moment."],
        @[@(SovEvening), @"tray", @"Set out one thing for tomorrow. Future you says thanks."],
        @[@(SovEvening), @"lightbulb", @"Dim a light."],
        @[@(SovEvening | SovNight), @"star", @"What was one nice thing about today? Small ones count."],
        @[@(SovNight), @"moon.stars", @"It\u2019ll all still be here tomorrow."],
        @[@(SovNight), @"bed.double", @"Your pillow has been asking about you."],
        @[@(SovNight), @"moon.zzz", @"Put your phone out of reach. Good night."],
    ];
}
+ (NSArray<SovIdea *> *)all {
    NSMutableArray *out = [NSMutableArray array];
    for (NSArray *l in sovLines()) [out addObject:[SovIdea idea:l[2] symbol:l[1] own:NO]];
    return out;
}

- (NSArray<SovIdea *> *)ideasAt:(NSDate *)now {
    NSInteger hour = [NSCalendar.currentCalendar component:NSCalendarUnitHour fromDate:now];
    SovPartOfDay part = hour >= 5 && hour < 10 ? SovMorning : hour >= 10 && hour < 17 ? SovDay : hour >= 17 && hour < 22 ? SovEvening : SovNight;
    NSMutableArray *out = [NSMutableArray array];
    for (NSArray *l in sovLines()) if ([l[0] integerValue] & part) [out addObject:[SovIdea idea:l[2] symbol:l[1] own:NO]];
    // The light outside, from the clock and the time zone, so said roughly.
    NSTimeZone *zone = SovereignRoom.zone; BOOL rising = NO;
    double sun = SovRoomSun(now, zone, &rising);
    if (sun > 0 && !rising) {
        NSInteger m = 0; while (m < 240 && SovRoomSun([now dateByAddingTimeInterval:m * 60], zone, NULL) > 0) m += 5;
        if (m <= 60) [out addObject:[SovIdea idea:@"The sun\u2019s about to set. Got a window?" symbol:@"sunset" own:NO]];
        else if (m < 240) [out addObject:[SovIdea idea:m < 120 ? @"You\u2019ve got over an hour of daylight left." : [NSString stringWithFormat:@"You\u2019ve got over %ld hours of daylight left.", (long)(m / 60)] symbol:@"sun.max" own:NO]];
    }
    SovWeather *w = SovereignWeather.shared.now;
    if (w.sky == SovSkyNice) [out addObject:[SovIdea idea:[w.line stringByAppendingString:@". Got a window?"] symbol:@"sun.max" own:NO]];
    double moon = SovRoomMoon(now);
    if (sun < -6 && fabs(moon - 0.5) < 0.02) [out addObject:[SovIdea idea:@"There\u2019s a full moon tonight." symbol:@"moon.circle" own:NO]];
    return out;
}

- (NSArray<NSString *> *)own {
    NSArray *l = [NSUserDefaults.standardUserDefaults arrayForKey:kOwn]; NSMutableArray *out = [NSMutableArray array];
    for (id t in l) if ([t isKindOfClass:[NSString class]] && [t length]) [out addObject:t];
    return out;
}
- (void)setOwn:(NSArray<NSString *> *)own {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *t in own) {
        NSString *line = [[t componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
        line = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (line.length > kLong) line = [line substringToIndex:[line rangeOfComposedCharacterSequenceAtIndex:kLong].location];
        if (line.length && ![out containsObject:line] && out.count < kMost) [out addObject:line];
    }
    [NSUserDefaults.standardUserDefaults setObject:out forKey:kOwn];
}

- (SovIdea *)idea {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    NSMutableArray<NSString *> *said = [[ud arrayForKey:kSaid] mutableCopy] ?: [NSMutableArray array];
    NSArray<NSString *> *own = self.own;
    // Theirs every other time.
    NSMutableArray<SovIdea *> *from = [NSMutableArray array];
    if (own.count && ![own containsObject:said.lastObject ?: @""]) for (NSString *t in own) [from addObject:[SovIdea idea:t symbol:@"heart.text.square" own:YES]];
    else [from addObjectsFromArray:[self ideasAt:self.clock()]];
    NSArray *(^fresh)(void) = ^{ NSMutableArray *a = [NSMutableArray array]; for (SovIdea *i in from) if (![said containsObject:i.text]) [a addObject:i]; return a; };
    NSArray<SovIdea *> *left = fresh();
    if (!left.count) {                                       // all had their turn. The last one is not the first again
        NSString *last = from.count > 1 ? said.lastObject : nil;
        for (SovIdea *i in from) if (![i.text isEqual:last]) [said removeObject:i.text];
        left = fresh();
    }
    if (!left.count) left = from;
    SovIdea *one = left[MIN(self.dice(left.count), left.count - 1)];
    [said removeObject:one.text]; [said addObject:one.text];
    while (said.count > 60) [said removeObjectAtIndex:0];
    [ud setObject:said forKey:kSaid];
    return one;
}
@end

#pragma mark - On a card

@implementation SovAfterLine { UILabel *_words; UIImageView *_picture; }
+ (instancetype)line {
    if (![SovereignAfter on]) return nil;
    SovAfterLine *l = [self new];
    [l p_next];
    return l;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _picture = [UIImageView new];
    _picture.tintColor = [UIColor colorWithRed:1 green:0.84 blue:0.60 alpha:1];         // the light of a lamp
    _picture.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleTitle3];
    _picture.contentMode = UIViewContentModeCenter;
    _words = [UILabel new];
    _words.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle3];
    _words.adjustsFontForContentSizeCategory = YES;
    _words.numberOfLines = 0; _words.textAlignment = NSTextAlignmentCenter;
    _words.textColor = [UIColor colorWithWhite:1 alpha:0.92];
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[_picture, _words]];
    s.axis = UILayoutConstraintAxisVertical; s.spacing = 8; s.userInteractionEnabled = NO; s.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:s];
    [NSLayoutConstraint activateConstraints:@[[s.topAnchor constraintEqualToAnchor:self.topAnchor constant:6], [s.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
        [s.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [s.trailingAnchor constraintEqualToAnchor:self.trailingAnchor]]];
    self.isAccessibilityElement = YES; self.accessibilityTraits = UIAccessibilityTraitButton; self.accessibilityHint = @"Shows you another idea";
    [self addTarget:self action:@selector(p_another) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (NSString *)text { return _words.text; }
- (void)p_next {
    SovIdea *i = [SovereignAfter.shared idea];
    _words.text = i.text; self.accessibilityLabel = i.text;
    _picture.image = [UIImage systemImageNamed:i.symbol] ?: [UIImage systemImageNamed:@"heart"];
}
- (void)p_another {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (UIAccessibilityIsReduceMotionEnabled() || !self.window) { [self p_next]; return; }
    [UIView transitionWithView:self duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{ [self p_next]; } completion:nil];
}
@end

#pragma mark - Your own

@interface SovAfterScreen () <UITextFieldDelegate>
@end
@implementation SovAfterScreen { UITextField *_new; NSMutableArray<NSString *> *_lines; }
+ (void)presentFrom:(UIViewController *)from {
    UINavigationController *nav = sovNav([[self alloc] initWithStyle:UITableViewStyleInsetGrouped]);
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.largeDetent];
    nav.sheetPresentationController.prefersGrabberVisible = YES;
    [from presentViewController:nav animated:YES completion:nil];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Your own ideas";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(p_close)];
    _lines = [SovereignAfter.shared.own mutableCopy];
}
- (void)p_close { if (_new.text.length) [self add:_new.text]; [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)add:(NSString *)text {
    SovereignAfter.shared.own = [_lines arrayByAddingObject:text ?: @""];
    _lines = [SovereignAfter.shared.own mutableCopy];
    _new.text = nil;
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s == 0 ? _lines.count < kMost : _lines.count; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return s == 0 ? @"Every other time, you\u2019ll see one of your own ideas instead. They stay on your phone." : nil; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    c.backgroundConfiguration = UIBackgroundConfiguration.listGroupedCellConfiguration;
    if (p.section == 1) {
        UIListContentConfiguration *w = [UIListContentConfiguration cellConfiguration];
        w.text = _lines[p.row]; w.image = [UIImage systemImageNamed:@"heart.text.square"]; c.contentConfiguration = w;
        return c;
    }
    if (!_new) {
        _new = [UITextField new]; _new.placeholder = @"Call Sam"; _new.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody]; _new.adjustsFontForContentSizeCategory = YES;
        _new.returnKeyType = UIReturnKeyDone; _new.delegate = self; _new.clearButtonMode = UITextFieldViewModeWhileEditing; _new.accessibilityLabel = @"Write a new idea"; _new.translatesAutoresizingMaskIntoConstraints = NO;
    }
    [c.contentView addSubview:_new];
    UILayoutGuide *m = c.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[[_new.leadingAnchor constraintEqualToAnchor:m.leadingAnchor], [_new.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [_new.topAnchor constraintEqualToAnchor:c.contentView.topAnchor], [_new.bottomAnchor constraintEqualToAnchor:c.contentView.bottomAnchor], [_new.heightAnchor constraintGreaterThanOrEqualToConstant:48]]];
    return c;
}
- (BOOL)textFieldShouldReturn:(UITextField *)f { if (f.text.length) [self add:f.text]; else [f resignFirstResponder]; return NO; }
- (BOOL)tableView:(UITableView *)t canEditRowAtIndexPath:(NSIndexPath *)p { return p.section == 1; }
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)p {
    if (style != UITableViewCellEditingStyleDelete) return;
    [_lines removeObjectAtIndex:p.row];
    SovereignAfter.shared.own = _lines;
    [t reloadData];
}
@end
