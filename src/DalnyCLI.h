#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface DalnyCLI : NSObject
+ (BOOL)shouldHandleArguments:(int)argc argv:(const char* _Nonnull const* _Nonnull)argv;
+ (int)runWithArguments:(int)argc argv:(const char* _Nonnull const* _Nonnull)argv;
@end

NS_ASSUME_NONNULL_END
