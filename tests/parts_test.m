// "Part 2" in captions, and which post is the next one. Captions here are made up.
//   tests/run.sh parts
#import "../src/SovereignParts.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *userID;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString; @property NSNumber *createTime; @property AWEUserModel *author;)

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }

// want: "Part 2/5", "Episode 3 s2", "Part 1 teaser", or nil for no number at all.
static void reads(NSString *caption, NSString *want) {
    SovPart *p = [SovPart in:caption];
    NSString *got = nil;
    if (p) {
        got = [p nameOf:p.number];
        if (p.total) got = [got stringByAppendingFormat:@"/%ld", (long)p.total];
        if (p.season) got = [got stringByAppendingFormat:@" s%ld", (long)p.season];
        if (p.teaser) got = [got stringByAppendingString:@" teaser"];
    }
    BOOL ok = got == want || [got isEqual:want];
    check(ok, [NSString stringWithFormat:@"%@ -> %@%@", [caption stringByReplacingOccurrencesOfString:@"\n" withString:@" / "], want ?: @"nothing", ok ? @"" : [NSString stringWithFormat:@"  but got %@", got ?: @"nothing"]]);
}

static const double kNow = 1798000000;
static AWEAwemeModel *post(NSString *item, NSString *caption, double days, NSString *user) {
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = item; m.descriptionString = caption; m.createTime = @(kNow + days * 86400);
    m.author = [AWEUserModel new]; m.author.userID = user;
    return m;
}
static AWEAwemeModel *by1(NSString *item, NSString *caption, double days) { return post(item, caption, days, @"1"); }
static void finds(NSString *what, AWEAwemeModel *from, NSInteger wanted, NSArray *posts, NSString *item, BOOL sure) {
    SovPartMatch *m = [SovPartFinder find:wanted of:from in:posts].firstObject;
    BOOL ok = item ? [[m.model itemID] isEqual:item] && m.sure == sure : !m;
    check(ok, [NSString stringWithFormat:@"%@%@", what, ok ? @"" : [NSString stringWithFormat:@"  but got %@ (%.2f, %@)", [m.model itemID], m.score, m.sure ? @"sure" : @"not sure"]]);
}

int main(void) { @autoreleasepool {
    // --- how people write it ---
    reads(@"My neighbour's fence, part 1", @"Part 1");
    reads(@"Part 2: the fence comes down", @"Part 2");
    reads(@"pt. 3 of the fence #storytime", @"Part 3");
    reads(@"the fence pt2", @"Part 2");
    reads(@"the fence #part4 #fyp", @"Part 4");
    reads(@"THE FENCE (PART 2/5)", @"Part 2/5");
    reads(@"Part 2 of 5, the fence", @"Part 2/5");
    reads(@"part two of the fence", @"Part 2");
    reads(@"The fence. Part II", @"Part 2");
    reads(@"The fence Part I", @"Part 1");
    reads(@"the part I think everyone forgets", nil);
    reads(@"parte 2 de la valla", @"Part 2");
    reads(@"Der Zaun Teil 3", @"Part 3");
    reads(@"\u0447\u0430\u0441\u0442\u044c 2", @"Part 2");
    reads(@"Part \u0663", @"Part 3");
    reads(@"parts 1 & 2 of the fence", nil);
    reads(@"part 1 & 2 of the fence", @"Part 2");
    reads(@"Episode 12 of fixing the fence", @"Episode 12");
    reads(@"fence diaries ep.4", @"Episode 4");
    reads(@"Fence S2E3", @"Episode 3 s2");
    reads(@"Fence season 2, episode 3", @"Episode 3 s2");
    reads(@"Day 14 of building a fence", @"Day 14");
    reads(@"day 3/30 building a fence", @"Day 3/30");
    reads(@"day 3 of my routine, part 2", @"Part 2");
    reads(@"Chapter 7. The gate", @"Chapter 7");

    // --- numbers that mean something else ---
    reads(@"24/7 on this fence", nil);
    reads(@"never forget 9/11", nil);
    reads(@"1/2 cup of sugar", nil);
    reads(@"solid 3/5", nil);
    reads(@"10/10 would build again", nil);
    reads(@"7/10", nil);
    reads(@"open until 12/25", nil);
    reads(@"half off, 1/2 price", nil);
    reads(@"day 2026", nil);
    reads(@"part 1.5 million views", nil);
    reads(@"I did my part 100%", nil);
    reads(@"department 5", nil);
    reads(@"party 2", nil);
    reads(@"@part2guy did this", nil);
    reads(@"https://x.com/part/2", nil);
    reads(@"the best part of the fence", nil);
    reads(@"", nil);
    reads(nil, nil);

    // --- 3/5 without a word ---
    reads(@"The fence 3/5", @"Part 3/5");
    reads(@"3/5 The fence", @"Part 3/5");
    reads(@"The fence (2/3) comes down", @"Part 2/3");
    reads(@"The fence 2/3 #fence #diy", @"Part 2/3");
    reads(@"The fence is 2/3 done", nil);
    reads(@"The fence [7/20]", @"Part 7/20");

    // --- captions that name another part than their own ---
    reads(@"The fence. Follow for part 2", @"Part 1 teaser");
    reads(@"The fence. Part 2 coming soon", @"Part 1 teaser");
    reads(@"The fence. Part 2 tomorrow!", @"Part 1 teaser");
    reads(@"The fence. Part 3?", @"Part 2 teaser");
    reads(@"The fence. Part 2 is up now", @"Part 1 teaser");
    reads(@"The fence. Who wants part 2", @"Part 1 teaser");
    reads(@"Part 1 of the fence. Part 2 is on my page", @"Part 1");
    reads(@"Follow for part 3! Part 2 of the fence", @"Part 2");
    reads(@"watch part 1 first", nil);
    reads(@"The things I do for love part 2", @"Part 2");
    reads(@"What I built, Part 2. Up next: the gate", @"Part 2");

    // --- what comes next, and the end ---
    check([SovPart in:@"part 5 of 5"].next == 0, @"nothing after the last of five");
    check([SovPart in:@"part 4 of 5"].next == 5, @"five after four");
    check([[[SovPart in:@"Day 9 of this"] nameOf:10] isEqual:@"Day 10"], @"a day is followed by a day");
    SovPart *w = [SovPart in:@"Replying to @bob The Fence, part 2 #fyp #diy #part2 https://a.b/c"];
    check([w.words isEqual:[NSOrderedSet orderedSetWithObject:@"fence"]] && [w.tags isEqual:[NSSet setWithObject:@"diy"]], @"the rest is what it is about, without names, links and everybody's hashtags");

    // --- finding it ---
    AWEAwemeModel *one = by1(@"100", @"The neighbour and the fence, part 1 #storytime", 0);
    AWEAwemeModel *two = by1(@"102", @"part 2 of the neighbour and the fence #storytime", 0.5);
    finds(@"the same words and the next number", one, 2, @[by1(@"101", @"My lunch", 0.2), two, by1(@"103", @"The neighbour and the fence part 3", 1)], @"102", YES);
    finds(@"another series is not the next part", one, 2, @[by1(@"104", @"How I make soup, part 2 #cooking", 40)], @"104", NO);
    finds(@"the closer of two series with the same number", by1(@"1", @"Part 1", 0), 2, @[by1(@"8", @"Part 2", 30), by1(@"2", @"Part 2", 0.1)], @"2", YES);
    finds(@"two that fit alike are not decided", by1(@"1", @"Part 1", 0), 2, @[by1(@"2", @"Part 2", 0.10), by1(@"3", @"Part 2", 0.11)], @"2", NO);
    finds(@"somebody else's part 2 never counts", one, 2, @[post(@"102", @"part 2 of the neighbour and the fence", 1, @"2")], nil, NO);
    finds(@"the first part, from the third", by1(@"103", @"The neighbour and the fence part 3", 2), 1, @[one, two], @"100", YES);
    finds(@"it is not its own next part", one, 2, @[by1(@"100", @"The neighbour and the fence, part 2", 0)], nil, NO);
    finds(@"no number, but the same words soon after: worth asking", one, 2, @[by1(@"105", @"The neighbour and the fence, the end", 1)], @"105", NO);
    finds(@"no number and other words", one, 2, @[by1(@"106", @"Good morning", 1)], nil, NO);
    finds(@"totals have to agree", by1(@"1", @"The fence 1/3", 0), 2, @[by1(@"2", @"The fence 2/5", 1)], nil, NO);
    finds(@"a day is not a part", by1(@"1", @"Fence building day 1", 0), 2, @[by1(@"2", @"Fence building part 2", 1)], nil, NO);
    finds(@"season 1 is not season 2", by1(@"1", @"Fence S2E1", 0), 2, @[by1(@"2", @"Fence S1E2", 1)], nil, NO);
    finds(@"a caption that promises part 2 is not part 2", one, 2, @[by1(@"107", @"Follow for part 2", -0.1)], nil, NO);
    finds(@"nothing to look in", one, 2, @[], nil, NO);

    printf(failed ? "\n%d failed\n" : "\nall good\n", failed);
    return failed ? 1 : 0;
} }
