#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Resolve a Douyin region/city code into a displayable region name.
/// geoNamesUsername may be nil; completion may be nil.
FOUNDATION_EXPORT NSString *DKPublishRegionName(NSString *code,
                                                NSString *region,
                                                NSString *ipAttribution,
                                                NSString *geoNamesUsername,
                                                void (^completion)(NSString *result));

#ifdef __cplusplus
}
#endif
