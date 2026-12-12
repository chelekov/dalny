#import <Foundation/Foundation.h>
#import "Server.h"

NS_ASSUME_NONNULL_BEGIN

/* xrdp checks and repair over SSH, for a session that cannot reach the desktop although SSH works.
 * Both calls block (run them off the main thread) and never ask about host keys: the session has
 * confirmed the key already. log is called from the calling thread. */
@interface ServerDoctor : NSObject
/* nil when xrdp looks fine or could not be checked; otherwise a Russian sentence naming the problem. */
+ (nullable NSString*)diagnoseServer:(DalnyServer*)server log:(void (^)(NSString* line))log;
/* Restarts xrdp-sesman and xrdp with `sudo -n` (needs the rule from README «Починка xrdp из
 * Дальнего»). nil on success; otherwise a Russian sentence saying what to do. */
+ (nullable NSString*)repairServer:(DalnyServer*)server log:(void (^)(NSString* line))log;
@end

NS_ASSUME_NONNULL_END
