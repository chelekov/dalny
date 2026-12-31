#import <Cocoa/Cocoa.h>
#import "AppDelegate.h"
#import "DalnyCLI.h"

int main(int argc, const char* argv[])
{
	@autoreleasepool
	{
		if ([DalnyCLI shouldHandleArguments:argc argv:argv])
			return [DalnyCLI runWithArguments:argc argv:argv];
		NSApplication* app = [NSApplication sharedApplication];
		AppDelegate* delegate = [AppDelegate new];
		app.delegate = delegate;
		[app run];
	}
	return 0;
}
