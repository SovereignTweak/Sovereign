#import "SovereignFeed.h"
#import "SovereignCopies.h"
#import "SovereignManager.h"

static SovereignReason *because(NSString *source, NSString *text) { return [SovereignReason text:text source:[@"feed." stringByAppendingString:source]]; }

static NSString *length(NSInteger seconds) {
    if (seconds % 60) return [NSString stringWithFormat:@"%ld seconds", (long)seconds];
    return seconds == 60 ? @"1 minute" : [NSString stringWithFormat:@"%ld minutes", (long)seconds / 60];
}

@implementation SovereignFeed

+ (SovereignReason *)reasonAlreadySeen:(id)model {
    if (![SovereignManager dedupeSeen] || ![SovereignManager hasSeenAwemeId:sovString(model, @"itemID").lowercaseString]) return [[SovereignCopies shared] reasonToDrop:model];
    return because(@"seen", @"You\u2019ve already seen this video");
}

// TikTok's label, and what makers write themselves. "#ai" alone is not here: people who talk about it use that too.
+ (NSString *)whyAI:(id)model {
    NSInteger label = sovInteger(sovValue(model, @"aigcInfoModel"), @"aigcLabelType");       // AigcLabelType: Unknown, Manual, Auto
    if (label == 1) return @"The creator says it\u2019s AI";
    if (label == 2) return @"Labeled as AI";
    if (sovBool(sovValue(model, @"aigcInfoModel"), @"createByAI")) return @"Made with AI";          // seen together with 1 and 2 on the phone
    static NSSet *tags; static dispatch_once_t once;
    dispatch_once(&once, ^{ tags = [NSSet setWithArray:@[@"aigenerated", @"aivideo", @"aivideos", @"aiart", @"aianimation", @"aifilm", @"aimovie", @"aislop", @"aicat", @"aigirl", @"madewithai", @"sora", @"sora2", @"soraai", @"veo", @"veo3", @"googleveo3", @"klingai", @"midjourney", @"runwayml", @"hailuoai", @"ki", @"kivideo"]]; });
    id extras = sovValue(model, @"textExtras");
    if ([extras isKindOfClass:[NSArray class]]) for (id x in (NSArray *)extras) {
        NSString *tag = sovString(x, @"hashtagName").lowercaseString;
        if (tag && [tags containsObject:tag]) return [NSString stringWithFormat:@"Tagged #%@", tag];
    }
    return nil;
}

+ (SovereignReason *)reasonToDrop:(id)model {
    NSString *ai = model && [SovereignManager on:@"sov_drop_ai"] ? [self whyAI:model] : nil;
    if (ai) return because(@"ai", ai);
    if (!model || ![SovereignManager feedFilterEnabled]) return nil;

    if ([SovereignManager dropPhotoPosts] && sovValue(model, @"photoAlbum")) return because(@"photo", @"Photo post");

    NSInteger least = [SovereignManager minDurationSec], most = [SovereignManager maxDurationSec];
    if (least > 0 || most > 0) {
        double seconds = sovInteger(sovValue(model, @"video"), @"duration") / 1000.0;   // milliseconds
        if (seconds > 0 && least > 0 && seconds < least) return because(@"short", [@"Shorter than " stringByAppendingString:length(least)]);
        if (seconds > 0 && most > 0 && seconds > most) return because(@"long", [@"Longer than " stringByAppendingString:length(most)]);
    }

    NSArray<NSString *> *words = [SovereignManager keywordBlocklist];
    if (words.count) {
        NSString *caption = [NSString stringWithFormat:@"%@ %@", sovString(model, @"title") ?: @"", sovString(model, @"descriptionString") ?: @""].lowercaseString;
        for (NSString *w in words) if ([caption containsString:w]) return because(@"word", [NSString stringWithFormat:@"Caption has \"%@\"", w]);
    }

    NSArray<NSString *> *creators = [SovereignManager creatorBlocklist];
    if (creators.count) {
        id author = sovValue(model, @"author");
        for (NSString *key in @[@"customID", @"nickname", @"socialName"]) {
            NSString *name = sovString(author, key).lowercaseString;
            if (name && ([creators containsObject:name] || [creators containsObject:[@"@" stringByAppendingString:name]])) {
                BOOL bare = [key isEqual:@"nickname"] || [name hasPrefix:@"@"];
                return because(@"creator", [NSString stringWithFormat:@"You blocked %@%@", bare ? @"" : @"@", name]);
            }
        }
    }

    NSArray<NSString *> *tags = [SovereignManager hashtagBlocklist];
    id extras = tags.count ? sovValue(model, @"textExtras") : nil;
    if ([extras isKindOfClass:[NSArray class]]) {
        for (id extra in (NSArray *)extras) {
            NSString *tag = sovString(extra, @"hashtagName").lowercaseString;
            if (tag && ([tags containsObject:tag] || [tags containsObject:[@"#" stringByAppendingString:tag]])) return because(@"hashtag", [@"You blocked #" stringByAppendingString:tag]);
        }
    }
    return nil;
}

@end
