#import "FVVersion.h"
#import <dispatch/dispatch.h>

NSString *const FVTargetVersion = @"41.7.0";
NSString *const FVTargetBuild = @"417015";

static BOOL IsVersionField(id key) {
    if (![key isKindOfClass:[NSString class]]) return NO;
    return [@[@"version_code", @"app_version", @"app_ver", @"version_name",
              @"aweme_version", @"bdp_version_code", @"host_version", @"vc",
              @"update_version_code", @"full_update_version_code", @"uvc",
              @"manifest_version_code", @"build_number", @"app_version_code"] containsObject:key];
}

static BOOL IsDecimal(NSString *value) {
    if (value.length == 0) return NO;
    for (NSUInteger i = 0; i < value.length; ++i) {
        unichar c = [value characterAtIndex:i];
        if (c < '0' || c > '9') return NO;
    }
    return YES;
}

static NSString *URLString(id value) {
    if ([value isKindOfClass:[NSURL class]]) return [value absoluteString];
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

static BOOL ContainsAny(NSString *value, NSArray<NSString *> *patterns) {
    for (NSString *pattern in patterns) {
        if ([value rangeOfString:pattern].location != NSNotFound) return YES;
    }
    return NO;
}

static NSString *LoginPath(id value) {
    NSString *url = URLString(value);
    if (url.length == 0) return nil;
    NSRange query = [url rangeOfString:@"?"];
    NSRange fragment = [url rangeOfString:@"#"];
    NSUInteger end = MIN(query.location, fragment.location);
    if (end == NSNotFound) end = url.length;

    NSRange scheme = [url rangeOfString:@"://" options:0 range:NSMakeRange(0, end)];
    NSUInteger pathStart = 0;
    if (scheme.location != NSNotFound) {
        NSString *name = [url substringToIndex:scheme.location].lowercaseString;
        if (![name isEqualToString:@"http"] && ![name isEqualToString:@"https"]) return nil;
        NSUInteger authority = NSMaxRange(scheme);
        if (authority >= end) return nil;
        NSRange slash = [url rangeOfString:@"/" options:0 range:NSMakeRange(authority, end - authority)];
        if (slash.location == NSNotFound || slash.location == authority) return nil;
        pathStart = slash.location;
    } else if (![url hasPrefix:@"/"]) {
        return nil;
    }
    if (pathStart >= end) return nil;
    NSMutableString *path = [[url substringWithRange:NSMakeRange(pathStart, end - pathStart)] mutableCopy];
    if (path.length > 1 && [path hasSuffix:@"/"]) [path deleteCharactersInRange:NSMakeRange(path.length - 1, 1)];
    return path.lowercaseString;
}

static BOOL IsLoginEndpoint(id value) {
    NSString *path = LoginPath(value);
    if (path.length == 0) return NO;
    static NSArray<NSString *> *paths;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        paths = @[@"/passport/user/login", @"/passport/mobile/login",
                  @"/passport/mobile/sms_login", @"/passport/auth/login",
                  @"/passport/upsms/login", @"/passport/email/quick_login",
                  @"/passport/mobile/bind_login", @"/passport/auth/validate_mobile_login",
                  @"/passport/auth/one_login", @"/passport/auth/share_login"];
    });
    return [paths containsObject:path];
}

FVRoute FVRouteForURL(id value) {
    NSString *url = URLString(value);
    if (url.length == 0) return FVRouteUnchanged;
    NSString *prefix = url.lowercaseString;
    NSUInteger end = MIN([prefix rangeOfString:@"?"].location,
                         [prefix rangeOfString:@"#"].location);
    if (end != NSNotFound) prefix = [prefix substringToIndex:end];

    if (ContainsAny(prefix, @[@"gecko", @"douyinstatic.com", @"byteimg.com",
            @"ecombdimg.com", @"douyinpic.com", @"ecombdapi.com", @"ecom.snssdk.com",
            @"ecomuser.snssdk.com", @"webcast", @"mssdk.bytedance.com", @"security.snssdk.com",
            @"abtest-ch.snssdk.com", @"polaris.zijieapi.com", @"ma.zijieapi.com",
            @"/life/", @"/poi/", @"/poi_mwa/", @"/groupon/", @"/nearby/", @"/commerce/",
            @"/shop/", @"/ecom/", @"/mall/", @"/order/", @"/trade", @"/dito", @"/goods/",
            @"/coupon", @"/caijing/", @"bytepay", @"/api/apps/", @"/service/settings/",
            @"/aweme/v1/aweme/stats", @"/obj/"])) return FVRouteUnchanged;

    if (ContainsAny(prefix, @[@"/aweme/v1/feed", @"/aweme/v2/feed", @"/aweme/v1/follow/feed",
            @"/aweme/v2/follow/feed", @"/aweme/v1/familiar/feed", @"/aweme/v2/familiar/feed",
            @"/aweme/v1/aweme/detail", @"/aweme/v2/aweme/detail", @"/aweme/v1/multi/aweme/detail",
            @"/aweme/v1/aweme/post", @"/aweme/v1/aweme/favorite", @"/aweme/v1/hot/feed",
            @"/aweme/v1/hot/search", @"/aweme/v1/comment/list"])) return FVRouteFeed;

    if (IsLoginEndpoint(url)) return FVRouteLogin;
    return ContainsAny(prefix, @[@"/service/2/app_alert_check", @"/aweme/v1/check/in",
                                 @"/check_version"]) ? FVRouteUpdate : FVRouteUnchanged;
}

@implementation FVVersion {
    NSString *_originalVersion;
    NSString *_originalBuild;
    long long _originalNumber;
    long long _targetNumber;
}

- (instancetype)initWithVersion:(id)version build:(id)build {
    self = [super init];
    if (self) {
        _originalVersion = [version isKindOfClass:[NSString class]] ? [version copy] : @"";
        _originalBuild = [build isKindOfClass:[NSString class]] ? [build copy] : @"";
        _originalNumber = _originalBuild.length >= 6 && IsDecimal(_originalBuild)
            ? _originalBuild.longLongValue : 0;
        _targetNumber = FVTargetBuild.longLongValue;
        _active = ![_originalVersion isEqualToString:FVTargetVersion] ||
                  ![_originalBuild isEqualToString:FVTargetBuild];
    }
    return self;
}

- (id)versionValue:(id)value {
    if (!self.active) return value;
    long long oldBase = (_originalNumber / 100) * 100;
    long long newBase = (_targetNumber / 100) * 100;
    if ([value isKindOfClass:[NSString class]]) {
        if (_originalVersion.length && [value isEqualToString:_originalVersion])
            return [_originalVersion isEqualToString:FVTargetVersion] ? value : FVTargetVersion;
        if (_originalBuild.length && [value isEqualToString:_originalBuild])
            return [_originalBuild isEqualToString:FVTargetBuild] ? value : FVTargetBuild;
        if (oldBase > 0 && oldBase != newBase && [value length] == _originalBuild.length &&
            IsDecimal(value) && [value longLongValue] == oldBase)
            return [NSString stringWithFormat:@"%lld", newBase];
    } else if ([value isKindOfClass:[NSNumber class]] && _originalNumber > 0) {
        long long number = [value longLongValue];
        if (_originalNumber != _targetNumber && number == _originalNumber) return @(_targetNumber);
        if (oldBase > 0 && oldBase != newBase && number == oldBase) return @(newBase);
    }
    return value;
}

- (id)userAgent:(id)value {
    if (!self.active || ![value isKindOfClass:[NSString class]]) return value;
    NSString *text = value;
    if (_originalVersion.length >= 4 && ![_originalVersion isEqualToString:FVTargetVersion])
        text = [text stringByReplacingOccurrencesOfString:_originalVersion withString:FVTargetVersion];
    if (_originalBuild.length >= 5 && ![_originalBuild isEqualToString:FVTargetBuild])
        text = [text stringByReplacingOccurrencesOfString:_originalBuild withString:FVTargetBuild];
    return [text isEqualToString:value] ? value : text;
}

- (id)parameters:(id)value {
    if (!self.active || ![value isKindOfClass:[NSDictionary class]]) return value;
    NSDictionary *original = value;
    NSMutableDictionary *updated = nil;
    for (id key in original) {
        id old = original[key];
        id replacement = old;
        if (IsVersionField(key)) replacement = [self versionValue:old];
        else if ([key isEqual:@"user_agent"] || [key isEqual:@"ua"]) replacement = [self userAgent:old];
        if (replacement != old) {
            if (!updated) updated = [original mutableCopy];
            updated[key] = replacement;
        }
    }
    if (!updated) return value;
    return [value isKindOfClass:[NSMutableDictionary class]] ? updated : [updated copy];
}

- (id)headers:(id)value {
    if (!self.active || ![value isKindOfClass:[NSDictionary class]]) return value;
    NSDictionary *original = value;
    NSArray *names = @[@"x-tt-app-version", @"x-ss-app-version", @"x-aweme-version", @"x-ec-app-version",
                       @"x-tt-update-version-code", @"x-tt-version-code", @"x-ss-update-version-code"];
    NSMutableDictionary *updated = nil;
    for (id key in original) {
        if (![key isKindOfClass:[NSString class]]) continue;
        NSString *name = [key lowercaseString];
        id old = original[key];
        id replacement = old;
        if ([name isEqualToString:@"user-agent"]) replacement = [self userAgent:old];
        else if ([names containsObject:name]) replacement = [self versionValue:old];
        if (replacement != old) {
            if (!updated) updated = [original mutableCopy];
            updated[key] = replacement;
        }
    }
    if (!updated) return value;
    return [value isKindOfClass:[NSMutableDictionary class]] ? updated : [updated copy];
}

- (id)URL:(id)value {
    if (!self.active || FVRouteForURL(value) == FVRouteUnchanged) return value;
    NSString *url = URLString(value);
    NSUInteger question = [url rangeOfString:@"?"].location;
    NSUInteger fragment = [url rangeOfString:@"#"].location;
    if (question == NSNotFound || question > fragment) return value;
    NSUInteger end = fragment == NSNotFound ? url.length : fragment;
    NSMutableString *updated = nil;
    // Match the raw value without decoding unrelated query parameters.
    NSUInteger cursor = end;
    while (cursor > question + 1) {
        NSRange remaining = NSMakeRange(question + 1, cursor - question - 1);
        NSRange separator = [url rangeOfString:@"&" options:NSBackwardsSearch range:remaining];
        NSUInteger start = separator.location == NSNotFound ? question + 1 : NSMaxRange(separator);
        NSRange equals = [url rangeOfString:@"=" options:0 range:NSMakeRange(start, cursor - start)];
        if (equals.location != NSNotFound) {
            NSString *key = [url substringWithRange:NSMakeRange(start, equals.location - start)];
            if (IsVersionField(key)) {
                NSRange body = NSMakeRange(NSMaxRange(equals), cursor - NSMaxRange(equals));
                NSString *old = [url substringWithRange:body];
                NSString *replacement = [self versionValue:old];
                if (replacement != old) {
                    if (!updated) updated = [url mutableCopy];
                    [updated replaceCharactersInRange:body withString:replacement];
                }
            }
        }
        cursor = separator.location == NSNotFound ? question : separator.location;
    }
    if (!updated) return value;
    if ([value isKindOfClass:[NSURL class]]) return [NSURL URLWithString:updated] ?: value;
    return [updated copy];
}

- (id)JSONParameters:(id)value {
    if (!self.active || ![value isKindOfClass:[NSString class]] || [value length] < 4) return value;
    NSData *data = [value dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) return value;
    id original = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    id updated = [self parameters:original];
    if (original == updated) return value;
    NSData *encoded = [NSJSONSerialization dataWithJSONObject:updated options:0 error:NULL];
    return (encoded ? [[NSString alloc] initWithData:encoded encoding:NSUTF8StringEncoding] : nil) ?: value;
}

@end
