// A comment panel like TikTok's, with a page of comments that went through SovereignUseful:
// the button by the title, the order, and the folded line.
#import "../src/SovereignManager.h"
#import "../src/SovereignUseful.h"

#define SAMPLE(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
SAMPLE(SovSampleUser, @property NSString *userID, *name; @property NSInteger followStatus;)
SAMPLE(SovSampleExtra, @property NSNumber *start, *end; @property NSString *userID;)
SAMPLE(SovSampleComment, @property NSString *commentID, *content; @property SovSampleUser *author; @property NSArray *textExtras, *imageList, *replyComments;
       @property NSNumber *createTime, *diggCount, *subCommentCount; @property BOOL isPin, likedByCreator, hasSticker, isCaption, isVideoTitle, isPoll, isAdComment, isFakeComment,
       isSubComment, ttk_isFoldEntry, ttk_isFromFoldRegion, commentFolded; @property id stickerData, audioModel, replyVideoModel, gift, originAdInfo;)
SAMPLE(SovUsefulVideo, @property SovSampleUser *author; @property NSNumber *createTime;)
SAMPLE(SovSampleData, @property NSMutableArray *dataList; @property SovUsefulVideo *awemeModel; @property NSInteger sortStrategy; @property id insertedIDs, lastRequestInsertIDs, exposedComment;)
SAMPLE(SovSampleManager, @property SovSampleData *dataController;)

@interface SovSampleCell : UITableViewCell @end
@implementation SovSampleCell {
    UIView *_face;
    UILabel *_name, *_text, *_under;
    UIImageView *_heart;
}
- (instancetype)initWithStyle:(UITableViewCellStyle)s reuseIdentifier:(NSString *)i {
    if (!(self = [super initWithStyle:s reuseIdentifier:i])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = UIColor.clearColor;
    _face = [[UIView alloc] initWithFrame:CGRectMake(12, 8, 36, 36)];
    _face.layer.cornerRadius = 18;
    UILabel *(^label)(CGFloat, UIFontWeight, UIColor *) = ^(CGFloat size, UIFontWeight w, UIColor *c) {
        UILabel *l = [UILabel new];
        l.font = [UIFont systemFontOfSize:size weight:w]; l.textColor = c; l.numberOfLines = 0;
        [self.contentView addSubview:l];
        return l;
    };
    _name = label(13, UIFontWeightMedium, UIColor.secondaryLabelColor);
    _text = label(15, UIFontWeightRegular, UIColor.labelColor);
    _under = label(13, UIFontWeightMedium, UIColor.secondaryLabelColor);
    _heart = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"heart" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14]]];
    _heart.tintColor = UIColor.secondaryLabelColor;
    [self.contentView addSubview:_heart];
    [self.contentView addSubview:_face];
    return self;
}
- (void)show:(SovSampleComment *)c {
    _face.backgroundColor = [UIColor colorWithHue:(c.author.name.hash % 97) / 97.0 saturation:0.35 brightness:0.75 alpha:1];
    _name.text = c.isPin ? [c.author.name stringByAppendingString:@"  ·  Pinned"] : [c.author.userID isEqual:@"500"] ? [c.author.name stringByAppendingString:@"  ·  Creator"] : c.author.name;
    _text.text = c.content;
    NSInteger n = c.subCommentCount.integerValue;
    _under.text = [@"2h     Reply" stringByAppendingString:c.likedByCreator ? @"     \u2665 by creator" : n ? [NSString stringWithFormat:@"     %ld %@", (long)n, n == 1 ? @"answer" : @"answers"] : @""];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    _name.frame = CGRectMake(56, 8, w - 72, 17);
    CGFloat h = ceil([_text sizeThatFits:CGSizeMake(w - 72, 200)].height);
    _text.frame = CGRectMake(56, 27, w - 72, h);
    _under.frame = CGRectMake(56, 30 + h, w - 130, 20);
    _heart.frame = CGRectMake(w - 90, 31 + h, 18, 18);
}
@end

@interface SovSampleHeader : UIView
@property (nonatomic) UILabel *countLabel;
@property (nonatomic) BOOL isMultiTabMode;
@property (nonatomic) NSInteger sortStrategyType;
@end
@implementation SovSampleHeader
- (void)layoutSubviews { [super layoutSubviews]; [SovereignUseful laidOut:self]; }
@end

@interface SovUsefulPanel : UIViewController <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic) SovSampleManager *listManager;
@property (nonatomic) UITableView *tableView;
@property (nonatomic) BOOL opened;
@end

static SovSampleComment *sample(NSString *who, NSString *text, NSInteger answers) {
    static long long n = 7400000000000000000;
    SovSampleComment *c = [SovSampleComment new];
    c.commentID = @(++n).stringValue;
    c.content = text;
    c.author = [SovSampleUser new];
    c.author.userID = @(n % 100000).stringValue; c.author.name = who;
    c.subCommentCount = @(answers); c.diggCount = @3;
    return c;
}

@implementation SovUsefulPanel
+ (UIViewController *)panel:(BOOL)theirs opened:(BOOL)opened {
    [SovereignUseful install];
    [NSUserDefaults.standardUserDefaults setBool:theirs forKey:@"sov_commentsTheirs"];
    SovSampleData *d = [SovSampleData new];
    d.awemeModel = [SovUsefulVideo new];
    d.awemeModel.author = [SovSampleUser new];
    d.awemeModel.author.userID = @"500";
    SovSampleComment *pin = sample(@"noodle.nook", @"recipe is in the description, 12 minutes not 20", 41), *creator = sample(@"noodle.nook", @"it's gochugaru, not paprika", 0),
        *heart = sample(@"mina", @"made this twice this week, my roommate asked me to stop", 0), *tim = sample(@"olly", @"@Tim Lee @Ana", 0);
    pin.isPin = YES; pin.author.userID = creator.author.userID = @"500"; heart.likedByCreator = YES;
    SovSampleExtra *x = [SovSampleExtra new];
    x.start = @0; x.end = @8; x.userID = @"55";
    tim.textExtras = @[x];
    d.dataList = [SovereignUseful firstPage:[@[pin, sample(@"zed", @"first", 0), sample(@"kk", @"\U0001F62D\U0001F62D\U0001F62D", 0), heart, sample(@"bo", @"bro cooked", 0), tim, sample(@"rae", @"which brand is the pan?", 2),
        sample(@"lu", @"Bro cooked \U0001F525", 0), sample(@"june", @"this fixed my week", 0), creator, sample(@"sam", @"[drool][drool]", 0)] mutableCopy] of:d];
    SovUsefulPanel *p = [self new];
    p.listManager = [SovSampleManager new];
    p.listManager.dataController = d;
    p.opened = opened;
    return p;
}
+ (UIViewController *)sovPreview { return [self panel:NO opened:NO]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    CGFloat w = UIScreen.mainScreen.bounds.size.width;
    SovSampleHeader *h = [[SovSampleHeader alloc] initWithFrame:CGRectMake(0, 0, w, 77)];
    h.countLabel = [[UILabel alloc] initWithFrame:CGRectMake((w - 90) / 2, 48, 90, 17)];
    h.countLabel.text = @"11 comments";
    h.countLabel.textAlignment = NSTextAlignmentCenter;
    h.countLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    h.countLabel.textColor = UIColor.labelColor;
    [h addSubview:h.countLabel];
    UIImageView *cross = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"xmark"]];
    cross.frame = CGRectMake(w - 34, 13, 18, 18); cross.tintColor = UIColor.labelColor;
    [h addSubview:cross];
    [self.view addSubview:h];
    UITableView *t = self.tableView = [[UITableView alloc] initWithFrame:CGRectMake(0, 77, w, UIScreen.mainScreen.bounds.size.height - 77)];
    [t registerClass:[SovSampleCell class] forCellReuseIdentifier:@"c"];
    t.estimatedRowHeight = t.sectionHeaderHeight = t.sectionFooterHeight = t.sectionHeaderTopPadding = 0;
    t.separatorStyle = UITableViewCellSeparatorStyleNone;
    t.backgroundColor = UIColor.clearColor;
    t.dataSource = self; t.delegate = self;
    [self.view addSubview:t];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.opened) return;
    for (UITableViewCell *c in self.tableView.visibleCells) for (UIView *v in c.subviews)
        if ([v isKindOfClass:NSClassFromString(@"SovCommentLine")]) [(UIControl *)v sendActionsForControlEvents:UIControlEventTouchUpInside];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.listManager.dataController.dataList.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return 1; }
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p {
    CGFloat text = [[self.listManager.dataController.dataList[p.section] content] boundingRectWithSize:CGSizeMake(t.bounds.size.width - 72, 200) options:NSStringDrawingUsesLineFragmentOrigin
        attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:15]} context:nil].size.height;
    return [SovereignUseful height:61 + ceil(text) at:p of:self];
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    SovSampleCell *c = [t dequeueReusableCellWithIdentifier:@"c" forIndexPath:p];
    [c show:self.listManager.dataController.dataList[p.section]];
    return c;
}
- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)c forRowAtIndexPath:(NSIndexPath *)p { [SovereignUseful shows:c at:p of:self]; }
@end

@interface SovUsefulOpened : NSObject @end
@implementation SovUsefulOpened
+ (UIViewController *)sovPreview { return [SovUsefulPanel panel:NO opened:YES]; }
@end
@interface SovUsefulTheirs : NSObject @end
@implementation SovUsefulTheirs
+ (UIViewController *)sovPreview { return [SovUsefulPanel panel:YES opened:NO]; }
@end
