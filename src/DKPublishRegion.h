#import <Foundation/Foundation.h>
NSDictionary<NSString *, NSString *> *DKPublishRegionProvinces(void);
NSDictionary<NSString *, NSString *> *DKPublishRegionPrefectures(void);
NSDictionary<NSString *, NSString *> *DKPublishRegionCounties(void);
NSString *DKPublishRegionChinaName(NSString *code);
NSString *DKPublishRegionCountryName(NSString *region);
NSString *DKPublishRegionName(NSString *cityCode, NSString *region, NSString *ipAttribution,
                              NSString *username, void (^resolved)(NSString *geonameId));
NSString *DKPublishRegionStatus(void);
