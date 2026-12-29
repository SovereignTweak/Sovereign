// Sovereign's own names, kept out of what TikTok writes down about its screens.
#import <Foundation/Foundation.h>

BOOL SovIsOurs(id object);        // an object of a class that is in this tweak
// Text, or a list or dictionary of it, that contains one of those class names as a whole
// word, or the name of the tweak's file. Any thread.
BOOL SovNamesUs(id value);
BOOL SovIsSigning(NSString *name, NSString *type);        // asks for the profile the app was signed with
