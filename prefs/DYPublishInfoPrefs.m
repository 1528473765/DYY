
#import <UIKit/UIKit.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

@interface DYPublishInfoPrefs : PSListController
@end

@implementation DYPublishInfoPrefs

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"DYPublishInfo";

    [self updateAppearance];

    if (@available(iOS 13.0, *)) {
        self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
        self.tableView.backgroundColor = [UIColor systemGroupedBackgroundColor];
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];

    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self updateAppearance];
        }
    }
}

- (void)updateAppearance {
    if (@available(iOS 13.0, *)) {
        self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
        self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    } else {
        self.view.backgroundColor = [UIColor groupTableViewBackgroundColor];
        self.tableView.backgroundColor = [UIColor groupTableViewBackgroundColor];
    }
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *a = [NSMutableArray array];

        PSSpecifier *(^toggle)(NSString *, NSString *, NSString *) =
        ^PSSpecifier *(NSString *title, NSString *key, NSString *desc) {

            PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:title
                target:self
                set:@selector(setPreferenceValue:specifier:)
                get:@selector(readPreferenceValue:)
                detail:nil
                cell:PSSwitchCell
                edit:nil];

            [s setProperty:key forKey:@"key"];
            [s setProperty:@"com.dy.publishinfo" forKey:@"defaults"];
            [s setProperty:@YES forKey:@"default"];
            [s setProperty:desc forKey:@"footerText"];

            return s;
        };

        [a addObject:[PSSpecifier groupSpecifierWithName:@"仅视频播放页面显示"]];

        [a addObject:toggle(@"显示具体发布时间",
                            @"DYPI_ShowExactTime",
                            @"格式：2026-12-16 13:35:24")];

        [a addObject:toggle(@"显示作品相对发布时间",
                            @"DYPI_ShowRelativeTime",
                            @"超过30天按每30天显示一个月前")];

        [a addObject:toggle(@"显示发布地区",
                            @"DYPI_ShowRegion",
                            @"优先显示抖音返回的 IP 属地")];

        _specifiers = a;
    }

    return _specifiers;
}

- (id)readPreferenceValue:(PSSpecifier *)s {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:
        @"/var/mobile/Library/Preferences/com.dy.publishinfo.plist"];

    return d[s.properties[@"key"]] ?: s.properties[@"default"];
}

- (void)setPreferenceValue:(id)v specifier:(PSSpecifier *)s {
    NSString *p = @"/var/mobile/Library/Preferences/com.dy.publishinfo.plist";

    NSMutableDictionary *d =
        [NSMutableDictionary dictionaryWithContentsOfFile:p] ?:
        [NSMutableDictionary dictionary];

    d[s.properties[@"key"]] = v;

    [d writeToFile:p atomically:YES];
}

@end
