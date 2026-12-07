#import <Cocoa/Cocoa.h>
#import "AppDelegate.h"

int main(int argc, const char *argv[]) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSApplication *app = [NSApplication sharedApplication];
    AppDelegate *d = [[AppDelegate alloc] init];
    [app setDelegate:d];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app run];
    [d release];
    [pool drain];
    return 0;
}
