#import <IOKit/IOCFPlugIn.h>
#import <IOKit/IOMessage.h>
#import <IOKit/usb/IOUSBLib.h>
#import <pthread.h>
// One dedicated run loop. Hold the device early, before browsers open interface zero.
static IOUSBDeviceInterface **device;
static IOUSBInterfaceInterface **port;
static CFRunLoopSourceRef events;
static uint8_t packet[64];
static uintptr_t session;
static IONotificationPortRef notifications;
static io_object_t closeWatch;
static void scan(void);
static void released(void *context, io_service_t service, natural_t message, void *arg) {
  if (message == kIOMessageServiceWasClosed && !port) {
    @autoreleasepool {
      scan();
    }
  }
}
static void stopWatching(void) {
  if (closeWatch) {
    IOObjectRelease(closeWatch);
    closeWatch = 0;
  }
}
static unsigned previous;
static unsigned recoveries;
static BOOL needsRecovery(uintptr_t generation) {
  return generation == session && previous == ~0u && recoveries < 2;
}
static io_iterator_t devices, interfaces, removed;
static void (^report)(NSString *, unsigned);
static void publish(NSString *state, unsigned mask) {
  dispatch_async(dispatch_get_main_queue(), ^{
    report(state, mask);
  });
}
static void disconnectPad(void) {
  ++session;
  if (events) {
    CFRunLoopRemoveSource(CFRunLoopGetCurrent(), events, kCFRunLoopDefaultMode);
    CFRelease(events);
    events = NULL;
  }
  if (port) {
    (*port)->USBInterfaceClose(port);
    (*port)->Release(port);
    port = NULL;
  }
  if (device) {
    (*device)->USBDeviceClose(device);
    (*device)->Release(device);
    device = NULL;
  }
  previous = ~0u;
}
static void failed(void) {
  disconnectPad();
  publish(@"error", 0);
}
static void readNext(void);
static void received(void *context, IOReturn r, void *size) {
  @autoreleasepool {
    if ((uintptr_t)context != session)
      return;
    if (r) {
      failed();
      return;
    }
    if ((uintptr_t)size >= 18 && packet[0] == 32) {
      recoveries = 0;
      unsigned mask = decode(packet);
      if (mask != previous) {
        publish(@"ready", mask);
        previous = mask;
      }
    }
    readNext();
  }
}
static void readNext(void) {
  if ((*port)->ReadPipeAsync(port, 2, packet, sizeof packet, received, (void *)session))
    failed();
}
static void *plugin(io_service_t service, BOOL whole) {
  IOCFPlugInInterface **factory = NULL;
  SInt32 score;
  void *result = NULL;
  if (!IOCreatePlugInInterfaceForService(
          service, whole ? kIOUSBDeviceUserClientTypeID : kIOUSBInterfaceUserClientTypeID,
          kIOCFPlugInInterfaceID, &factory, &score)) {
    (*factory)->QueryInterface(
        factory, CFUUIDGetUUIDBytes(whole ? kIOUSBDeviceInterfaceID : kIOUSBInterfaceInterfaceID),
        &result);
    (*factory)->Release(factory);
  }
  return result;
}
// Taking ownership before Chromium also makes us responsible for selecting
// the configuration. Never tear down an already configured interface.
static IOReturn configurePad(IOUSBDeviceInterface **handle) {
  UInt8 current = 0;
  IOReturn result = (*handle)->GetConfiguration(handle, &current);
  if (result || current != 0)
    return result;
  IOUSBConfigurationDescriptorPtr descriptor = NULL;
  result = (*handle)->GetConfigurationDescriptorPtr(handle, 0, &descriptor);
  if (result)
    return result;
  if (!descriptor || !descriptor->bConfigurationValue)
    return kIOReturnBadArgument;
  return (*handle)->SetConfiguration(handle, descriptor->bConfigurationValue);
}
static void attach(io_service_t s, BOOL whole) {
  if (whole) {
    if (device || port)
      return;
    device = plugin(s, YES);
    if (!device) {
      publish(@"error", 0);
    } else if ((*device)->USBDeviceOpen(device)) {
      (*device)->Release(device);
      device = NULL;
      publish(@"busy", 0);
    } else if (configurePad(device)) {
      failed();
    } else {
      publish(@"starting", 0);
    }
    return;
  }
  if (port)
    return;
  port = plugin(s, NO);
  if (!port || (*port)->USBInterfaceOpen(port)) {
    if (port) {
      (*port)->Release(port);
      port = NULL;
    }
    disconnectPad();
    if (!closeWatch)
      IOServiceAddInterestNotification(notifications, s, kIOGeneralInterest, released, NULL,
                                       &closeWatch);
    publish(@"busy", 0);
    return;
  }
  stopWatching();
  previous = ~0u;
  ++session;
  if ((*port)->CreateInterfaceAsyncEventSource(port, &events)) {
    failed();
    return;
  }
  CFRunLoopAddSource(CFRunLoopGetCurrent(), events, kCFRunLoopDefaultMode);
  publish(@"starting", 0);
  readNext();
  uint8_t init[] = {5, 0x20, 1, 1, 0};
  if (!port || (*port)->WritePipe(port, 1, init, sizeof init)) {
    if (port)
      failed();
    return;
  }
  // An open interface can stay silent even after a successful power-on.
  // Only re-enumerate our own Xbox before its first valid report. Never
  // reset a working controller, an unowned device or its parent hub.
  uintptr_t generation = session;
  CFRunLoopTimerRef timer = CFRunLoopTimerCreateWithHandler(
      NULL, CFAbsoluteTimeGetCurrent() + 2.0, 0, 0, 0, ^(CFRunLoopTimerRef timer) {
        if (!device || !port || !needsRecovery(generation))
          return;
        ++recoveries;
        (*device)->USBDeviceReEnumerate(device, 0);
      });
  CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, kCFRunLoopDefaultMode);
  CFRelease(timer);
}
static void drain(void *context, io_iterator_t iterator) {
  @autoreleasepool {
    io_service_t s;
    while ((s = IOIteratorNext(iterator))) {
      if (iterator == removed) {
        stopWatching();
        disconnectPad();
        publish(@"offline", 0);
      } else
        attach(s, iterator == devices);
      IOObjectRelease(s);
    }
  }
}
static CFMutableDictionaryRef selectorFor(BOOL whole) {
  NSMutableDictionary *match =
      CFBridgingRelease(IOServiceMatching(whole ? "IOUSBHostDevice" : "IOUSBHostInterface"));
  NSMutableDictionary *props = [@{@"idVendor" : @1118, @"idProduct" : @733} mutableCopy];
  if (!whole)
    props[@"bInterfaceNumber"] = @0;
  match[@"IOPropertyMatch"] = props;
  return (__bridge_retained CFMutableDictionaryRef)match;
}
static void scan(void) {
  if (port)
    return;
  for (int i = 0; i < 2; i++) {
    io_iterator_t it;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, selectorFor(!i), &it))
      continue;
    io_service_t s;
    while ((s = IOIteratorNext(it))) {
      attach(s, !i);
      IOObjectRelease(s);
    }
    IOObjectRelease(it);
  }
}
static CFRunLoopRef usbLoop;
static void retry(void) {
  if (!usbLoop)
    return;
  CFRunLoopPerformBlock(usbLoop, kCFRunLoopDefaultMode, ^{
    @autoreleasepool {
      scan();
    }
  });
  CFRunLoopWakeUp(usbLoop);
}
static void monitor(void) {
  @autoreleasepool {
    pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);
    CFRunLoopRef loop = CFRunLoopGetCurrent();
    notifications = IONotificationPortCreate(kIOMainPortDefault);
    CFRunLoopAddSource(loop, IONotificationPortGetRunLoopSource(notifications),
                       kCFRunLoopDefaultMode);
    for (int i = 0; i < 3; i++) {
      io_iterator_t *it = i == 0 ? &removed : i == 1 ? &devices : &interfaces;
      if (IOServiceAddMatchingNotification(
              notifications, i == 0 ? kIOTerminatedNotification : kIOFirstPublishNotification,
              selectorFor(i != 2), drain, NULL, it)) {
        publish(@"error", 0);
        return;
      }
      drain(NULL, *it);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
      usbLoop = loop;
    });
    CFRunLoopRun();
  }
}
