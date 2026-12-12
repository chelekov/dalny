#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface Updater : NSObject
+ (NSString*)tokenAccount;
+ (void)checkSilently;
+ (void)checkInteractively;
/* Call when launch has finished: tells the update script the new copy started, so it keeps it.
 * Without this call within 90 s the script puts the previous copy back. */
+ (void)confirmLaunch;
@end

NS_ASSUME_NONNULL_END
