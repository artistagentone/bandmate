// Bandmate is a paid add-on. It plays only with an Agent One pass signed by the account service.
#import <Foundation/Foundation.h>

/// YES when `pass` is a genuine, current Agent One pass that includes Bandmate.
BOOL AgentOnePassUnlocks(NSString* pass, NSDate* now);
/// Keeps `pass` if it unlocks, so Bandmate also opens without Agent One running.
BOOL AgentOneStorePass(NSString* pass);
BOOL AgentOneUnlocked(void);
