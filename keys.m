#import <Foundation/Foundation.h>
#import <IOKit/hidsystem/IOHIDEventSystemClient.h>
#import <IOKit/hidsystem/IOHIDServiceClient.h>
int bindMic(int enable) {
 // Refresh the service snapshot for Bluetooth keyboards connected after launch.
 IOHIDEventSystemClientRef client=IOHIDEventSystemClientCreateSimpleClient(NULL);
 if(!client)return 0;
 NSString *src=@"HIDKeyboardModifierMappingSrc",*dst=@"HIDKeyboardModifierMappingDst";
 NSDictionary *mapping=@{src:@(0xc000000cfULL),dst:@(0x70000006dULL)};
 CFStringRef key=CFSTR("UserKeyMapping");
 static NSMutableSet *owned;
 if(!owned)owned=[NSMutableSet new];
 int count=0;
 NSArray *services=CFBridgingRelease(IOHIDEventSystemClientCopyServices(client));
 NSMutableSet *present=[NSMutableSet new];
 for(id obj in services){
  IOHIDServiceClientRef s=(__bridge IOHIDServiceClientRef)obj;
  if(!IOHIDServiceClientConformsTo(s,1,6))continue;
  NSString *product=CFBridgingRelease(IOHIDServiceClientCopyProperty(s,CFSTR("Product")));
  NSNumber *vendor=CFBridgingRelease(IOHIDServiceClientCopyProperty(s,CFSTR("VendorID")));
  if(vendor.intValue!=1452 && ![product containsString:@"Apple Internal Keyboard"] && ![product containsString:@"Magic Keyboard"])continue;
  NSArray *old=CFBridgingRelease(IOHIDServiceClientCopyProperty(s,key))?:@[];
  if(![old isKindOfClass:NSArray.class])continue;
  NSMutableArray *next=[old mutableCopy];
  id identifier=(__bridge id)IOHIDServiceClientGetRegistryID(s);
  if(!identifier)continue;
  [present addObject:identifier];
  if(enable){
   if([old containsObject:mapping]){if([owned containsObject:identifier])count++;continue;}
   BOOL conflict=NO;
   for(NSDictionary *item in old)if([item[src] isEqual:mapping[src]]||[item[dst] isEqual:mapping[dst]]) conflict=YES;
   if(conflict)continue;
   [next addObject:mapping];
  }else{
   if(![owned containsObject:identifier] || ![old containsObject:mapping])continue;
   [next removeObject:mapping];
  }
  IOHIDServiceClientSetProperty(s,key,(__bridge CFArrayRef)next);
  NSArray *after=CFBridgingRelease(IOHIDServiceClientCopyProperty(s,key));
  if([after containsObject:mapping]){[owned addObject:identifier];count++;} else [owned removeObject:identifier];
 }
 if(services)[owned intersectSet:present];
 CFRelease(client);
 return count;
}
