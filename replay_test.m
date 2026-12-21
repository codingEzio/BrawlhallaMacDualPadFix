#import "Mapping.h"
#import <ApplicationServices/ApplicationServices.h>
static BOOL foreground = YES;
@interface Sim : NSObject
+ (instancetype)sharedWorkspace;
@property(readonly) NSRunningApplication *frontmostApplication;
@end
@implementation Sim
- (BOOL)accessibilityDisplayShouldReduceMotion {
  return YES;
}
- (BOOL)openURL:(NSURL *)url {
  abort();
}
- (NSNotificationCenter *)notificationCenter {
  return nil;
}
+ (instancetype)sharedWorkspace {
  static Sim *s;
  if (!s)
    s = [Sim new];
  return s;
}
- (NSRunningApplication *)frontmostApplication {
  return foreground ? (id)self : nil;
}
- (NSString *)bundleIdentifier {
  return gameID;
}
- (pid_t)processIdentifier {
  return 4321;
}
- (BOOL)isTerminated {
  return NO;
}
@end
static int eventsSeen;
static int last;
static void capture(pid_t pid, CGEventRef e) {
  assert(pid == 4321);
  eventsSeen++;
  last = (int)CGEventGetIntegerValueField(e, kCGKeyboardEventKeycode) *
         (CGEventGetType(e) == kCGEventKeyDown ? 1 : -1);
}
#define NSWorkspace Sim
#define CGPreflightPostEventAccess() YES
#define CGEventPostToPid capture
#define main playerMain
#import "main.m"
#undef main
int main() {
  @autoreleasepool {
    NSString *suite = NSUUID.UUID.UUIDString;
    setup(suite);
    Player *app = [Player new];
    [app setValue:@"offline" forKey:@"state"];
    [app load];
    uint8_t b[18] = {32};
#define SEND(m, d)                                                                                 \
  b[4] = (m);                                                                                      \
  b[5] = (d);                                                                                      \
  [app input:@"ready" mask:decode(b)]
    SEND(0, 0);
    SEND(64, 0);
    assert(last == 8);
    SEND(0, 0);
    assert(last == -8);
    SEND(16, 0);
    assert(last == 126);
    SEND(16, 1);
    SEND(0, 1);
    assert(eventsSeen == 3);
    foreground = NO;
    [app refresh];
    assert(last == -126);
    SEND(64, 0);
    assert(eventsSeen == 4);
    foreground = YES;
    [app refresh];
    SEND(64, 0);
    assert(eventsSeen == 4);
    SEND(0, 0);
    SEND(0, 4);
    assert(last == 123);
    [app toggle];
    assert(last == -123);
    SEND(0, 8);
    assert(eventsSeen == 6);
    [app toggle];
    SEND(0, 0);
    SEND(0, 8);
    assert(last == 124);
    [app input:@"offline" mask:0];
    assert(last == -124);
    SEND(0, 0);
    update(@"A", @"Space");
    [app load];
    SEND(16, 0);
    assert(last == 49);
    [app sleeping:nil];
    assert(last == -49);
    assert(eventsSeen == 10);
    [prefs removePersistentDomainForName:suite];
    puts("PASS 10 generated key transitions, focus, shared binding, pause/resume, disconnect, "
         "remap, sleep. No external events.");
  }
}
