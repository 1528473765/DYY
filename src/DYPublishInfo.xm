#import "DKPublishRegion.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>

static NSString * const kTime = @"DYPI_ShowExactTime";
static NSString * const kRelative = @"DYPI_ShowRelativeTime";
static NSString * const kRegion = @"DYPI_ShowRegion";
static NSString * const kPrefs = @"/var/mobile/Library/Preferences/com.dy.publishinfo.plist";

static BOOL Pref(NSString *key, BOOL fallback) {
    NSDictionary *d=[NSDictionary dictionaryWithContentsOfFile:kPrefs];
    id v=d[key]; return v ? [v boolValue] : fallback;
}
static NSString *RelativeText(double ts) {
    if (ts > 1e11) ts/=1000.0;
    if (!isfinite(ts)||ts<=0) return nil;
    NSTimeInterval e=MAX(0, NSDate.date.timeIntervalSince1970-ts);
    if(e<60) return @"刚刚";
    if(e<3600) return [NSString stringWithFormat:@"%ld分钟前",(long)(e/60)];
    if(e<86400) return [NSString stringWithFormat:@"%ld小时前",(long)(e/3600)];
    if(e<30*86400) return [NSString stringWithFormat:@"%ld天前",(long)(e/86400)];
    return [NSString stringWithFormat:@"%lu个月前",(unsigned long)MAX(1,(NSUInteger)(e/(30*86400)))];
}
static NSString *ExactText(double ts) {
    if(ts>1e11) ts/=1000.0;
    if(!isfinite(ts)||ts<=0) return nil;
    NSDateFormatter *f=[NSDateFormatter new];
    f.locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.timeZone=NSTimeZone.localTimeZone; f.dateFormat=@"yyyy-MM-dd HH:mm:ss";
    return [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:ts]];
}
static NSString *ReadString(id obj, SEL sel) {
    if(![obj respondsToSelector:sel]) return nil;
    id v=((id(*)(id,SEL))objc_msgSend)(obj,sel);
    return [v isKindOfClass:NSString.class] ? v : nil;
}
static double ReadTime(id model) {
    if(![model respondsToSelector:@selector(createTime)]) return 0;
    id v=((id(*)(id,SEL))objc_msgSend)(model,@selector(createTime));
    return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0;
}
static NSString *RegionText(id model) {
    NSString *ip=ReadString(model,@selector(ipAttribution));
    NSString *code=ReadString(model,@selector(cityCode));
    NSString *region=ReadString(model,@selector(region));
    // 使用 DYY 完整行政区划表；海外国家/地区按系统中文名称兜底。
    return DKPublishRegionName(code, region, ip, nil, nil);
}
@interface AWEPlayInteractionTimestampElement : NSObject
@property(nonatomic,strong) id model;
@property(nonatomic,strong) UILabel *timestampLabel;
@property(nonatomic) BOOL appear;
- (void)layoutElementView;
+ (BOOL)shouldActiveWithData:(id)data context:(id)context;
@end

%hook AWEPlayInteractionTimestampElement
+ (BOOL)shouldActiveWithData:(id)data context:(id)context {
    if(Pref(kTime,YES)||Pref(kRelative,YES)||Pref(kRegion,YES)) return YES;
    return %orig;
}
- (void)layoutElementView {
    %orig;
    @try {
        id model=self.model;
        UILabel *label=self.timestampLabel;
        if(![label isKindOfClass:UILabel.class]||!model) return;
        NSMutableArray *parts=[NSMutableArray array];
        double ts=ReadTime(model);
        if(Pref(kTime,YES)) { NSString *s=ExactText(ts); if(s)[parts addObject:s]; }
        if(Pref(kRelative,YES)) { NSString *s=RelativeText(ts); if(s)[parts addObject:s]; }
        if(Pref(kRegion,YES)) { NSString *s=RegionText(model); if(s)[parts addObject:s]; }
        if(parts.count) {
            label.text=[parts componentsJoinedByString:@" "];
            self.appear=YES;
        }
    } @catch(NSException *e) { NSLog(@"[DYPublishInfo] %@",e); }
}
%end

%ctor {
    @autoreleasepool {
        if(!NSClassFromString(@"AWEPlayInteractionTimestampElement"))
            NSLog(@"[DYPublishInfo] playback timestamp element class not found");
    }
}
