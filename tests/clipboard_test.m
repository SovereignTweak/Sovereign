// Hide what you copied. On a clipboard of its own: the Mac's is nobody's business.
#import "SovereignClipboard.h"
#import "SovereignManager.h"

static int failed;
static void check(BOOL ok, NSString *what) { printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String); failed += !ok; }

int main(void) { @autoreleasepool {
    UIPasteboard *mine = [UIPasteboard pasteboardWithUniqueName], *other = [UIPasteboard pasteboardWithUniqueName];
    mine.string = @"noodles"; other.string = @"soup";
    printf("-- the class iOS hands out: %s\n", NSStringFromClass(mine.class).UTF8String);
    [SovereignClipboard install];
    SovereignClipboard.watched = mine.name;
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud setBool:NO forKey:@"sov_pasteboardBlock"];
    check([mine.string isEqual:@"noodles"] && mine.hasStrings && mine.numberOfItems == 1, @"off: it is there");
    [ud setBool:YES forKey:@"sov_pasteboardBlock"];
    NSString *type = @"public.utf8-plain-text";
    check(!mine.string && !mine.strings.count && !mine.URL && !mine.items.count && !mine.itemProviders.count, @"on: nothing, in every kind");
    check(![mine dataForPasteboardType:type] && ![mine valueForPasteboardType:type], @"nor by its type");
    check(!mine.hasStrings && !mine.numberOfItems && ![mine containsPasteboardTypes:@[type]], @"and it does not even say that there is something");
    check([other.string isEqual:@"soup"], @"TikTok's own named ones are left alone");
    mine.string = @"ramen";
    [ud setBool:NO forKey:@"sov_pasteboardBlock"];
    check([mine.string isEqual:@"ramen"], @"copying in TikTok works all the time");
    [ud removeObjectForKey:@"sov_pasteboardBlock"];
    [UIPasteboard removePasteboardWithName:mine.name]; [UIPasteboard removePasteboardWithName:other.name];
    printf(failed ? "\n%d failed\n" : "\nall good\n", failed);
    return failed;
} }
