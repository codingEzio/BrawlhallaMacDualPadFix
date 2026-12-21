#import "Mapping.h"
int main() {
  @autoreleasepool {
    NSString *suite = [@"test.PlayerTwo." stringByAppendingString:NSUUID.UUID.UUIDString];
    setup(suite);
    assert([mapping()[@"X"] isEqual:@"C"]);
    assert(!update(@"Invalid", @"J") && !update(@"A", @"Invalid"));
    assert(update(@"A", @"J"));
    [prefs synchronize];
    setup(suite);
    assert([mapping()[@"A"] isEqual:@"J"]);
    resetMap();
    assert([mapping()[@"A"] isEqual:@"Up"]);
    uint8_t p[18] = {32};
    for (int i = 0; i < 16; i++) {
      memset(p + 4, 0, 14);
      if (i < 4)
        p[5] = 1 << (int[]){2, 3, 0, 1}[i];
      else if (i < 8)
        p[4] = 1 << i;
      else if (i < 10)
        p[5] = 1 << (i - 4);
      else if (i < 12)
        p[6 + (i - 10) * 2] = 200;
      else if (i < 14)
        p[4] = 1 << (i - 10);
      else
        p[5] = 1 << (i - 8);
      assert(decode(p) == 1u << i);
    }
    assert(keysFor(4 | 16, mapping()).count == 1);
    assert(keysFor(0xffff, mapping()).count == 10);
    assert(keysFor(0, mapping()).count == 0);
    memset(p, 0, 18);
    p[11] = 128;
    p[13] = 127;
    assert(decode(p) == 5);
    [prefs removePersistentDomainForName:suite];
    puts("16 controls, diagonal, shared keys, release, validation, persistence, reset OK");
  }
}
