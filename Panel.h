#import "Mapping.h"

static NSImage *padMark(BOOL ready) {
  NSImage *image = [NSImage imageWithSize:NSMakeSize(21, 18)
                                  flipped:YES
                           drawingHandler:^BOOL(NSRect rect) {
                             NSBezierPath *p = [NSBezierPath bezierPath];
                             [p moveToPoint:NSMakePoint(5, 3)];
                             [p lineToPoint:NSMakePoint(16, 3)];
                             [p curveToPoint:NSMakePoint(20, 13)
                                 controlPoint1:NSMakePoint(19, 3)
                                 controlPoint2:NSMakePoint(19, 9)];
                             [p curveToPoint:NSMakePoint(16, 15)
                                 controlPoint1:NSMakePoint(20.5, 16)
                                 controlPoint2:NSMakePoint(18, 17)];
                             [p lineToPoint:NSMakePoint(13, 12)];
                             [p lineToPoint:NSMakePoint(8, 12)];
                             [p lineToPoint:NSMakePoint(5, 15)];
                             [p curveToPoint:NSMakePoint(1, 13)
                                 controlPoint1:NSMakePoint(3, 17)
                                 controlPoint2:NSMakePoint(.5, 16)];
                             [p curveToPoint:NSMakePoint(5, 3)
                                 controlPoint1:NSMakePoint(2, 9)
                                 controlPoint2:NSMakePoint(2, 3)];
                             [p closePath];
                             [NSColor.blackColor set];
                             if (ready)
                               [p fill];
                             else {
                               p.lineWidth = 1.45;
                               [p stroke];
                             }
                             CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
                             if (ready)
                               CGContextSetBlendMode(ctx, kCGBlendModeClear);
                             CGContextFillRect(ctx, CGRectMake(4, 7, 5, 1.6));
                             CGContextFillRect(ctx, CGRectMake(5.7, 5.3, 1.6, 5));
                             CGContextFillEllipseInRect(ctx, CGRectMake(12, 8, 2.25, 2.25));
                             CGContextFillEllipseInRect(ctx, CGRectMake(14.8, 5.3, 2.25, 2.25));
                             if (ready)
                               CGContextFillRect(ctx, CGRectMake(10, 3, 1, 9));
                             return YES;
                           }];
  image.template = YES;
  image.accessibilityDescription = @"Player Two";
  return image;
}
@interface PadSurface : NSView
@end
@implementation PadSurface
- (BOOL)isFlipped {
  return YES;
}
@end
static NSTextField *caption(NSView *view, NSString *text, NSRect rect, CGFloat size, BOOL bold) {
  NSTextField *field = [NSTextField labelWithString:text];
  field.frame = rect;
  field.font = [NSFont systemFontOfSize:size
                                 weight:bold ? NSFontWeightSemibold : NSFontWeightRegular];
  field.textColor = bold ? NSColor.labelColor : NSColor.secondaryLabelColor;
  [view addSubview:field];
  return field;
}
static NSButton *actionButton(NSView *view, NSString *name, NSRect rect, id owner, SEL action) {
  NSButton *button = [NSButton buttonWithTitle:name target:owner action:action];
  button.frame = rect;
  button.bezelStyle = NSBezelStyleRounded;
  [view addSubview:button];
  return button;
}
static void rule(NSView *view, CGFloat y) {
  NSBox *line = [NSBox new];
  line.boxType = NSBoxSeparator;
  line.frame = NSMakeRect(16, y, 360, 1);
  [view addSubview:line];
}
static NSString *keyLabel(NSString *k) {
  return @{
    @"Left" : @"←",
    @"Right" : @"→",
    @"Up" : @"↑",
    @"Down" : @"↓",
    @"Return" : @"↵",
    @"Space" : @"空格",
    @"Off" : @"关闭"
  }[k]
             ?: k;
}
@interface BindingsPanel : NSViewController
@property(weak) id owner;
@property NSSwitch *power;
@property NSTextField *detail, *activity;
@property NSButton *repair, *reset;
@property NSMutableDictionary *picks, *labels;
@end
@implementation BindingsPanel
- (void)loadView {
  self.view = [[PadSurface alloc] initWithFrame:NSMakeRect(0, 0, 392, 472)];
  NSView *v = self.view;
  NSImageView *logo = [[NSImageView alloc] initWithFrame:NSMakeRect(12, 10, 52, 52)];
  logo.imageScaling = NSImageScaleProportionallyUpOrDown;
  logo.image = NSApp.applicationIconImage;
  [v addSubview:logo];
  caption(v, @"Player Two", NSMakeRect(71, 14, 220, 23), 18, YES);
  _detail = caption(v, @"", NSMakeRect(71, 38, 260, 19), 12, NO);
  _power = [[NSSwitch alloc] initWithFrame:NSMakeRect(332, 24, 43, 25)];
  _power.target = _owner;
  _power.action = @selector(toggle);
  [_power setAccessibilityLabel:@"启用手柄映射"];
  [v addSubview:_power];
  rule(v, 69);
  _activity = caption(v, @"", NSMakeRect(18, 81, 270, 21), 13, YES);
  _repair = actionButton(v, @"重新连接", NSMakeRect(289, 75, 90, 30), _owner, @selector(reconnect));
  _picks = [NSMutableDictionary dictionary];
  _labels = [NSMutableDictionary dictionary];
  NSArray *sections = @[ @"方向键 · 左摇杆", @"动作键", @"肩键 · 扳机", @"菜单 · 摇杆按下" ];
  NSArray *order = @[
    @"Up", @"Left", @"Down", @"Right", @"A", @"B", @"X", @"Y", @"LB", @"RB", @"LT", @"RT", @"Menu",
    @"View", @"LS", @"RS"
  ];
  NSDictionary *names = @{
    @"Left" : @"←  左",
    @"Right" : @"→  右",
    @"Up" : @"↑  上",
    @"Down" : @"↓  下",
    @"LS" : @"L3",
    @"RS" : @"R3"
  };
  for (int g = 0; g < 4; g++) {
    CGFloat x = 18 + (g % 2) * 187, y = 112 + (g / 2) * 154;
    caption(v, sections[g], NSMakeRect(x, y, 163, 18), 11.5, NO);
    for (int i = 0; i < 4; i++) {
      NSString *name = order[4 * g + i];
      CGFloat top = y + 21 + i * 30;
      NSTextField *label =
          caption(v, names[name] ?: name, NSMakeRect(x + 3, top + 4, 74, 20), 13, YES);
      _labels[name] = label;
      NSPopUpButton *pick = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(x + 78, top, 92, 26)
                                                       pullsDown:NO];
      pick.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightMedium];
      pick.identifier = name;
      [pick setAccessibilityLabel:[name stringByAppendingString:@" 映射键"]];
      for (NSString *key in keyNames) {
        [pick addItemWithTitle:keyLabel(key)];
        pick.lastItem.representedObject = key;
      }
      pick.target = self;
      pick.action = @selector(picked:);
      _picks[name] = pick;
      [v addSubview:pick];
    }
  }
  rule(v, 414);
  _reset = actionButton(v, @"恢复默认按键", NSMakeRect(13, 426, 121, 32), _owner, @selector(reset));
  actionButton(v, @"退出", NSMakeRect(307, 426, 72, 32), _owner, @selector(quit));
}
- (void)picked:(NSPopUpButton *)sender {
  NSMenuItem *change = [NSMenuItem new];
  change.representedObject = @[ sender.identifier, sender.selectedItem.representedObject ];
  [NSApp sendAction:@selector(configure:) to:_owner from:change];
}
- (void)highlight:(unsigned)mask {
  for (NSUInteger i = 0; i < buttons.count; i++) {
    NSTextField *label = _labels[buttons[i]];
    label.textColor = (mask & (1u << i)) ? NSColor.systemOrangeColor : NSColor.labelColor;
  }
}
- (void)render:(NSDictionary *)map
        status:(NSString *)status
         ready:(BOOL)ready
       allowed:(BOOL)allowed
        paused:(BOOL)paused
        active:(BOOL)active {
  [self view];
  _detail.stringValue = status;
  NSDictionary *actions = @{
    @"A" : @"跳跃",
    @"B" : @"重击",
    @"X" : @"轻击",
    @"Y" : @"重击",
    @"LB" : @"拾取",
    @"RB" : @"拾取",
    @"LT" : @"闪避",
    @"RT" : @"闪避"
  };

  _power.state = paused ? NSControlStateValueOff : NSControlStateValueOn;
  _power.enabled = allowed;
  _repair.hidden = allowed && ready;
  _repair.title = allowed ? @"重新连接" : @"去授权";
  _repair.action = allowed ? @selector(reconnect) : @selector(permission);
  _activity.stringValue = !allowed ? @"需要系统授权才能发送按键"
                          : paused ? @"映射已暂停"
                          : !ready ? @"Brawlhalla · 等待手柄"
                          : active ? @"正在控制 Brawlhalla"
                                   : @"仅在 Brawlhalla 前台生效";
  _reset.enabled = NO;
  for (NSUInteger i = 0; i < buttons.count; i++) {
    NSString *name = buttons[i], *k = map[name];
    NSPopUpButton *p = _picks[name];
    if (actions[name]) {
      NSTextField *label = _labels[name];
      label.stringValue = [k isEqual:defaultsList[i]]
                              ? [NSString stringWithFormat:@"%@   %@", name, actions[name]]
                              : name;
      label.toolTip = @"按 Brawlhalla 默认键位显示";
    }
    [p selectItemAtIndex:[keyNames indexOfObject:k]];
    if (![k isEqual:defaultsList[i]])
      _reset.enabled = YES;
  }
}
@end
