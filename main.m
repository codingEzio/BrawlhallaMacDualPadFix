#import "Mapping.h"
#import "Panel.h"
#import "USB.h"
#import <ApplicationServices/ApplicationServices.h>
@interface Player : NSObject <NSApplicationDelegate, NSMenuDelegate, NSPopoverDelegate>
@end
@implementation Player {
  NSStatusItem *item;
  NSPopover *popover;
  BindingsPanel *panel;
  id localClicks, outsideClicks;
  NSImage *idleMark, *liveMark;
  NSString *state;
  NSDictionary *map;
  NSIndexSet *held;
  NSRunningApplication *target;
  unsigned pending, blocked;
  BOOL allowed, paused;
  NSUInteger retries;
  NSUInteger presses;
}
- (void)emit:(NSUInteger)code down:(BOOL)down {
  if (!target || target.terminated)
    return;
  CGEventRef ev = CGEventCreateKeyboardEvent(NULL, (CGKeyCode)code, down);
  if (!ev)
    return;
  CGEventSetFlags(ev, code >= 123 ? kCGEventFlagMaskNumericPad | kCGEventFlagMaskSecondaryFn : 0);
  CGEventPostToPid(target.processIdentifier, ev);
  CFRelease(ev);
}
- (void)apply:(NSIndexSet *)next {
  [held enumerateIndexesUsingBlock:^(NSUInteger k, BOOL *stop) {
    if (![next containsIndex:k])
      [self emit:k down:NO];
  }];
  [next enumerateIndexesUsingBlock:^(NSUInteger k, BOOL *stop) {
    if (![self->held containsIndex:k])
      [self emit:k down:YES];
  }];
  held = next;
}
- (void)clear {
  [self apply:NSIndexSet.indexSet];
  blocked = pending;
}
- (void)refresh {
  [self clear];
  target = nil;
  allowed = CGPreflightPostEventAccess() || AXIsProcessTrusted();
  NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
  if (!paused && allowed && [front.bundleIdentifier isEqual:gameID])
    target = front;
  [self display];
}
- (NSString *)label {
  return @{
    @"offline" : @"等待 Xbox 通过 USB 连接",
    @"ready" : @"Xbox One 已连接",
    @"starting" : @"等待手柄输入",
    @"busy" : @"USB 被占用 · 请重新插入",
    @"error" : @"USB 读取中断 · 请重新连接"
  }[state];
}
- (void)display {
  BOOL ready = [state isEqual:@"ready"];
  NSString *title = [self label];
  item.button.image = ready && !paused && allowed ? liveMark : idleMark;
  if (popover.shown)
    [self renderPanel];
  item.button.toolTip = [@"Player Two · " stringByAppendingString:title];
  [prefs setObject:@{
    @"usb" : state,
    @"access" : @(allowed),
    @"active" : @(target != nil && ready),
    @"version" : NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"test",
    @"pid" : @(getpid()),
    @"inputSeen" : @(presses > 0),
    @"appliedMapping" : map,
    @"paused" : @(paused)
  }
            forKey:@"State"];
  [prefs synchronize];
}
- (void)input:(NSString *)status mask:(unsigned)mask {
  BOOL change = ![state isEqual:status];
  state = status;
  if (mask & ~pending)
    presses++;
  pending = mask;
  blocked &= mask;
  if (change) {
    [self refresh];
    retries = 0;
  }
  if ([status isEqual:@"ready"] && change)
    blocked = 0;
  if (!allowed && ![status isEqual:@"offline"] && ![prefs boolForKey:@"Requested"])
    [self permission];
  if (([status isEqual:@"busy"] || [status isEqual:@"error"]) && retries++ < 6) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC * (1 << retries)),
                   dispatch_get_main_queue(), ^{
                     if ([self->state isEqual:status])
                       retry();
                   });
  }
  if (target && NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier ==
                    target.processIdentifier)
    [self apply:keysFor(mask & ~blocked, map)];
  else
    [self clear];
  if (popover.shown)
    [panel highlight:mask];
  if (presses == 1 && mask)
    [self display];
}
- (void)load {
  [prefs synchronize];
  map = mapping();
  paused = [prefs boolForKey:@"Paused"];
  [self refresh];
}
- (void)configure:(NSMenuItem *)sender {
  NSArray *pair = sender.representedObject;
  if (update(pair[0], pair[1]))
    [self load];
}
- (void)toggle {
  [prefs setBool:!paused forKey:@"Paused"];
  [self load];
}
- (void)reset {
  resetMap();
  [self load];
}
- (void)reconnect {
  retry();
  [self refresh];
}
- (void)permission {
  if (CGPreflightPostEventAccess() || AXIsProcessTrusted()) {
    [self refresh];
    return;
  }
  if (![prefs boolForKey:@"Requested"]) {
    [prefs setBool:YES forKey:@"Requested"];
    [prefs synchronize];
    AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)
                                      @{(__bridge NSString *)kAXTrustedCheckOptionPrompt : @YES});
  } else
    [NSWorkspace.sharedWorkspace
        openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?"
                                     @"Privacy_Accessibility"]];
  [self refresh];
}
- (NSMenuItem *)add:(NSString *)title action:(SEL)action menu:(NSMenu *)menu {
  NSMenuItem *row = [menu addItemWithTitle:title action:action keyEquivalent:@""];
  row.target = self;
  row.enabled = action != NULL;
  return row;
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
  if (!allowed)
    [self refresh];
  [menu removeAllItems];
  [self add:[self label] action:NULL menu:menu];
  if (!allowed)
    [self add:@"授权 Player Two 模拟按键…" action:@selector(permission) menu:menu];
  else
    [self add:paused   ? @"已暂停"
              : target ? @"正在控制 Brawlhalla"
                       : @"仅在 Brawlhalla 前台生效"
        action:NULL
          menu:menu];
  [menu addItem:NSMenuItem.separatorItem];
  [self add:paused ? @"恢复映射" : @"暂停映射" action:@selector(toggle) menu:menu];
  if (![state isEqual:@"ready"])
    [self add:@"重新连接" action:@selector(reconnect) menu:menu];
  NSMenu *bindings = [NSMenu new];
  NSMenuItem *edit = [self add:@"自定义按键" action:NULL menu:menu];
  edit.submenu = bindings;
  edit.enabled = YES;
  NSDictionary *directions =
      @{@"Left" : @"← 左", @"Right" : @"→ 右", @"Up" : @"↑ 上", @"Down" : @"↓ 下"};
  for (NSString *b in buttons) {
    if ([@[ @"A", @"LB", @"Menu" ] containsObject:b])
      [bindings addItem:NSMenuItem.separatorItem];
    NSMenuItem *row =
        [self add:[NSString stringWithFormat:@"%@    →    %@", directions[b] ?: b, map[b]]
            action:NULL
              menu:bindings];
    NSMenu *options = [NSMenu new];
    row.submenu = options;
    row.enabled = YES;
    for (NSString *k in keyNames) {
      NSMenuItem *choice = [self add:[k isEqual:@"Off"] ? @"关闭" : k
                              action:@selector(configure:)
                                menu:options];
      choice.representedObject = @[ b, k ];
      if ([k isEqual:map[b]])
        choice.state = NSControlStateValueOn;
    }
  }
  [bindings addItem:NSMenuItem.separatorItem];
  [self add:@"恢复默认按键" action:@selector(reset) menu:bindings];
  [menu addItem:NSMenuItem.separatorItem];
  [self add:@"退出 Player Two" action:@selector(quit) menu:menu].keyEquivalent = @"q";
}
- (void)renderPanel {
  [panel render:map
         status:[self label]
          ready:[state isEqual:@"ready"]
        allowed:allowed
         paused:paused
         active:target != nil];
  [panel highlight:pending];
}
- (void)stopClicks {
  if (localClicks)
    [NSEvent removeMonitor:localClicks];
  if (outsideClicks)
    [NSEvent removeMonitor:outsideClicks];
  outsideClicks = nil;
  localClicks = nil;
}
- (void)popoverDidClose:(NSNotification *)note {
  [self stopClicks];
}
- (void)dismiss {
  [popover performClose:nil];
  if (popover.shown)
    [popover close];
  if (popover.shown)
    [panel.view.window orderOut:nil];
  if (!popover.shown)
    [self stopClicks];
}
- (void)openPanel:(NSStatusBarButton *)button {
  if (popover.shown) {
    [self dismiss];
    return;
  }
  if (NSApp.currentEvent.type == NSEventTypeRightMouseUp) {
    NSMenu *menu = [NSMenu new];
    menu.delegate = self;
    [menu popUpMenuPositioningItem:nil
                        atLocation:NSMakePoint(0, NSMinY(button.bounds))
                            inView:button];
    return;
  }
  if (!allowed)
    [self refresh];
  [self renderPanel];
  popover.animates = !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
  popover.contentSize = panel.view.frame.size;
  [popover showRelativeToRect:button.bounds ofView:button preferredEdge:NSRectEdgeMinY];
  if (!popover.shown)
    return;
  [self stopClicks];
  __weak Player *weakSelf = self;
  NSEventMask clicks =
      NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskOtherMouseDown;
  localClicks =
      [NSEvent addLocalMonitorForEventsMatchingMask:clicks | NSEventMaskKeyDown
                                            handler:^NSEvent *(NSEvent *event) {
                                              Player *owner = weakSelf;
                                              if (!owner)
                                                return event;
                                              if (event.type == NSEventTypeKeyDown) {
                                                if (event.keyCode == 53) {
                                                  [owner dismiss];
                                                  return nil;
                                                }
                                                return event;
                                              }
                                              NSWindow *w = event.window;
                                              if (w != owner->item.button.window &&
                                                  w != owner->panel.view.window &&
                                                  w.parentWindow != owner->panel.view.window &&
                                                  ![w isKindOfClass:NSPanel.class])
                                                [owner dismiss];
                                              return event;
                                            }];
  outsideClicks = [NSEvent
      addGlobalMonitorForEventsMatchingMask:clicks
                                    handler:^(NSEvent *event) {
                                      Player *owner = weakSelf;
                                      if (!owner)
                                        return;
                                      NSStatusBarButton *b = owner->item.button;
                                      NSRect frame = [b.window
                                          convertRectToScreen:[b convertRect:b.bounds toView:nil]];
                                      NSPoint location =
                                          event.window
                                              ? [event.window
                                                    convertPointToScreen:event.locationInWindow]
                                              : event.locationInWindow;
                                      if (!NSPointInRect(location, frame))
                                        [owner dismiss];
                                    }];
}
- (void)quit {
  [NSApp terminate:nil];
}
- (void)applicationWillTerminate:(NSNotification *)n {
  [self clear];
  [self stopClicks];
  [prefs removeObjectForKey:@"State"];
}
- (void)activated:(NSNotification *)n {
  [self refresh];
}
- (void)reload:(NSNotification *)n {
  [self load];
}
- (void)woke:(NSNotification *)n {
  [self reconnect];
}
- (void)sleeping:(NSNotification *)n {
  [self clear];
  target = nil;
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
  item = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
  idleMark = padMark(NO);
  liveMark = padMark(YES);
  item.button.target = self;
  item.button.action = @selector(openPanel:);
  [item.button sendActionOn:NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp];
  panel = [BindingsPanel new];
  panel.owner = self;
  popover = [NSPopover new];
  popover.behavior = NSPopoverBehaviorApplicationDefined;
  popover.contentViewController = panel;
  popover.delegate = self;
  state = @"offline";
  held = NSIndexSet.indexSet;
  [self load];
  NSNotificationCenter *space = NSWorkspace.sharedWorkspace.notificationCenter;
  [space addObserver:self
            selector:@selector(activated:)
                name:NSWorkspaceDidActivateApplicationNotification
              object:nil];
  [space addObserver:self
            selector:@selector(sleeping:)
                name:NSWorkspaceWillSleepNotification
              object:nil];
  [space addObserver:self
            selector:@selector(sleeping:)
                name:NSWorkspaceSessionDidResignActiveNotification
              object:nil];
  [space addObserver:self
            selector:@selector(woke:)
                name:NSWorkspaceSessionDidBecomeActiveNotification
              object:nil];
  [space addObserver:self selector:@selector(woke:) name:NSWorkspaceDidWakeNotification object:nil];
  [NSDistributedNotificationCenter.defaultCenter
             addObserver:self
                selector:@selector(reload:)
                    name:changed
                  object:nil
      suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
  report = ^(NSString *s, unsigned m) {
    [self input:s mask:m];
  };
  [NSThread detachNewThreadWithBlock:^{
    monitor();
  }];
}
@end
int main(int argc, char **argv) {
  @autoreleasepool {
    setup(domain);
    if (argc == 1 || !strncmp(argv[1], "-psn_", 5))
      prefs = NSUserDefaults.standardUserDefaults;
    if (argc > 1 && strncmp(argv[1], "-psn_", 5))
      return cli(NSProcessInfo.processInfo.arguments);
    NSApplication *app = NSApplication.sharedApplication;
    if ([NSRunningApplication runningApplicationsWithBundleIdentifier:domain].count > 1)
      return 0;
    [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
    __attribute__((objc_precise_lifetime)) Player *delegate = [Player new];
    app.delegate = delegate;
    [app run];
    return 0;
  }
}
