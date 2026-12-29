// A video as a note: the ingredients of a recipe, and nothing that only looks like one.
#import "../src/SovereignNote.h"
#import "../src/SovereignJournal.h"
#import "../src/SovereignManager.h"
#import "../src/Settings/SovHomeCatalog.h"

#define MODEL(name, ...) @interface name : NSObject __VA_ARGS__ @end @implementation name @end
MODEL(AWEUserModel, @property NSString *customID, *nickname, *userID;)
MODEL(AWEAwemeModel, @property NSString *itemID, *descriptionString, *lineBreakCaptionJSONString; @property AWEUserModel *author; @property id photoAlbum;)

static int failed;
static void check(BOOL ok, NSString *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what.UTF8String);
    failed += !ok;
}
static void same(NSString *got, NSString *want, NSString *what) { check([got isEqualToString:want], [got isEqualToString:want] ? what : [NSString stringWithFormat:@"%@\n--- got\n%@\n--- want\n%@", what, got, want]); }
static NSString *list(NSString *caption, NSString *said) {
    SovIngredients *i = sovIngredients(caption, said);
    return i ? [(i.listed ? @"* " : @"") stringByAppendingString:[i.list componentsJoinedByString:@" | "]] : @"none";
}

static void recipes(void) {
    // Said, the way speech recognition writes it.
    same(list(@"the only noodles you need #noodles #recipe",
              @"okay so in a bowl you want two tablespoons of soy sauce, one tablespoon of black vinegar, a teaspoon of sugar and half a teaspoon of salt. Then three cloves of garlic, minced. Boil 200 grams of noodles and then you stir all of that together in the pan. Add another tablespoon of chili oil on top."),
         @"2 tablespoons soy sauce | 1 tablespoon black vinegar | 1 teaspoon sugar | 1/2 teaspoon salt | 3 cloves garlic | 200 grams noodles | 1 tablespoon chili oil", @"what was said, with amounts");
    same(list(@"", @"preheat the oven to 350. you're gonna need a cup and a half of flour and one and a half cups of brown sugar two large eggs a stick of butter and a quarter cup of milk whisk it until it comes together then bake it for 20 minutes"),
         @"1 1/2 cup flour | 1 1/2 cups brown sugar | 2 large eggs | 1 stick butter | 1/4 cup milk", @"without any full stops as well");
    same(list(@"", @"Add 2 to 3 cups of chicken stock. Add 1/2 cup heavy cream. Add 1 1/2 teaspoons smoked paprika. Simmer it, then stir in a handful of spinach and a pinch of nutmeg."),
         @"2 to 3 cups chicken stock | 1/2 cup heavy cream | 1 1/2 teaspoons smoked paprika | 1 handful spinach | 1 pinch nutmeg", @"figures, fractions and handfuls");
    same(list(@"", @"add two cups of flour to the bowl. so that's two cups of flour. Now one cup of water and stir, and a teaspoon of yeast. knead the dough and let it rest"),
         @"2 cups flour | 1 cup water | 1 teaspoon yeast", @"said twice is listed once");

    same(list(@"", @"in your crock pot you're gonna put a pound and a half of chicken breasts one 14 ounce can of corn two 15 oz cans of white beans drained and rinsed a 4 ounce can of green chilis 2 cups of chicken broth a tablespoon of cumin and then cook on low for eight hours shred the chicken and stir in 8 ounces of cream cheese"),
         @"1 1/2 pound chicken breasts | 1 14 ounce can corn | 2 15 oz cans white beans | 1 4 ounce can green chilis | 2 cups chicken broth | 1 tablespoon cumin | 8 ounces cream cheese", @"cans with a size");
    same(list(@"", @"for this salsa I'm using six roma tomatoes, two jalapenos, half an onion and four cloves of garlic. Everything goes on a sheet tray and under the broiler. Then into the blender with a handful of cilantro, the juice of one lime and a teaspoon of salt."),
         @"6 roma tomatoes | 2 jalapenos | 1/2 onion | 4 cloves garlic | 1 handful cilantro | 1 lime | 1 teaspoon salt", @"things that are counted");
    same(list(@"", @"two ounces of tequila one ounce of lime juice and an ounce of triple sec shake it with ice and strain it into a glass"), @"2 ounces tequila | 1 ounce lime juice | 1 ounce triple sec", @"a drink");

    // Written.
    same(list(@"Crispy chilli oil noodles\n\nIngredients:\n- 200g noodles\n- 2 tbsp soy sauce\n- 1 tbsp black vinegar\n- Spring onions, sliced\n- Salt to taste\n\nMethod:\n1. Boil the noodles\n2. Mix it all\n#noodles #dinner", @""),
         @"* 200g noodles | 2 tbsp soy sauce | 1 tbsp black vinegar | Spring onions, sliced | Salt to taste", @"the maker's own list, word for word");
    same(list(@"Best brownies! Ingredients: 1 cup sugar, 1/2 cup butter (melted, not hot), 2 eggs, 1,5 dl cocoa, pinch of salt. Instructions: mix, bake 25 min at 180C. #brownies", @""),
         @"* 1 cup sugar | 1/2 cup butter (melted, not hot) | 2 eggs | 1,5 dl cocoa | pinch of salt", @"in one line");
    same(list(@"INGREDIENTS\n\nFor the dough:\n500 g flour\n7 g yeast\n\nFor the sauce:\n1 can tomatoes\n\nEnjoy!!", @""),
         @"* For the dough: | 500 g flour | 7 g yeast | For the sauce: | 1 can tomatoes", @"in parts, with their headings");
    same(list(@"Zutaten:\n250 g Mehl\n3 Eier\n1 Prise Salz\n\nZubereitung:\nAlles mischen", @""), @"* 250 g Mehl | 3 Eier | 1 Prise Salz", @"in German");
    same(list(@"My grandmother's dal \U0001F35B 1 cup red lentils \U0001F35B 3 cups water \U0001F35B 1 tsp turmeric \U0001F35B 2 tbsp ghee. Boil the lentils, fry the spices, stir. #recipe", @"this one is from my grandmother"),
         @"1 cup red lentils | 3 cups water | 1 tsp turmeric | 2 tbsp ghee", @"amounts in a caption without a heading");

    // Not a recipe, or not enough to go by.
    for (NSArray *n in @[
        @[@"macros", @"this lunch has 40 grams of protein, 30 grams of carbs and 12 grams of fat, I cook it in the pan every day and it is so easy to bake"],
        @[@"weight", @"I lost 20 pounds of fat in 3 months. I drink two cups of coffee a day and lift 45 pounds, and I cook at home"],
        @[@"money", @"he paid 30 pounds for it and then 2 pounds of that went to tax, a couple of people cooked something, the pan was hot"],
        @[@"glue", @"mix two cups of resin with one cup of hardener and a teaspoon of pigment, pour it into the mold and let it cure"],
        @[@"a word or two", @"add a cup of water and stir it. bake it."],
        @[@"no amounts", @"I fry the onions in the pan, then the garlic goes in, stir, and simmer the tomatoes until it is thick"],
        @[@"news", @"a couple of people said that one of the three men was seen at the scene in the kitchen, and the oven was on"],
        @[@"network", @"5G is not 4G. 5 g of data for two people. I cook and bake"],
        @[@"nothing", @""],
        @[@"shopping", @"come grocery shopping with me at Costco I got a two pound bag of rice, three pounds of ground beef, a dozen eggs, two avocados and some toast for my kids because they never eat what I cook"],
        @[@"a laboratory", @"we take 5 grams of sodium hydroxide and dissolve it in 100 milliliters of water then stir it for ten minutes and heat it to 80 degrees in the oven and then add 2 grams of the polymer"],
        @[@"a diet", @"what I eat in a day, breakfast is three eggs and two slices of bacon with half an avocado, lunch is a cup of soup I made, I just boil it, and dinner is eight ounces of steak from the grill"],
        @[@"perfume", @"it smells like a cup of coffee in a bakery with two or three slices of toast and a pinch of cinnamon it is like somebody baked a cake in the oven and I love it"],
        @[@"weed killer", @"mix one cup of vinegar with a gallon of water and a tablespoon of dish soap, stir it and pour it in a spray bottle, then you spray the weeds next to the pot"],
        @[@"paint", @"start with two cups of white glue then add one cup of water and a tablespoon of paint stir it well and pour it in the pan"],
        @[@"a dog", @"my dog weighs 60 pounds and he gets two cups of food in the morning, then a scoop of pumpkin and one egg on top, I put it in his bowl and stir it, he loves it"],
        @[@"history", @"a loaf of bread cost one million marks and a pound of butter was five times that. People would take a couple of bags of money to buy two eggs and they would cook on burning bank notes in the oven"],
    ]) same(list(@"", n[1]), @"none", [@"no list for: " stringByAppendingString:n[0]]);
    same(list(@"Ingredients: patience, love, and a little bit of chaos", @""), @"none", @"a joke is not a list");
    same(list(@"New serum! Key ingredients: niacinamide, zinc and hyaluronic acid. Use twice a day.", @""), @"none", @"nor is an advertisement");
    same(list(@"The secret ingredient is love. Ingredients are overrated.", @""), @"none", @"the word alone is not a list");
    same(list(@"Ingredients matter: we only buy from people we know and we have been doing that for thirty years, because it is right, and because it tastes better than anything else out there on the market today", @""), @"none", @"nor is a sentence");
    // Whatever arrives, it ends, and soon.
    NSMutableString *long_ = [NSMutableString string];
    for (int i = 0; i < 1500; i++) [long_ appendString:@"add a cup of flour and two eggs to the pan 3 "];
    NSTimeInterval began = NSProcessInfo.processInfo.systemUptime;
    sovIngredients(long_, long_);
    double ms = (NSProcessInfo.processInfo.systemUptime - began) * 1000;
    check(ms < 900, [NSString stringWithFormat:@"ten times more words than a long video has: %.0f ms", ms]);
    srandom(5);
    NSString *bits = @"0123456789/.,-:;() \n\u00BDgcup tbsp of a eggs Ingredients:\n#";
    for (int i = 0; i < 3000; i++) {
        NSMutableString *s = [@"Ingredients: " mutableCopy];
        for (int k = 0; k < 60; k++) [s appendString:[bits substringWithRange:NSMakeRange(random() % bits.length, 1)]];
        sovIngredients(s, s);
    }
    check(YES, @"3000 pieces of nonsense");
}

static NSArray<SovSaidLine *> *said(NSArray *l) {
    NSMutableString *f = [@"WEBVTT\n\n" mutableCopy];
    for (NSArray *x in l) [f appendFormat:@"00:%06.3f --> 00:%06.3f\n%@\n\n", [x[0] doubleValue], [x[1] doubleValue], x[2]];
    return sovReadCaptions([f dataUsingEncoding:NSUTF8StringEncoding]);
}

int main(void) { @autoreleasepool {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud removePersistentDomainForName:NSProcessInfo.processInfo.processName];
    [SovereignManager registerDefaults];
    recipes();

    // --- the note ---
    AWEAwemeModel *m = [AWEAwemeModel new];
    m.itemID = @"7588000000000000007";
    m.author = [AWEUserModel new]; m.author.customID = @"noodle.nook";
    m.descriptionString = @"Chilli oil noodles. Ready in ten minutes, I promise. #noodles #recipe #fyp";
    NSArray *talk = said(@[@[@0.2, @3, @"boil 200 grams of noodles."], @[@3.1, @6, @"Two tablespoons of soy sauce,"], @[@6.1, @9, @"a teaspoon of sugar."], @[@9.1, @12, @"Stir it all in the pan."]]);
    SovNote *n = [SovNote noteFor:m lines:talk];
    same(n.text, @"Chilli oil noodles\nBy @noodle.nook\nhttps://www.tiktok.com/@noodle.nook/video/7588000000000000007\n\n"
                 @"Ingredients with amounts\n- 200 grams noodles\n- 2 tablespoons soy sauce\n- 1 teaspoon sugar\n\n"
                 @"Caption\nChilli oil noodles. Ready in ten minutes, I promise.\n\n"
                 @"What was said\nboil 200 grams of noodles. Two tablespoons of soy sauce, a teaspoon of sugar. Stir it all in the pan.", @"title, who, link, ingredients, caption, words");

    m.lineBreakCaptionJSONString = @"[\"Weeknight noodles\", \"\", \"Ingredients:\", \"200g noodles\", \"2 tbsp soy sauce\", \"\", \"#noodles #dinner\"]";
    n = [SovNote noteFor:m lines:nil];
    same(n.text, @"Weeknight noodles\nBy @noodle.nook\nhttps://www.tiktok.com/@noodle.nook/video/7588000000000000007\n\nIngredients\n- 200g noodles\n- 2 tbsp soy sauce\n\n"
                 @"Caption\nWeeknight noodles\n\nIngredients:\n200g noodles\n2 tbsp soy sauce", @"the lines of the caption, the way they were written");
    for (NSString *bad in @[@"", @"{}", @"[", @"[1, null]", @"[\"\"]"]) {
        m.lineBreakCaptionJSONString = bad;
        if (![[SovNote noteFor:m lines:nil].title isEqual:@"Chilli oil noodles"]) check(NO, [@"or the plain caption: " stringByAppendingString:bad]);
    }
    m.lineBreakCaptionJSONString = nil;
    m.descriptionString = @"#fyp #xyz";
    n = [SovNote noteFor:m lines:said(@[@[@0, @2, @"hello there"]])];
    same(n.text, @"A video by @noodle.nook\nhttps://www.tiktok.com/@noodle.nook/video/7588000000000000007\n\nWhat was said\nhello there", @"hashtags are not a caption");
    check(!n.empty && [SovNote noteFor:m lines:nil].empty, @"nothing to say: no note");
    m.descriptionString = @"wait for it";
    m.photoAlbum = @1;
    check([[SovNote noteFor:m lines:nil].text isEqual:@"wait for it\nBy @noodle.nook\nhttps://www.tiktok.com/@noodle.nook/photo/7588000000000000007"], @"a caption that is the title is not there twice");
    m.photoAlbum = nil;
    m.descriptionString = [@"" stringByPaddingToLength:300 withString:@"a very long caption without a stop " startingAtIndex:0];
    check([SovNote noteFor:m lines:nil].title.length <= 70 && [[SovNote noteFor:m lines:nil].title hasSuffix:@"\u2026"], @"a long title is cut at a word");
    m.descriptionString = [@"" stringByPaddingToLength:200 withString:@"\U0001F35C\U0001F468\u200D\U0001F373" startingAtIndex:0];
    check([[SovNote noteFor:m lines:nil].text dataUsingEncoding:NSUTF8StringEncoding] != nil, @"and never through the middle of a sign");
    m.author = nil; m.descriptionString = nil;
    check([[SovNote noteFor:m lines:said(@[@[@0, @2, @"hi"]])].text isEqual:@"A video\n\nWhat was said\nhi"], @"without a name or a link");

    NSMutableArray *talking = [NSMutableArray array];
    for (int i = 0; i < 40; i++) [talking addObject:@[@(i * 1.0), @(i * 1.0 + 0.9), i % 5 == 4 ? @"and that was that." : @"and then we go on"]];
    NSArray<NSString *> *paragraphs = [[[SovNote noteFor:nil lines:said(talking)].parts.lastObject[1] componentsSeparatedByString:@"\n\n"] copy];
    NSUInteger longest = 0;
    for (NSString *p in paragraphs) longest = MAX(longest, p.length);
    check(paragraphs.count == 3 || paragraphs.count == 2, [NSString stringWithFormat:@"long talk is cut into paragraphs (%lu, %lu characters at most)", (unsigned long)paragraphs.count, (unsigned long)longest]);
    check([paragraphs[0] hasSuffix:@"that was that."], @"at the end of a sentence");

    // --- the switch, and one from History ---
    [SovereignJournal install]; [SovereignSpoken install]; [SovNote install];
    NSString *group = nil;
    for (SovHomeGroup *g in [SovHomeCatalog groups]) for (NSDictionary *x in g.sections) if ([x[@"title"] isEqual:@"Turn a video into a note"]) group = g.title;
    check([SovNote isOn] && [group isEqual:@"Playing and saving"], [@"on by default, its settings are under " stringByAppendingString:group ?: @"nothing"]);
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    SovereignJournal *J = SovereignSpoken.shared.journal = [[SovereignJournal alloc] initWithFolder:tmp fullText:YES];
    [J start];
    [J write:@{@"item": @"42", @"handle": @"bakewithjo", @"caption": @"Sourdough, day 3 #bread", @"seconds": @12, @"at": [NSDate date]}];
    __block SovNote *old = nil, *gone = nil;
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    [SovNote noteForItem:@"42" lines:talk then:^(SovNote *x) { old = x; }];
    [SovNote noteForItem:@"43" lines:nil then:^(SovNote *x) { gone = x; }];
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    check([old.text hasPrefix:@"Sourdough, day 3\nBy @bakewithjo\nhttps://www.tiktok.com/@bakewithjo/video/42\n\nIngredients with amounts\n- 200 grams noodles"], [@"from History: " stringByAppendingString:old.text ?: @"nothing"]);
    check(gone && gone.empty, @"one that is not there has nothing");
    [NSFileManager.defaultManager removeItemAtPath:tmp error:nil];

    printf("\n%s\n", failed ? [NSString stringWithFormat:@"%d FAILED", failed].UTF8String : "all passed");
    return failed != 0;
} }
