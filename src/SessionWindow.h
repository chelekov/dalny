#import <Cocoa/Cocoa.h>
#import "Server.h"

NS_ASSUME_NONNULL_BEGIN

@interface SessionWindow : NSWindowController
- (instancetype)initWithServer:(DalnyServer*)server;
@property(nonatomic, readonly) DalnyServer* server;
/* Main thread. Shows this window; reconnects at once if it was waiting or stopped. */
- (void)bringToFront;
@end

NS_ASSUME_NONNULL_END
