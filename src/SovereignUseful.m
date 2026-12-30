#import "SovereignUseful.h"
#import "SovereignManager.h"
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const kUseful = @"sov_usefulComments";
static NSString *const kFold = @"sov_foldComments";
static NSString *const kTheirs = @"sov_commentsTheirs";    // TikTok's order, chosen at the top of the comments

static BOOL sovUsefulOn(void) { return [SovereignManager on:kUseful] && ![SovereignManager on:kTheirs]; }
static BOOL sovFoldOn(void) { return [SovereignManager on:kFold] && ![SovereignManager on:kTheirs]; }

#pragma mark - What a comment says

static NSRegularExpression *sovPattern(NSString *p) {
    return [NSRegularExpression regularExpressionWithPattern:p options:NSRegularExpressionCaseInsensitive error:NULL];
}
static NSString *sovWithout(NSString *s, NSRegularExpression *x) {
    return [x stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
}

// The ending has to be one nobody writes by leaving out a space ("ok.it was"), unless
// something follows it.
static NSRegularExpression *sovLinkPattern(void) {
    static NSRegularExpression *x;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        x = sovPattern(@"(https?://|www\\.)\\S+|(?<![@\\w.-])[a-z0-9][a-z0-9-]*(\\.[a-z0-9-]+)*\\.((com|org|net|edu|gov|io|app|dev|info|wiki)(?![\\w-])(/\\S*)?|(co|me|tv|gg|be|ly|to|ai|uk|de|fr|es|it|nl|br|au|jp|eu|ca|ch|at|se|no|pl|xyz|shop|store|link|page|site|blog|news)/\\S+)");
    });
    return x;
}
BOOL sovCommentLinks(NSString *text) {
    return text.length > 3 && [sovLinkPattern() firstMatchInString:text options:0 range:NSMakeRange(0, text.length)] != nil;
}

static BOOL sovIsName(id extra, NSString *text, NSRange *range) {
    if (!sovString(extra, @"userID")) return NO;
    NSInteger from = sovInteger(extra, @"start"), to = sovInteger(extra, @"end");
    if (from < 0 || to <= from || to > (NSInteger)text.length || [text characterAtIndex:from] != '@') return NO;
    *range = NSMakeRange(from, to - from);
    return YES;
}

NSString *sovCommentWords(NSString *text, NSArray *extras) {
    static NSRegularExpression *name, *code;
    static NSCharacterSet *letters, *digits, *dress, *marked;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        name = sovPattern(@"[@\uFF20][^\\s@\uFF20]+");
        code = sovPattern(@"\\[[^\\[\\]\\s]{1,24}\\]");              // TikTok's own emoji: [laughwithtears]
        letters = NSCharacterSet.alphanumericCharacterSet;
        digits = NSCharacterSet.decimalDigitCharacterSet;
        NSMutableCharacterSet *d = [NSMutableCharacterSet characterSetWithRange:NSMakeRange(0xFE00, 16)];   // on emoji
        [d addCharactersInRange:NSMakeRange(0x20D0, 48)];
        dress = [d copy];
        marked = [NSCharacterSet characterSetWithRange:NSMakeRange(0x0590, 0x0EFF - 0x0590)];   // Arabic to Thai: marks are vowels
    });
    if (![text isKindOfClass:[NSString class]] || !text.length) return @"";

    NSMutableString *s = [text mutableCopy];
    NSMutableArray<NSValue *> *names = [NSMutableArray array];
    NSRange r;
    for (id x in [extras isKindOfClass:[NSArray class]] ? extras : @[]) if (sovIsName(x, text, &r)) [names addObject:[NSValue valueWithRange:r]];
    [names sortUsingComparator:^NSComparisonResult(NSValue *a, NSValue *b) { return [@(b.rangeValue.location) compare:@(a.rangeValue.location)]; }];
    for (NSValue *v in names) if (NSMaxRange(v.rangeValue) <= s.length) [s replaceCharactersInRange:v.rangeValue withString:@" "];

    NSString *plain = sovWithout(sovWithout(s, name), code);
    NSStringCompareOptions fold = NSCaseInsensitiveSearch | NSWidthInsensitiveSearch;
    if ([plain rangeOfCharacterFromSet:marked].location == NSNotFound) fold |= NSDiacriticInsensitiveSearch;
    plain = [plain stringByFoldingWithOptions:fold locale:nil];

    NSMutableString *out = [NSMutableString string];
    UTF32Char last = 0;
    for (NSUInteger i = 0; i < plain.length; i++) {
        unichar u = [plain characterAtIndex:i];
        UTF32Char c = u;
        if (CFStringIsSurrogateHighCharacter(u) && i + 1 < plain.length) c = CFStringGetLongCharacterForSurrogatePair(u, [plain characterAtIndex:++i]);
        if (u == '\'' || u == 0x2019 || u == 0x02BC || [dress longCharacterIsMember:c]) continue;    // "im" is "i'm"
        if (![letters longCharacterIsMember:c]) c = ' ';
        if (c == last && ![digits longCharacterIsMember:c]) continue;                               // "soooo" is "so", 100 is not 10
        last = c;
        if (c == ' ' && !out.length) continue;
        UniChar pair[2];
        [out appendString:[NSString stringWithCharacters:pair length:CFStringGetSurrogatePairForLongCharacter(c, pair) ? 2 : 1]];
    }
    if ([out hasSuffix:@" "]) [out deleteCharactersInRange:NSMakeRange(out.length - 1, 1)];
    return out;
}

static NSArray<NSString *> *sovWordsOf(NSArray<NSString *> *list) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *s in list) [out addObject:sovCommentWords(s, nil)];
    return out;
}

// The whole comment, give or take a word around it.
static BOOL sovSaysFirst(NSString *words) {
    static NSSet *all, *around;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        all = [NSSet setWithArray:sovWordsOf(@[
            @"first", @"1st", @"im first", @"i am first", @"i was first", @"first comment", @"first one", @"first here", @"first one here", @"first view", @"first like",
            @"first to comment", @"the first", @"second", @"2nd", @"im second", @"second comment", @"third", @"3rd", @"im third", @"third comment", @"early", @"im early", @"i am early",
            @"im so early", @"so early", @"super early", @"this early", @"here early", @"im here early", @"never been this early", @"ive never been this early", @"first time being early",
            @"first time being this early", @"earliest ive been", @"earliest ive ever been",
            @"primero", @"primera", @"el primero", @"la primera", @"soy el primero", @"soy la primera", @"primer comentario", @"llegué temprano", @"temprano",      // Spanish
            @"primeiro", @"primeira", @"sou o primeiro", @"sou a primeira", @"primeiro comentário", @"cheguei cedo",                                                // Portuguese
            @"premier", @"première", @"preums", @"prem", @"je suis le premier", @"je suis la première", @"premier commentaire",                                    // French
            @"erster", @"erste", @"erstes", @"ich bin erster", @"ich bin erste", @"erster kommentar",                                                              // German
            @"primo", @"prima", @"sono il primo", @"sono la prima", @"primo commento",                                                                             // Italian
            @"eerste", @"ik ben eerste", @"pierwszy", @"pierwsza", @"første", @"första", @"först", @"ensimmäinen", @"primul", @"první", @"első",
            @"ilk", @"ilk yorum", @"birinci", @"pertama", @"pertamax", @"una", @"đầu tiên", @"tem",
            @"первый", @"первая", @"я первый", @"я первая", @"первый комментарий", @"перший", @"перша", @"πρώτος", @"πρώτη",
            @"اول", @"أول", @"الأول", @"الاول", @"اول تعليق", @"أول تعليق", @"اول واحد", @"ראשון", @"ראשונה",
            @"पहला", @"पहली", @"पहला कमेंट", @"pehla", @"pehla comment", @"คนแรก", @"เม้นแรก",
            @"一番", @"いちばん", @"一コメ", @"1コメ", @"最初", @"1등", @"일등", @"첫댓", @"첫 댓글", @"第一", @"沙发", @"沙發", @"前排", @"头香", @"頭香"])];
        around = [NSSet setWithArray:sovWordsOf(@[@"lol", @"lmao", @"omg", @"yay", @"finally", @"again", @"haha", @"guys", @"bro", @"woo", @"yes", @"ha", @"jaja", @"kkk", @"mdr"])];
    });
    if (!words.length || words.length > 40) return NO;
    if ([all containsObject:words]) return YES;
    NSMutableArray *w = [[words componentsSeparatedByString:@" "] mutableCopy];
    while (w.count && [around containsObject:w.firstObject]) [w removeObjectAtIndex:0];
    while (w.count && [around containsObject:w.lastObject]) [w removeLastObject];
    return w.count && [all containsObject:[w componentsJoinedByString:@" "]];
}

BOOL sovCommentAsks(NSString *text, NSString *words) {
    static NSCharacterSet *marks;
    static NSArray *said;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        marks = [NSCharacterSet characterSetWithCharactersInString:@"?\uFF1F\u061F\u2047\u2048\u2753\u2754\u00BF\u055E"];
        said = sovWordsOf(@[
            @"anyone know", @"does anyone", @"does anybody", @"what song", @"whats the song", @"whats this song", @"song name", @"name of the song", @"name of this song",
            @"alguien sabe", @"cómo se llama", @"qué canción", @"nombre de la canción", @"alguém sabe", @"qual o nome", @"nome da música",
            @"quelqu'un sait", @"c'est quoi", @"nom de la musique", @"weiß jemand", @"weiss jemand", @"wie heißt", @"wie heisst", @"qualcuno sa", @"come si chiama",
            @"bilen var mı", @"şarkının adı", @"ada yang tau", @"ada yang tahu", @"judul lagu", @"кто знает", @"как называется", @"что за песня",
            @"kisi ko pata", @"kaunsa gana", @"कौन सा गाना", @"ما اسم", @"اسم الاغنية", @"حد يعرف", @"เพลงอะไร", @"曲名", @"教えて", @"노래 제목", @"什么歌", @"什麼歌", @"歌名"]);
    });
    if (!words.length) return NO;       // "???"
    if ([text rangeOfCharacterFromSet:marks].location != NSNotFound && [sovWithout(text, sovLinkPattern()) rangeOfCharacterFromSet:marks].location != NSNotFound) return YES;
    for (NSString *s in said) if ([words rangeOfString:s].location != NSNotFound) return YES;
    return NO;
}

static BOOL sovHas(id v) { return [v respondsToSelector:@selector(count)] ? [v count] > 0 : v != nil; }

SovCommentKind sovCommentKind(id comment, NSString *words, double posted) {
    NSString *text = sovString(comment, @"content");
    if (words.length) {
        double at = sovInteger(comment, @"createTime");
        return sovSaysFirst(words) && !(posted > 0 && at > posted + 3600) ? SovCommentFirst : SovCommentSays;
    }
    // A voice, a video or a gift is something of its own. A picture hardly ever is.
    if (sovValue(comment, @"audioModel") || sovValue(comment, @"replyVideoModel") || sovValue(comment, @"gift")) return SovCommentSays;
    if (sovHas(sovValue(comment, @"imageList"))) return SovCommentPicture;
    if (text && [text rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"@\uFF20"]].location != NSNotFound) return SovCommentNames;
    if (text || sovValue(comment, @"stickerData") || sovBool(comment, @"hasSticker")) return SovCommentEmoji;
    return SovCommentSays;              // a kind that came after this was written
}

#pragma mark - One list of comments

@interface SovCommentFold : NSObject
@property NSInteger page;
@property BOOL open;
@end
@implementation SovCommentFold @end

// What is known about a comment in the list, kept on TikTok's own object.
@interface SovCommentMark : NSObject {
@public
    NSInteger page, place, rank;       // place: where TikTok had it, counted over all pages
    SovCommentKind kind;
}
@property (strong) SovCommentFold *fold;
@property (weak) SovCommentOrder *list;
@end
@implementation SovCommentMark @end

static char kMark;
static SovCommentMark *sovMark(id comment) { return objc_getAssociatedObject(comment, &kMark); }

// What goes up, and how far. Under 0 goes to the end of its page.
enum { SovRankPinned = 5, SovRankCreator = 4, SovRankLiked = 3, SovRankHelps = 2, SovRankAnswered = 1, SovRankEmptyAnswered = -1, SovRankEmpty = -2 };

static const NSInteger kLikedPicture = 50;      // so many likes say that this one is worth seeing

static NSInteger sovChoices(void) {
    return ([SovereignManager on:kUseful] ? 1 : 0) | ([SovereignManager on:kFold] ? 2 : 0) | ([SovereignManager on:kTheirs] ? 4 : 0);
}

@interface SovCommentOrder ()
@property BOOL differs, asked;
@end

@implementation SovCommentOrder {
    NSInteger _pages, _next, _choices;
    NSMutableDictionary<NSString *, NSString *> *_said;    // words: the number of the comment that keeps them
    NSMutableIndexSet *_opened;                            // pages
}

- (instancetype)init {
    if ((self = [super init])) {
        _said = [NSMutableDictionary dictionary];
        _opened = [NSMutableIndexSet indexSet];
    }
    return self;
}

- (BOOL)current { @synchronized (self) { return _choices == sovChoices(); } }

static BOOL sovBy(id comment, NSString *user) {
    return user && [sovString(sovValue(comment, @"author"), @"userID") isEqualToString:user];
}
static NSArray *sovList(id v) { return [v isKindOfClass:[NSArray class]] ? v : @[]; }
static NSInteger sovAnswers(id comment) {
    return MAX(sovInteger(comment, @"subCommentCount"), (NSInteger)sovList(sovValue(comment, @"replyComments")).count);
}

// Yours, one a notice brought you to, the caption, a poll, an ad, TikTok's own notes and
// what it folded itself: they stay where TikTok has them.
- (BOOL)p_moves:(id)c {
    NSString *number = sovString(c, @"commentID");
    if (number.length < 15 || [number rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location != NSNotFound) return NO;
    if ([self.keep containsObject:number] || sovBy(c, self.me)) return NO;
    for (NSString *what in @[@"isCaption", @"isVideoTitle", @"isPoll", @"isAdComment", @"isFakeComment", @"isSubComment", @"ttk_isFoldEntry", @"ttk_isFromFoldRegion", @"commentFolded"]) {
        if (sovBool(c, what)) return NO;
    }
    return sovValue(c, @"originAdInfo") == nil;
}

// Someone you follow, or someone who names you, is never folded.
- (BOOL)p_isForYou:(id)c {
    if (sovInteger(sovValue(c, @"author"), @"followStatus") > 0) return YES;
    if (self.me) for (id x in sovList(sovValue(c, @"textExtras"))) {
        if ([sovString(x, @"userID") isEqualToString:self.me]) return YES;
    }
    return NO;
}

- (void)p_judge:(id)c mark:(SovCommentMark *)m words:(NSString *)words {
    NSInteger answers = sovAnswers(c);
    BOOL creatorAnswered = NO;
    for (id r in sovList(sovValue(c, @"replyComments"))) creatorAnswered |= sovBy(r, self.creator);
    BOOL liked = sovBool(c, @"likedByCreator");
    if (sovBool(c, @"isPin")) { m->rank = SovRankPinned; return; }
    if (sovBy(c, self.creator)) { m->rank = SovRankCreator; return; }

    m->kind = sovCommentKind(c, words, self.posted);
    if (m->kind != SovCommentSays) {
        // A heart from the creator does not make "😍" worth reading first, only worth leaving alone.
        BOOL seen = m->kind == SovCommentPicture && sovInteger(c, @"diggCount") >= kLikedPicture;
        if (creatorAnswered || liked || seen || [self p_isForYou:c]) m->kind = SovCommentSays;
        else m->rank = answers ? SovRankEmptyAnswered : SovRankEmpty;
        return;
    }
    NSString *text = sovString(c, @"content");
    m->rank = creatorAnswered ? SovRankCreator : liked ? SovRankLiked
            : (answers && sovCommentAsks(text, words)) || sovCommentLinks(text) ? SovRankHelps
            : answers ? SovRankAnswered : 0;
}

// Of the same words one stays: the one that was there, else the one that goes highest, else
// the one with most likes. Two people who both got an answer are both left.
- (void)p_copies:(NSArray *)page words:(NSMapTable *)words {
    NSMutableDictionary<NSString *, id> *best = [NSMutableDictionary dictionary];
    for (id c in page) {
        SovCommentMark *m = sovMark(c);
        NSString *w = [words objectForKey:c];
        if (!m || !w.length || m->rank < 0) continue;
        if (m->rank >= SovRankLiked) { if (!_said[w]) _said[w] = sovString(c, @"commentID"); continue; }
        id b = best[w];
        SovCommentMark *bm = b ? sovMark(b) : nil;
        if (!b || m->rank > bm->rank || (m->rank == bm->rank && sovInteger(c, @"diggCount") > sovInteger(b, @"diggCount"))) best[w] = c;
    }
    for (id c in page) {
        SovCommentMark *m = sovMark(c);
        NSString *w = [words objectForKey:c];
        if (!m || !w.length || m->rank < 0 || m->rank >= SovRankLiked) continue;
        if ((_said[w] || best[w] != c) && !sovAnswers(c) && ![self p_isForYou:c]) { m->kind = SovCommentCopy; m->rank = SovRankEmpty; }
        else if (!_said[w]) _said[w] = sovString(c, @"commentID");
    }
}

- (NSMutableArray *)page:(NSArray *)page fresh:(BOOL)fresh {
    @synchronized (self) {
        if (fresh) {
            _pages = _next = 0;
            [_said removeAllObjects];
            [_opened removeAllIndexes];
            self.differs = NO;
        }
        NSInteger number = _pages++;
        NSMapTable *words = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality valueOptions:NSPointerFunctionsStrongMemory];
        for (id c in page) {
            SovCommentMark *m = nil;
            if ([self p_moves:c]) {
                m = [SovCommentMark new];
                m->page = number;
                m->place = _next++;
                m.list = self;
                NSString *w = sovCommentWords(sovString(c, @"content"), sovValue(c, @"textExtras"));
                [words setObject:w forKey:c];
                [self p_judge:c mark:m words:w];
            }
            objc_setAssociatedObject(c, &kMark, m, OBJC_ASSOCIATION_RETAIN);
        }
        [self p_copies:page words:words];

        _choices = sovChoices();
        // Laid out as if TikTok's order was not chosen, to know if there is anything to choose.
        BOOL folds = NO;
        NSMutableArray *ours = [self p_lay:page useful:[SovereignManager on:kUseful] fold:[SovereignManager on:kFold] folds:&folds];
        if (folds || !sovSame(ours, page)) self.differs = YES;
        return [SovereignManager on:kTheirs] ? [self p_lay:page useful:NO fold:NO folds:NULL] : ours;
    }
}

- (NSMutableArray *)again:(NSArray *)list {
    @synchronized (self) {
        _choices = sovChoices();
        return [self p_lay:list useful:sovUsefulOn() fold:sovFoldOn() folds:NULL];
    }
}

// By address: TikTok's models compare themselves field by field.
static BOOL sovSame(NSArray *a, NSArray *b) {
    if (a.count != b.count) return NO;
    for (NSUInteger i = 0; i < a.count; i++) if (a[i] != b[i]) return NO;
    return YES;
}

// Every comment with a mark goes into a place that had one. The others are not touched.
- (NSMutableArray *)p_lay:(NSArray *)list useful:(BOOL)useful fold:(BOOL)fold folds:(BOOL *)folds {
    NSMutableArray *out = [NSMutableArray arrayWithArray:list], *ours = [NSMutableArray array];
    NSMutableIndexSet *places = [NSMutableIndexSet indexSet];
    [list enumerateObjectsUsingBlock:^(id c, NSUInteger i, BOOL *stop) {
        if (sovMark(c).list != self) return;
        [ours addObject:c];
        [places addIndex:i];
    }];
    NSInteger (^rank)(SovCommentMark *) = ^NSInteger(SovCommentMark *m) {
        return useful ? m->rank : fold && m->rank == SovRankEmpty ? m->rank : 0;
    };
    [ours sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(id a, id b) {
        SovCommentMark *x = sovMark(a), *y = sovMark(b);
        if (x->page != y->page) return x->page < y->page ? NSOrderedAscending : NSOrderedDescending;
        NSInteger p = rank(x), q = rank(y);
        if (p != q) return p > q ? NSOrderedAscending : NSOrderedDescending;
        return x->place < y->place ? NSOrderedAscending : x->place > y->place ? NSOrderedDescending : NSOrderedSame;
    }];

    NSMutableDictionary<NSNumber *, NSMutableArray *> *empty = [NSMutableDictionary dictionary];
    for (id c in ours) {
        SovCommentMark *m = sovMark(c);
        m.fold = nil;
        if (!fold || m->rank != SovRankEmpty) continue;
        if (!empty[@(m->page)]) empty[@(m->page)] = [NSMutableArray array];
        [empty[@(m->page)] addObject:c];
    }
    for (NSNumber *page in empty) {
        // One is no longer than its line. And a list is never only a line.
        if (empty[page].count < 2 || (page.integerValue == 0 && empty[page].count == list.count)) continue;
        SovCommentFold *f = [SovCommentFold new];
        f.page = page.integerValue;
        f.open = [_opened containsIndex:page.unsignedIntegerValue];
        for (id c in empty[page]) sovMark(c).fold = f;
        if (folds) *folds = YES;
    }

    __block NSUInteger n = 0;
    [places enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) { out[i] = ours[n++]; }];
    return out;
}

#pragma mark Folds

+ (BOOL)foldedAt:(NSUInteger)i in:(NSArray *)list line:(BOOL *)line {
    if (line) *line = NO;
    if (i >= list.count) return NO;
    SovCommentFold *f = sovMark(list[i]).fold;
    if (!f || f.open || !sovFoldOn()) return NO;
    // Asked of the list itself, so the line stays if the comment that had it is deleted.
    if (line) *line = i == 0 || sovMark(list[i - 1]).fold != f;
    return YES;
}

+ (void)openAt:(NSUInteger)i in:(NSArray *)list {
    if (i >= list.count) return;
    SovCommentMark *m = sovMark(list[i]);
    m.fold.open = YES;
    SovCommentOrder *o = m.list;
    if (o && m.fold) @synchronized (o) { [o->_opened addIndex:m.fold.page]; }
}

+ (NSString *)lineAt:(NSUInteger)i in:(NSArray *)list spoken:(NSString **)spoken {
    SovCommentFold *f = i < list.count ? sovMark(list[i]).fold : nil;
    if (!f) return nil;
    NSInteger n[SovCommentPicture + 1] = {0}, all = 0;
    for (NSUInteger k = i; k < list.count && sovMark(list[k]).fold == f; k++, all++) n[sovMark(list[k])->kind]++;
    NSArray *one = @[@"", @"\u201Cfirst\u201D", @"tag", @"emoji", @"copy", @"picture"], *more = @[@"", @"\u201Cfirst\u201D", @"tags", @"emoji", @"copies", @"pictures"];
    NSArray *said = @[@"", @"only say first", @"only name someone", @"only emoji or stickers", @"the same words as another", @"only a picture"];
    NSMutableArray<NSNumber *> *kinds = [NSMutableArray array];
    for (NSInteger k = SovCommentFirst; k <= SovCommentPicture; k++) if (n[k]) [kinds addObject:@(k)];
    NSInteger *count = n;
    [kinds sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [@(count[b.integerValue]) compare:@(count[a.integerValue])]; }];
    NSMutableArray *see = [NSMutableArray array], *hear = [NSMutableArray array];
    for (NSNumber *k in kinds) {
        NSInteger c = n[k.integerValue];
        [see addObject:[NSString stringWithFormat:@"%ld %@", (long)c, (c == 1 ? one : more)[k.integerValue]]];
        [hear addObject:[NSString stringWithFormat:@"%ld %@", (long)c, said[k.integerValue]]];
    }
    if (spoken) *spoken = [NSString stringWithFormat:@"%ld %@ folded: %@", (long)all, all == 1 ? @"comment" : @"comments", [hear componentsJoinedByString:@", "]];
    return [NSString stringWithFormat:@"%ld folded: %@", (long)all, [see componentsJoinedByString:@", "]];
}
@end

#pragma mark - The line

// TikTok's own colour for text in the comments, so it follows its light and dark.
static UIColor *sovInk;
static UIColor *sovPale(CGFloat alpha) { return [sovInk ?: UIColor.labelColor colorWithAlphaComponent:alpha]; }
static UIFont *sovSmall(CGFloat size, CGFloat most) {
    return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote] scaledFontForFont:[UIFont systemFontOfSize:size weight:UIFontWeightSemibold] maximumPointSize:most];
}

@interface SovCommentLine : UIControl
@property (nonatomic, copy) void (^onTap)(void);
@end

@implementation SovCommentLine {
    UILabel *_text;
    UIImageView *_arrow;
}
+ (CGFloat)height { return MAX(44, ceil(sovSmall(13, 21).lineHeight) + 24); }
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _text = [UILabel new];
    _text.adjustsFontSizeToFitWidth = YES;
    _text.minimumScaleFactor = 0.75;
    _arrow = [UIImageView new];
    _arrow.contentMode = UIViewContentModeCenter;
    [self addSubview:_text];
    [self addSubview:_arrow];
    [self addTarget:self action:@selector(p_tap) forControlEvents:UIControlEventTouchUpInside];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityHint = @"Shows these comments";
    return self;
}
- (void)say:(NSString *)text spoken:(NSString *)spoken {
    _text.font = sovSmall(13, 21);
    _text.text = text;
    _text.textColor = _arrow.tintColor = sovPale(0.6);
    _arrow.image = [UIImage systemImageNamed:@"chevron.down" withConfiguration:[UIImageSymbolConfiguration configurationWithFont:sovSmall(10, 17)]];
    self.accessibilityLabel = spoken;
    [self setNeedsLayout];
}
// In line with the words of the comments, which TikTok starts at 56.
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, arrow = 18;
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat text = MIN(ceil([_text sizeThatFits:CGSizeMake(CGFLOAT_MAX, h)].width), w - 56 - 16 - 4 - arrow);
    _text.frame = CGRectMake(rtl ? w - 56 - text : 56, 0, text, h);
    _arrow.frame = CGRectMake(rtl ? w - 56 - text - 4 - arrow : 56 + text + 4, 0, arrow, h);
}
- (void)setHighlighted:(BOOL)on { [super setHighlighted:on]; self.alpha = on ? 0.5 : 1; }
- (void)p_tap { if (self.onTap) self.onTap(); }
// TikTok's own press and tap on a comment stay out of it. Scrolling does not.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    return ![g isKindOfClass:[UILongPressGestureRecognizer class]] && ![g isKindOfClass:[UITapGestureRecognizer class]];
}
@end

#pragma mark - The button

// "Useful first", lit or not. A tap changes it, and it stays that way.
@interface SovOrderButton : UIButton
@end
@implementation SovOrderButton {
    NSArray *_now;              // what it was made for: a header is laid out many times while it is dragged
    CGFloat _wide;
}
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e {
    return CGRectContainsPoint(CGRectInset(self.bounds, MIN(0, (self.bounds.size.width - 44) / 2), MIN(0, (self.bounds.size.height - 44) / 2)), p);
}
- (CGFloat)show:(BOOL)theirs small:(BOOL)small {
    NSString *name = [SovereignManager on:kUseful] ? @"Useful first" : @"Fold empty";
    UIColor *ink = sovPale(theirs ? 0.6 : 0.85);
    NSArray *now = @[name, @(theirs), @(small), ink, @(sovSmall(12, 15).pointSize)];
    if ([now isEqualToArray:_now]) return _wide;
    _now = now;
    UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
    c.image = [UIImage systemImageNamed:theirs ? @"crown" : @"crown.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithFont:sovSmall(10, 13)]];
    if (!small) c.attributedTitle = [[NSAttributedString alloc] initWithString:name attributes:@{NSFontAttributeName: sovSmall(12, 15)}];
    c.imagePadding = 4;
    c.contentInsets = NSDirectionalEdgeInsetsMake(0, 9, 0, 9);
    c.baseForegroundColor = ink;
    c.background.backgroundColor = sovPale(theirs ? 0 : 0.1);
    c.background.strokeColor = sovPale(theirs ? 0.18 : 0);
    c.background.strokeWidth = theirs ? 1 : 0;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.titleLineBreakMode = NSLineBreakByClipping;
    self.configuration = c;
    self.accessibilityLabel = name;
    self.accessibilityValue = theirs ? @"Off" : @"On";
    self.accessibilityHint = theirs ? @"Puts useful comments first" : @"Goes back to TikTok\u2019s order of comments";
    return _wide = ceil([self sizeThatFits:CGSizeZero].width);
}
@end

#pragma mark - In TikTok

@implementation SovereignUseful

static char kOrder, kLine, kWas, kButton;

static SovCommentOrder *sovOrder(id data) { return data ? objc_getAssociatedObject(data, &kOrder) : nil; }

+ (void)install {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kUseful: @YES, kFold: @YES, kTheirs: @NO}];
    [SovereignRegistry addSection:@"Order of comments" rows:@[
        @{@"key": kTheirs, @"title": @"Keep TikTok\u2019s order of comments", @"detail": @"You can also tap the crown above the comments to switch. Sovereign remembers what you picked.", @"yours": @YES, @"was": @"sort comments default top liked order"},
        @{@"key": kUseful, @"title": @"Useful comments first", @"detail": @"Puts comments the creator wrote, answered or liked at the top. After those come answers and links.",
          @"note": @"This only works when Keep TikTok\u2019s order of comments is off.", @"was": @"sort comments creator pinned replies questions order"},
        @{@"key": kFold, @"title": @"Fold comments that don\u2019t say anything", @"detail": @"Hides \u201CFirst\u201D, tagged names, emoji, pictures and repeats behind one line you can open.",
          @"note": @"Sovereign never folds your comments, comments from people you follow, or comments that mention you. Popular pictures stay, too.", @"was": @"hide spam photo image meme emoji stickers tags duplicate copypasta collapse"},
    ]];
}

+ (BOOL)on { return [SovereignManager on:kUseful] || [SovereignManager on:kFold]; }

#pragma mark Pages

// Ids come as a list or as "1,2".
static void sovKeep(NSMutableSet *keep, id ids) {
    if ([ids isKindOfClass:[NSString class]]) ids = [ids componentsSeparatedByString:@","];
    if ([ids isKindOfClass:[NSArray class]]) for (id x in ids) if ([x isKindOfClass:[NSString class]]) [keep addObject:x];
}

//   DYAUserService +userID  @16@0:8
static NSString *sovMe(void) {
    Class cls = NSClassFromString(@"DYAUserService");
    SEL sel = NSSelectorFromString(@"userID");
    id me = [cls respondsToSelector:sel] ? ((id (*)(id, SEL))objc_msgSend)(cls, sel) : nil;
    return [me isKindOfClass:[NSString class]] && [me length] ? me : nil;
}

+ (NSMutableArray *)p_put:(NSArray *)page of:(id)data order:(SovCommentOrder *)o fresh:(BOOL)fresh {
    id video = sovValue(data, @"awemeModel");
    o.creator = sovString(sovValue(video, @"author"), @"userID");
    o.posted = sovInteger(video, @"createTime");
    if (!o.me) o.me = sovMe();         // with the first page, on the main thread
    NSMutableSet *keep = [NSMutableSet set];
    sovKeep(keep, sovValue(data, @"insertedIDs"));
    sovKeep(keep, sovValue(data, @"lastRequestInsertIDs"));
    sovKeep(keep, sovString(sovValue(data, @"exposedComment"), @"commentID"));
    o.keep = keep;
    NSMutableArray *out = [o page:page fresh:fresh];
    dispatch_async(dispatch_get_main_queue(), ^{ [self p_freshenButtons]; });
    return out;
}

+ (NSMutableArray *)firstPage:(NSArray *)page of:(id)data {
    // TikTok keeps this very array as its list and adds to it.
    NSMutableArray *same = [page isKindOfClass:[NSMutableArray class]] ? (NSMutableArray *)page : page ? [page mutableCopy] : nil;
    if (!page.count || sovInteger(data, @"sortStrategy") != 0) {
        objc_setAssociatedObject(data, &kOrder, nil, OBJC_ASSOCIATION_RETAIN);
        return same;
    }
    SovCommentOrder *o = sovOrder(data) ?: [SovCommentOrder new];
    objc_setAssociatedObject(data, &kOrder, o, OBJC_ASSOCIATION_RETAIN);
    return [self p_put:page of:data order:o fresh:YES];
}

+ (void)loadsMore:(id)data hidden:(BOOL)hidden {
    SovCommentOrder *o = sovOrder(data);
    o.asked = !hidden;
}

+ (NSArray *)nextPage:(NSArray *)page of:(id)data {
    SovCommentOrder *o = sovOrder(data);
    if (!o.asked || !page.count) return page;
    for (id c in page) if (sovMark(c) || sovBool(c, @"isSubComment")) return page;     // one that is being deleted
    if (page.count == 1 && sovBy(page[0], o.me)) return page;                               // and so is this: your own has no mark
    o.asked = NO;
    return [self p_put:page of:data order:o fresh:NO];
}

#pragma mark The table

static id sovDataOf(id component) { return sovValue(sovValue(component, @"listManager"), @"dataController"); }

// nil unless Sovereign put this list in order.
static NSArray *sovListOf(id component) {
    id data = sovDataOf(component);
    if (!sovOrder(data)) return nil;
    NSArray *list = sovValue(data, @"dataList");
    return [list isKindOfClass:[NSArray class]] ? list : nil;
}

+ (CGFloat)height:(CGFloat)theirs at:(NSIndexPath *)path of:(id)component {
    if (!sovFoldOn()) return theirs;
    BOOL line;
    if (![SovCommentOrder foldedAt:path.section in:sovListOf(component) line:&line]) return theirs;
    return line && path.row == 0 ? [SovCommentLine height] : 0;
}

+ (void)shows:(UITableViewCell *)cell at:(NSIndexPath *)path of:(id)component {
    NSArray *list = sovListOf(component);
    if (list && path.section == 0 && path.row == 0) [self p_starts:component];
    BOOL line = NO, folded = [SovCommentOrder foldedAt:path.section in:list line:&line];
    line = line && path.row == 0;
    [self p_undress:cell];
    if (!folded) return;

    objc_setAssociatedObject(cell, &kWas, @[@(cell.clipsToBounds), @(cell.isAccessibilityElement)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    cell.clipsToBounds = YES;
    cell.contentView.hidden = YES;
    cell.isAccessibilityElement = NO;
    cell.accessibilityElementsHidden = !line;
    if (!line) return;

    SovCommentLine *l = [[SovCommentLine alloc] initWithFrame:cell.bounds];
    NSString *spoken;
    NSString *text = [SovCommentOrder lineAt:path.section in:list spoken:&spoken];
    [l say:text spoken:spoken];
    __weak id weak = component;
    id first = list[path.section];
    l.onTap = ^{ [SovereignUseful p_open:first of:weak]; };
    [cell addSubview:l];
    cell.accessibilityElements = @[l];
    objc_setAssociatedObject(cell, &kLine, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// TikTok uses its cells again for other comments.
+ (void)p_undress:(UITableViewCell *)cell {
    NSArray *was = objc_getAssociatedObject(cell, &kWas);
    if (!was) return;
    SovCommentLine *l = objc_getAssociatedObject(cell, &kLine);
    if (l && cell.accessibilityElements.firstObject == l) cell.accessibilityElements = nil;
    [l removeFromSuperview];
    cell.clipsToBounds = [was[0] boolValue];
    cell.isAccessibilityElement = [was[1] boolValue];
    cell.accessibilityElementsHidden = NO;
    cell.contentView.hidden = NO;
    objc_setAssociatedObject(cell, &kLine, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(cell, &kWas, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static UITableView *sovTable(id component) {
    UITableView *t = sovValue(component, @"tableView");
    return [t isKindOfClass:[UITableView class]] ? t : nil;
}

// Everything above the line stays where it is; the comments come in under it.
+ (void)p_open:(id)first of:(id)component {
    NSArray *list = sovListOf(component);
    NSUInteger at = NSNotFound;
    for (NSUInteger i = 0; i < list.count && at == NSNotFound; i++) if (list[i] == first) at = i;
    if (at == NSNotFound) return;
    [SovCommentOrder openAt:at in:list];
    UITableView *table = sovTable(component);
    CGPoint offset = table.contentOffset;
    [UIView performWithoutAnimation:^{
        [table reloadData];
        [table layoutIfNeeded];
        if (!CGPointEqualToPoint(table.contentOffset, offset)) table.contentOffset = offset;
    }];
    if (UIAccessibilityIsVoiceOverRunning()) {
        UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, [table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:at]]);
    }
}

// The choice may have changed since this list was loaded.
+ (void)p_starts:(id)component {
    [self p_noteTable:component];
    __weak id weak = component;
    dispatch_async(dispatch_get_main_queue(), ^{
        SovCommentOrder *o = sovOrder(sovDataOf(weak));
        if (o && !o.current) [SovereignUseful p_again:weak];
        [SovereignUseful p_freshenButtons];
    });
}

+ (void)p_again:(id)component {
    id data = sovDataOf(component);
    SovCommentOrder *o = sovOrder(data);
    NSMutableArray *list = sovValue(data, @"dataList");
    if (!o || ![list isKindOfClass:[NSMutableArray class]]) return;
    NSArray *before = [list copy], *now = [o again:before];
    if (!sovSame(before, now)) [list setArray:now];
    [sovTable(component) reloadData];
}

#pragma mark The button

static NSHashTable *sovTables(void) {
    static NSHashTable *t;
    if (!t) t = [NSHashTable weakObjectsHashTable];
    return t;
}
static NSHashTable *sovHeaders(void) {
    static NSHashTable *t;
    if (!t) t = [NSHashTable weakObjectsHashTable];
    return t;
}
+ (void)p_noteTable:(id)component { if (![sovTables() containsObject:component]) [sovTables() addObject:component]; }

static UIViewController *sovPage(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:[UIViewController class]]) return (UIViewController *)r;
    return nil;
}
// The list under this header: the one on the same page.
static id sovTableUnder(UIView *header) {
    UIViewController *page = sovPage(header);
    if (page) for (id c in sovTables()) if (sovPage(sovTable(c)) == page) return c;
    return nil;
}

+ (CGRect)frameFor:(CGFloat)width beside:(CGRect)title in:(CGRect)header taken:(NSArray<NSValue *> *)taken {
    CGRect f = CGRectMake(12, round(CGRectGetMidY(title) - 13), width, 26);
    if (CGRectIsEmpty(title) || CGRectGetMaxX(f) > CGRectGetMinX(title) - 8 || !CGRectContainsRect(header, f)) return CGRectNull;
    for (NSValue *v in taken) if (CGRectIntersectsRect(f, v.CGRectValue)) return CGRectNull;
    return f;
}

static BOOL sovSeen(UIView *v, UIView *top) {
    for (; v && v != top; v = v.superview) if (v.hidden || v.alpha < 0.05) return NO;
    return v != nil;
}
static void sovTaken(UIView *v, UIView *top, UIView *not1, UIView *not2, int depth, NSMutableArray *out) {
    for (UIView *s in v.subviews) {
        if (s == not1 || s == not2 || s.hidden || s.alpha < 0.05) continue;
        if (CGRectIsEmpty(s.bounds)) continue;
        BOOL thing = [s isKindOfClass:[UIControl class]] || [s isKindOfClass:[UILabel class]] || [s isKindOfClass:[UIImageView class]];
        if (thing) [out addObject:[NSValue valueWithCGRect:[s convertRect:s.bounds toView:top]]];
        else if (depth < 6) sovTaken(s, top, not1, not2, depth + 1, out);
    }
}

+ (void)laidOut:(UIView *)header {
    if (![sovHeaders() containsObject:header]) [sovHeaders() addObject:header];
    [self p_button:header];
}
+ (void)p_freshenButtons { for (UIView *h in sovHeaders().allObjects) [self p_button:h]; }

+ (void)p_button:(UIView *)header {
    SovOrderButton *b = objc_getAssociatedObject(header, &kButton);
    id component = [self on] ? sovTableUnder(header) : nil;
    SovCommentOrder *o = sovOrder(sovDataOf(component));
    UILabel *title = sovValue(header, @"countLabel");
    BOOL show = o.differs && [title isKindOfClass:[UILabel class]] && sovSeen(title, header) && !sovBool(header, @"isMultiTabMode") && sovInteger(header, @"sortStrategyType") == 0;
    if ([title isKindOfClass:[UILabel class]] && title.textColor) sovInk = title.textColor;
    if (!show) { b.hidden = YES; return; }

    if (!b) {
        b = [SovOrderButton new];
        [b addTarget:self action:@selector(p_change:) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(header, &kButton, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [header addSubview:b];
    }
    NSMutableArray *taken = [NSMutableArray array];
    sovTaken(header, header, b, title, 0, taken);
    BOOL theirs = [SovereignManager on:kTheirs];
    CGRect at = [title convertRect:title.bounds toView:header], f = CGRectNull;
    for (int small = 0; small < 2 && CGRectIsNull(f); small++) f = [self frameFor:[b show:theirs small:small] beside:at in:header.bounds taken:taken];
    b.hidden = CGRectIsNull(f);
    if (!b.hidden && !CGRectEqualToRect(b.frame, f)) b.frame = f;
}

+ (void)p_change:(SovOrderButton *)b {
    [NSUserDefaults.standardUserDefaults setBool:![SovereignManager on:kTheirs] forKey:kTheirs];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    id component = sovTableUnder(b.superview);
    [self p_again:component];
    UITableView *table = sovTable(component);
    [table setContentOffset:CGPointMake(0, -table.adjustedContentInset.top) animated:NO];
    [self p_freshenButtons];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, b.accessibilityValue);
}
@end
