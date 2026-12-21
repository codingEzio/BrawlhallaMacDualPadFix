#import <AppKit/AppKit.h>
static NSString *const domain = @"com.alex.PlayerTwo";
static NSString *const gameID = @"BrawlhallaAir";
static NSString *const changed = @"com.alex.PlayerTwo.reload";
static NSArray *buttons, *defaultsList, *keyNames;
static NSDictionary *codes;
static NSUserDefaults *prefs;
static void setup(NSString *suite) {
  prefs = [[NSUserDefaults alloc] initWithSuiteName:suite];
  buttons = @[
    @"Left", @"Right", @"Up", @"Down", @"A", @"B", @"X", @"Y", @"LB", @"RB", @"LT", @"RT", @"Menu",
    @"View", @"LS", @"RS"
  ];
  defaultsList = @[
    @"Left", @"Right", @"Up", @"Down", @"Up", @"X", @"C", @"X", @"V", @"V", @"Z", @"Z", @"Return",
    @"Esc", @"Off", @"Off"
  ];
  keyNames = [@"Off Left Right Up Down Space Return Esc Tab A B C D E F G H I J K L M N O P Q R S "
              @"T U V W X Y Z 0 1 2 3 4 5 6 7 8 9" componentsSeparatedByString:@" "];
  codes = [NSDictionary dictionaryWithObjects:@[
    @(-1), @123, @124, @126, @125, @49, @36, @53, @48, @0,  @11, @8,  @2,  @14, @3,
    @5,    @4,   @34,  @38,  @40,  @37, @46, @45, @31, @35, @12, @15, @1,  @17, @32,
    @9,    @13,  @7,   @16,  @6,   @29, @18, @19, @20, @21, @23, @22, @26, @28, @25
  ]
                                      forKeys:keyNames];
}
static NSDictionary *mapping(void) {
  NSMutableDictionary *map = [NSMutableDictionary dictionaryWithObjects:defaultsList
                                                                forKeys:buttons];
  for (NSString *name in buttons) {
    id k = [prefs objectForKey:name];
    if ([k isKindOfClass:NSString.class] && codes[k])
      map[name] = k;
  }
  return map;
}
static BOOL update(NSString *button, NSString *key) {
  if (![buttons containsObject:button] || !codes[key])
    return NO;
  [prefs setObject:key forKey:button];
  return YES;
}
static void resetMap(void) {
  for (NSString *b in buttons)
    [prefs removeObjectForKey:b];
}
static unsigned decode(const uint8_t *b) {
  int x = (int16_t)(b[10] | b[11] << 8), y = (int16_t)(b[12] | b[13] << 8);
  unsigned m = b[4], d = b[5];
  return !!((d & 4) || x < -14000) | (!!((d & 8) || x > 14000) << 1) |
         (!!((d & 1) || y > 14000) << 2) | (!!((d & 2) || y < -14000) << 3) | (m & 240) |
         ((d & 48) << 4) | (!!(b[7] || b[6] > 100) << 10) | (!!(b[9] || b[8] > 100) << 11) |
         ((m & 12) << 10) | ((d & 192) << 8);
}
static NSIndexSet *keysFor(unsigned mask, NSDictionary *map) {
  NSMutableIndexSet *set = [NSMutableIndexSet indexSet];
  for (unsigned i = 0; i < buttons.count; i++)
    if (mask & (1u << i)) {
      int code = [codes[map[buttons[i]]] intValue];
      if (code >= 0)
        [set addIndex:code];
    }
  return set;
}
static int cli(NSArray *args) {
  NSString *cmd = args[1];
  id output;
  if ([cmd isEqual:@"status"] && args.count == 2) {
    BOOL running = [NSRunningApplication runningApplicationsWithBundleIdentifier:domain].count > 0;
    output = @{
      @"running" : @(running),
      @"state" : running ? ([prefs dictionaryForKey:@"State"] ?: @{}) : @{},
      @"mapping" : mapping(),
      @"paused" : @([prefs boolForKey:@"Paused"])
    };
  } else if ([cmd isEqual:@"keys"] && args.count == 2)
    output = @{@"buttons" : buttons, @"keys" : keyNames};
  else if (([cmd isEqual:@"set"] && args.count == 4 && update(args[2], args[3])) ||
           (args.count == 2 && [@[ @"reset", @"pause", @"resume" ] containsObject:cmd])) {
    if ([cmd isEqual:@"reset"])
      resetMap();
    if ([cmd isEqual:@"pause"] || [cmd isEqual:@"resume"])
      [prefs setBool:[cmd isEqual:@"pause"] forKey:@"Paused"];
    if (![prefs synchronize])
      return 1;
    [NSDistributedNotificationCenter.defaultCenter postNotificationName:changed
                                                                 object:nil
                                                               userInfo:nil
                                                     deliverImmediately:YES];
    output = @{@"mapping" : mapping(), @"paused" : @([prefs boolForKey:@"Paused"])};
  } else {
    fprintf(stderr, "player-two status | keys | set BUTTON KEY | reset | pause | resume\n");
    return [cmd isEqual:@"--help"] ? 0 : 2;
  }
  puts([[NSString alloc]
           initWithData:[NSJSONSerialization
                            dataWithJSONObject:output
                                       options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                         error:nil]
               encoding:NSUTF8StringEncoding]
           .UTF8String);
  return 0;
}
