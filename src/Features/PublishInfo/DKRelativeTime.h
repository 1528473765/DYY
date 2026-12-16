// DKRelativeTime.h — 抖音作品发布时间相对时间。
#import <Foundation/Foundation.h>
#import <math.h>

// 使用固定 30 天作为一个月：30–59 天显示 1个月前，60–89 天显示 2个月前，以此类推。
static inline NSString *DKRelativeTimeText(double timestamp) {
    if (!isfinite(timestamp) || timestamp <= 0) return nil;
    if (timestamp > 1e11) timestamp /= 1000.0; // 兼容毫秒时间戳

    NSTimeInterval elapsed = MAX(0, NSDate.date.timeIntervalSince1970 - timestamp);
    if (elapsed < 60.0) {
        return @"刚刚";
    }
    if (elapsed < 3600.0) {
        return [NSString stringWithFormat:@"%ld分钟前", (long)(elapsed / 60.0)];
    }
    if (elapsed < 86400.0) {
        return [NSString stringWithFormat:@"%ld小时前", (long)(elapsed / 3600.0)];
    }
    if (elapsed < 30.0 * 86400.0) {
        return [NSString stringWithFormat:@"%ld天前", (long)(elapsed / 86400.0)];
    }

    NSUInteger months = MAX(1, (NSUInteger)(elapsed / (30.0 * 86400.0)));
    return [NSString stringWithFormat:@"%lu个月前", (unsigned long)months];
}
