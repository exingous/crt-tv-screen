#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// A display that exists only in software. macOS treats it like any other
/// monitor for as long as the object is alive.
///
/// Backed by the private `CGVirtualDisplay` classes in CoreGraphics. They are
/// looked up at run time, so if a macOS release removes them the initializer
/// returns nil instead of the app failing to launch.
@interface VirtualDisplay : NSObject

@property(nonatomic, readonly) CGDirectDisplayID displayID;

/// @param width Desktop width in points.
/// @param height Desktop height in points.
/// @param hiDPI Renders the desktop at two pixels per point.
- (nullable instancetype)initWithName:(NSString *)name
                             vendorID:(uint32_t)vendorID
                            productID:(uint32_t)productID
                                width:(uint32_t)width
                               height:(uint32_t)height
                          refreshRate:(double)refreshRate
                                hiDPI:(BOOL)hiDPI NS_DESIGNATED_INITIALIZER;

- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
