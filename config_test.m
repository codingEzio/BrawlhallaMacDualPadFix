#import "Mapping.h"
#import "USB.h"
static UInt8 current;
static int sets;
static IOUSBConfigurationDescriptor descriptor;
static IOReturn getConfig(void *self, UInt8 *out) {
  *out = current;
  return kIOReturnSuccess;
}
static IOReturn getDescriptor(void *self, UInt8 index, IOUSBConfigurationDescriptorPtr *out) {
  assert(index == 0);
  *out = &descriptor;
  return kIOReturnSuccess;
}
static IOReturn setConfig(void *self, UInt8 value) {
  sets++;
  current = value;
  return kIOReturnSuccess;
}
int main() {
  IOUSBDeviceInterface fake = {.GetConfiguration = getConfig,
                               .GetConfigurationDescriptorPtr = getDescriptor,
                               .SetConfiguration = setConfig};
  IOUSBDeviceInterface *ptr = &fake;
  assert(configurePad(&ptr) == kIOReturnBadArgument && sets == 0);
  descriptor.bConfigurationValue = 1;
  assert(!configurePad(&ptr) && sets == 1 && current == 1);
  assert(!configurePad(&ptr) && sets == 1);
  session = 7;
  previous = ~0u;
  assert(needsRecovery(7) && !needsRecovery(6));
  previous = 0;
  assert(!needsRecovery(7));
  previous = ~0u;
  recoveries = 2;
  assert(!needsRecovery(7));
  puts("PASS unconfigured controller, invalid descriptor and existing interface preservation");
}
