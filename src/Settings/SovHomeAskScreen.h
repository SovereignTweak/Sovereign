// One page of settings, as questions (SovHomeAsk.h). The last row leads to every switch of the page.
#import "SovHomeUI.h"

@interface SovHomeAskScreen : SovHomeList
- (instancetype)initWithPage:(NSString *)page;
- (instancetype)initWithPage:(NSString *)page at:(NSString *)question;     // opens there
@end
