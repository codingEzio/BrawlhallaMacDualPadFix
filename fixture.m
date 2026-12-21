#define main playerMain
#import "main.m"
#undef main
int main(int argc, char **argv) {
  @autoreleasepool {
    NSString *suite = [@"test.PlayerTwo." stringByAppendingString:NSUUID.UUID.UUIDString];
    setup(suite);
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    Player *app = [Player new];
    [app setValue:@"offline" forKey:@"state"];
    [app setValue:mapping() forKey:@"map"];
    [app setValue:@YES forKey:@"allowed"];
    for (NSString *style in @[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]) {
      NSApp.appearance = [NSAppearance appearanceNamed:style];
      NSMenu *menu = [NSMenu new];
      [app menuNeedsUpdate:menu];
      NSMenu *bindings = [menu itemWithTitle:@"自定义按键"].submenu;
      assert(bindings && bindings.numberOfItems == 21);
      NSMenuItem *a = [bindings itemWithTitle:@"A    →    Up"];
      assert(a && a.submenu.numberOfItems == keyNames.count);
      [a.submenu performActionForItemAtIndex:[a.submenu indexOfItemWithTitle:@"Space"]];
      assert([mapping()[@"A"] isEqual:@"Space"]);
      [app reset];
      assert([mapping()[@"A"] isEqual:@"Up"]);
      BindingsPanel *panel = [BindingsPanel new];
      panel.owner = app;
      NSView *v = panel.view;
      NSWindow *window = [[NSWindow alloc] initWithContentRect:v.bounds
                                                     styleMask:NSWindowStyleMaskBorderless
                                                       backing:NSBackingStoreBuffered
                                                         defer:NO];
      window.contentView = v;
      window.appearance = NSApp.appearance;
      [panel render:mapping() status:@"Xbox One 已连接" ready:YES allowed:YES paused:NO active:NO];
      [panel highlight:1 << 4];
      if (argc == 2) {
        NSImage *logo =
            [[NSImage alloc] initWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
        assert(logo);
        [(NSImageView *)v.subviews.firstObject setImage:logo];
        [v layoutSubtreeIfNeeded];
        NSBitmapImageRep *bitmap = [v bitmapImageRepForCachingDisplayInRect:v.bounds];
        [v cacheDisplayInRect:v.bounds toBitmapImageRep:bitmap];
        NSData *png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        assert(([png writeToFile:[NSString stringWithFormat:@"Local/%@.png", style]
                      atomically:YES]));
      }
      NSPopUpButton *pick = panel.picks[@"A"];
      [pick selectItemWithTitle:@"空格"];
      [pick sendAction:pick.action to:pick.target];
      assert([mapping()[@"A"] isEqual:@"Space"]);
      [app reset];
      [panel render:mapping()
             status:@"等待 Xbox 通过 USB 连接"
              ready:NO
            allowed:NO
             paused:NO
             active:NO];
      assert(!panel.repair.hidden && !panel.power.enabled);
      NSLog(@"%@ menu %@, bindings %@", style, NSStringFromSize(menu.size),
            NSStringFromSize(bindings.size));
    }
    [prefs removePersistentDomainForName:suite];
  }
}
