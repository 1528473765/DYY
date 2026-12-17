#import "DKPublishRegion.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <CoreFoundation/CoreFoundation.h>

// MARK: - Preferences
static NSString * const kTime = @"DYPI_ShowExactTime";
static NSString * const kRelative = @"DYPI_ShowRelativeTime";
static NSString * const kRegion = @"DYPI_ShowRegion";
static CFStringRef const kDYPISettingsDomain = CFSTR("com.dy.publishinfo");

// Use CFPreferences rather than writing the global plist directly. This works
// with iOS preference caching and keeps reads/writes consistent in the app process.
static BOOL Pref(NSString *key, BOOL fallback) {
    if (key.length == 0) return fallback;
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)key, kDYPISettingsDomain);
    if (!value) return fallback;
    BOOL result = NO;
    if (CFGetTypeID(value) == CFBooleanGetTypeID()) {
        result = CFBooleanGetValue((CFBooleanRef)value);
    } else if ([(__bridge id)value respondsToSelector:@selector(boolValue)]) {
        result = [(__bridge id)value boolValue];
    } else {
        result = fallback;
    }
    CFRelease(value);
    return result;
}
static void DYPIWritePref(NSString *key, BOOL value) {
    if (key.length == 0) return;
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             value ? kCFBooleanTrue : kCFBooleanFalse,
                             kDYPISettingsDomain);
    // Persist immediately so leaving and reopening the settings page keeps the value.
    CFPreferencesAppSynchronize(kDYPISettingsDomain);
}

// MARK: - Playback information formatting
static NSString *RelativeText(double ts) {
    if (ts > 1e11) ts /= 1000.0;
    if (!isfinite(ts) || ts <= 0) return nil;
    NSTimeInterval elapsed = MAX(0, NSDate.date.timeIntervalSince1970 - ts);
    if (elapsed < 60) return @"刚刚";
    if (elapsed < 3600) return [NSString stringWithFormat:@"%ld分钟前", (long)(elapsed / 60)];
    if (elapsed < 86400) return [NSString stringWithFormat:@"%ld小时前", (long)(elapsed / 3600)];
    if (elapsed < 30 * 86400) return [NSString stringWithFormat:@"%ld天前", (long)(elapsed / 86400)];
    return [NSString stringWithFormat:@"%lu个月前", (unsigned long)MAX(1, (NSUInteger)(elapsed / (30 * 86400)))];
}
static NSString *ExactText(double ts) {
    if (ts > 1e11) ts /= 1000.0;
    if (!isfinite(ts) || ts <= 0) return nil;
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.timeZone = NSTimeZone.localTimeZone;
    formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:ts]];
}
static NSString *ReadString(id obj, SEL sel) {
    if (![obj respondsToSelector:sel]) return nil;
    id value = ((id(*)(id, SEL))objc_msgSend)(obj, sel);
    return [value isKindOfClass:NSString.class] ? value : nil;
}
static double ReadTime(id model) {
    if (![model respondsToSelector:@selector(createTime)]) return 0;
    id value = ((id(*)(id, SEL))objc_msgSend)(model, @selector(createTime));
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : 0;
}
static NSString *RegionText(id model) {
    NSString *ip = ReadString(model, @selector(ipAttribution));
    NSString *code = ReadString(model, @selector(cityCode));
    NSString *region = ReadString(model, @selector(region));
    return DKPublishRegionName(code, region, ip, nil, nil);
}

// MARK: - Douyin-native settings page
// Use Douyin's own settings controller/model so its internal theme system
// (including app-specific dark mode) controls the page appearance.
@interface AWESettingItemModel : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *detail;
@property (nonatomic, copy) NSString *svgIconImageName;
@property (nonatomic) NSInteger type;
@property (nonatomic) NSInteger cellType;
@property (nonatomic) NSInteger colorStyle;
@property (nonatomic) BOOL isEnable;
@property (nonatomic) BOOL isSwitchOn;
@property (nonatomic, copy) void (^cellTappedBlock)(void);
@property (nonatomic, copy) void (^switchChangedBlock)(void);
@end

@interface AWESettingSectionModel : NSObject
@property (nonatomic, copy) NSString *sectionHeaderTitle;
@property (nonatomic) CGFloat sectionHeaderHeight;
@property (nonatomic) NSInteger type;
@property (nonatomic, copy) NSArray *itemArray;
@end

@interface AWESettingsViewModel : NSObject
@property (nonatomic) NSInteger colorStyle;
@property (nonatomic, copy) NSArray *sectionDataArray;
@property (nonatomic, weak) id controllerDelegate;
@end

@interface AWESettingBaseViewController : UIViewController
@property (nonatomic, strong) id viewModel;
@end

// Fallback UI for Douyin versions where the native settings classes are absent.
@interface DYPISettingsViewController : UITableViewController
@property (nonatomic, weak) UIViewController *dypi_hostController;
@property (nonatomic, strong) UIColor *dypi_hostBackgroundColor;
@property (nonatomic, strong) UIColor *dypi_hostCellBackgroundColor;
@property (nonatomic, strong) UIColor *dypi_hostTextColor;
@property (nonatomic) BOOL dypi_hostUsesDarkColors;
- (instancetype)initWithHostController:(UIViewController *)hostController;
@end

@implementation DYPISettingsViewController
- (instancetype)initWithHostController:(UIViewController *)hostController {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        self.title = @"抖音DIY";
        self.dypi_hostController = hostController;
        // Douyin may use an in-app theme that is different from iOS appearance.
        // Capture the actual colors used by the host settings screen instead of
        // relying only on UIKit's systemGroupedBackgroundColor.
        self.dypi_hostBackgroundColor = nil;
        self.dypi_hostCellBackgroundColor = nil;
        self.dypi_hostTextColor = nil;
        self.dypi_hostUsesDarkColors = NO;
        // Do not sample here: the host settings table may not have laid out its
        // cells yet. Colors are sampled again when this page is actually shown.
        if (@available(iOS 13.0, *)) self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    }
    return self;
}
- (CGFloat)dypi_luminanceForColor:(UIColor *)color {
    if (!color) return 1.0;
    if (@available(iOS 13.0, *)) color = [color resolvedColorWithTraitCollection:self.dypi_hostController.traitCollection];
    CGFloat r = 1, g = 1, b = 1, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat white = 1;
        if ([color getWhite:&white alpha:&a]) r = g = b = white;
    }
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
- (void)dypi_captureHostTableColorsFromView:(UIView *)view {
    if (!view) return;
    UIColor *viewColor = view.backgroundColor;
    if (viewColor && CGColorGetAlpha(viewColor.CGColor) > 0.05) {
        CGFloat lum = [self dypi_luminanceForColor:viewColor];
        if (!self.dypi_hostBackgroundColor || lum < [self dypi_luminanceForColor:self.dypi_hostBackgroundColor])
            self.dypi_hostBackgroundColor = viewColor;
    }
    if ([view isKindOfClass:UITableViewCell.class]) {
        UITableViewCell *cell = (UITableViewCell *)view;
        UIColor *cellColor = cell.backgroundColor;
        if (cellColor && CGColorGetAlpha(cellColor.CGColor) > 0.05) {
            self.dypi_hostCellBackgroundColor = cellColor;
            if ([self dypi_luminanceForColor:cellColor] < 0.45) self.dypi_hostUsesDarkColors = YES;
        }
        UIColor *textColor = cell.textLabel.textColor;
        if (textColor) {
            self.dypi_hostTextColor = textColor;
            if ([self dypi_luminanceForColor:textColor] > 0.65) self.dypi_hostUsesDarkColors = YES;
        }
    }
    if ([view isKindOfClass:UITableView.class]) {
        UITableView *table = (UITableView *)view;
        if (table.backgroundColor && CGColorGetAlpha(table.backgroundColor.CGColor) > 0.05)
            self.dypi_hostBackgroundColor = table.backgroundColor;
        for (UITableViewCell *cell in table.visibleCells) [self dypi_captureHostTableColorsFromView:cell];
    }
    for (UIView *subview in view.subviews) [self dypi_captureHostTableColorsFromView:subview];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    [self dypi_updateAppearance];
}
- (void)dypi_updateAppearance {
    UIColor *pageBackground = self.dypi_hostBackgroundColor;
    if (!pageBackground || CGColorGetAlpha(pageBackground.CGColor) == 0) {
        if (self.dypi_hostUsesDarkColors) pageBackground = [UIColor colorWithWhite:0.07 alpha:1.0];
        else if (@available(iOS 13.0, *)) pageBackground = UIColor.systemGroupedBackgroundColor;
        else pageBackground = [UIColor groupTableViewBackgroundColor];
    }
    self.view.backgroundColor = pageBackground;
    self.tableView.backgroundColor = pageBackground;
    if (@available(iOS 13.0, *)) self.tableView.separatorColor = self.dypi_hostUsesDarkColors ? [UIColor colorWithWhite:0.24 alpha:1.0] : UIColor.separatorColor;
    else self.tableView.separatorColor = [UIColor lightGrayColor];
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self dypi_updateAppearance];
            [self.tableView reloadData];
        }
    }
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // The previous Douyin settings controller is still in the navigation stack.
    // Sample its already-laid-out cells now, not during our initializer.
    self.dypi_hostBackgroundColor = nil;
    self.dypi_hostCellBackgroundColor = nil;
    self.dypi_hostTextColor = nil;
    self.dypi_hostUsesDarkColors = NO;
    [self dypi_captureHostTableColorsFromView:self.dypi_hostController.view];
    [self dypi_updateAppearance];
    CFPreferencesAppSynchronize(kDYPISettingsDomain);
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 3; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @"仅在视频播放页面显示";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *reuseID = @"DYPISettingSwitchCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuseID];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseID];
    NSArray *titles = @[@"显示具体发布时间", @"显示作品相对发布时间", @"显示发布地区"];
    NSArray *keys = @[kTime, kRelative, kRegion];
    cell.textLabel.text = titles[indexPath.row];
    UIColor *fallbackText = nil;
    UIColor *fallbackCell = nil;
    if (@available(iOS 13.0, *)) {
        fallbackText = self.dypi_hostUsesDarkColors ? UIColor.whiteColor : UIColor.labelColor;
        fallbackCell = self.dypi_hostUsesDarkColors ? [UIColor colorWithWhite:0.12 alpha:1.0] : UIColor.secondarySystemGroupedBackgroundColor;
    } else {
        fallbackText = UIColor.blackColor;
        fallbackCell = UIColor.whiteColor;
    }
    cell.textLabel.textColor = self.dypi_hostTextColor ?: fallbackText;
    cell.backgroundColor = self.dypi_hostCellBackgroundColor ?: fallbackCell;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UISwitch *toggle = [UISwitch new];
    toggle.on = Pref(keys[indexPath.row], YES);
    toggle.tag = indexPath.row;
    [toggle addTarget:self action:@selector(dypi_switchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    return cell;
}
- (void)dypi_switchChanged:(UISwitch *)sender {
    NSArray *keys = @[kTime, kRelative, kRegion];
    if (sender.tag >= 0 && sender.tag < (NSInteger)keys.count) {
        DYPIWritePref(keys[sender.tag], sender.isOn);
    }
}
@end

static UIViewController *DYPICreateSettingsController(UIViewController *hostController) {
    // Keep the reliable UIKit table (so all switches render), but inherit the
    // real colors from Douyin's current settings screen, including app-only dark mode.
    return [[DYPISettingsViewController alloc] initWithHostController:hostController];
}

@interface AWEPlayInteractionTimestampElement : NSObject
@property (nonatomic, strong) id model;
@property (nonatomic, strong) UILabel *timestampLabel;
@property (nonatomic) BOOL appear;
- (void)layoutElementView;
+ (BOOL)shouldActiveWithData:(id)data context:(id)context;
@end

%hook AWEPlayInteractionTimestampElement
+ (BOOL)shouldActiveWithData:(id)data context:(id)context {
    if (Pref(kTime, YES) || Pref(kRelative, YES) || Pref(kRegion, YES)) return YES;
    return %orig;
}
- (void)layoutElementView {
    %orig;
    @try {
        id model = self.model;
        UILabel *label = self.timestampLabel;
        if (![label isKindOfClass:UILabel.class] || !model) return;
        NSMutableArray *parts = [NSMutableArray array];
        double ts = ReadTime(model);
        if (Pref(kTime, YES)) { NSString *s = ExactText(ts); if (s) [parts addObject:s]; }
        if (Pref(kRelative, YES)) { NSString *s = RelativeText(ts); if (s) [parts addObject:s]; }
        if (Pref(kRegion, YES)) { NSString *s = RegionText(model); if (s.length) [parts addObject:s]; }
        if (parts.count) {
            label.text = [parts componentsJoinedByString:@" "];
            self.appear = YES;
        }
    } @catch (NSException *exception) {
        NSLog(@"[DYPublishInfo] playback label error: %@", exception);
    }
}
%end

// Insert one entry into Douyin's Settings home page, following DYKiller's AWESettingsViewModel pattern.
%hook AWESettingsViewModel
- (NSArray *)sectionDataArray {
    NSArray *sections = %orig;
    if (![sections isKindOfClass:NSArray.class]) return sections;

    BOOL isMainSettingsPage = NO;
    BOOL alreadyInserted = NO;
    for (id section in sections) {
        NSString *header = nil;
        @try { header = [section valueForKey:@"sectionHeaderTitle"]; } @catch (__unused NSException *e) {}
        if ([header isEqualToString:@"账号"]) isMainSettingsPage = YES;
        if ([header isEqualToString:@"抖音DIY"]) alreadyInserted = YES;
    }
    if (!isMainSettingsPage || alreadyInserted) return sections;

    Class itemClass = %c(AWESettingItemModel);
    Class sectionClass = %c(AWESettingSectionModel);
    if (!itemClass || !sectionClass) return sections;

    AWESettingItemModel *entry = [[itemClass alloc] init];
    entry.identifier = @"DYPublishInfo_Settings";
    entry.title = @"抖音DIY";
    entry.detail = @"";
    entry.type = 0;
    entry.svgIconImageName = @"ic_gearsimplify_outlined_20";
    entry.cellType = 26;
    entry.colorStyle = 0;
    entry.isEnable = YES;
    __weak AWESettingsViewModel *weakModel = self;
    entry.cellTappedBlock = ^{
        AWESettingsViewModel *strongModel = weakModel;
        UIViewController *settingsController = (UIViewController *)strongModel.controllerDelegate;
        if (!settingsController) return;
        UIViewController *page = DYPICreateSettingsController(settingsController);
        [settingsController.navigationController pushViewController:page animated:YES];
    };

    AWESettingSectionModel *newSection = [[sectionClass alloc] init];
    newSection.itemArray = @[entry];
    newSection.type = 0;
    newSection.sectionHeaderHeight = 40;
    newSection.sectionHeaderTitle = @"抖音DIY";

    NSMutableArray *result = [sections mutableCopy];
    [result insertObject:newSection atIndex:0];
    return result;
}
%end

%ctor {
    @autoreleasepool {
        %init;
        if (!NSClassFromString(@"AWEPlayInteractionTimestampElement"))
            NSLog(@"[DYPublishInfo] playback timestamp element class not found");
        if (!NSClassFromString(@"AWESettingsViewModel"))
            NSLog(@"[DYPublishInfo] settings view model class not found");
    }
}
