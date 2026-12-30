#import "FVVersion.h"
#import "FVRuntime.h"
#include <stdlib.h>

@interface FVParent : NSObject
- (NSString *)name;
@end
@implementation FVParent
- (NSString *)name { return @"original"; }
@end

@interface FVChild : FVParent
@end
@implementation FVChild
@end

@interface AWEVersionUpdateAlert : NSObject
- (BOOL)canShow;
- (void)prepareWithContext:(id)context onCompletion:(void (^)(BOOL))callback;
@end
@implementation AWEVersionUpdateAlert
- (BOOL)canShow { return YES; }
- (void)prepareWithContext:(id)context onCompletion:(void (^)(BOOL))callback {
    if (callback) callback(YES);
}
@end

// The host's version check returns NSInteger, not an object.
@interface AWEVersionUpdateNetworkModule : NSObject
- (NSInteger)checkNewVersionResult;
@end
@implementation AWEVersionUpdateNetworkModule
- (NSInteger)checkNewVersionResult { return 1; }
@end

@interface AWEAccountForceUpgradeManager : NSObject
+ (BOOL)shouldShowUpgradeAPPPanel;
- (void)showUpgradeAPPPanelWithMessage:(NSString *)message completion:(void (^)(NSInteger))completion;
@end
@implementation AWEAccountForceUpgradeManager
+ (BOOL)shouldShowUpgradeAPPPanel { return YES; }
- (void)showUpgradeAPPPanelWithMessage:(NSString *)message completion:(void (^)(NSInteger))completion {
    if (completion) completion(message.length);
}
@end

@interface AWEMRLaunchForceUpdateManager : NSObject
+ (id)needBlockLaunch;
+ (id)judgeResultWithNeedBlock:(BOOL)needBlock reason:(id)reason;
@end
@implementation AWEMRLaunchForceUpdateManager
+ (id)needBlockLaunch { return @YES; }
+ (id)judgeResultWithNeedBlock:(BOOL)needBlock reason:(id)reason {
    return @[@(needBlock), reason ?: [NSNull null]];
}
@end

static void metadata(void) {
    FVVersion *v = [[FVVersion alloc] initWithVersion:@"37.9.0" build:@"379042"];
    NSCAssert(v.active, @"Different source version must activate rewriting");
    NSDictionary *input = @{@"version_code": @"379042", @"version_name": @"37.9.0",
                            @"update_version_code": @379000, @"build_number": @"379000",
                            @"unrelated": @"379042", @"host_version": @"38.1.0",
                            @"ua": @"Aweme/37.9.0 (379042)"};
    NSDictionary *expected = @{@"version_code": @"417015", @"version_name": @"41.7.0",
                               @"update_version_code": @417000, @"build_number": @"417000",
                               @"unrelated": @"379042", @"host_version": @"38.1.0",
                               @"ua": @"Aweme/41.7.0 (417015)"};
    NSCAssert([[v parameters:input] isEqual:expected], @"Version keys and types");
    NSCAssert([input[@"version_code"] isEqual:@"379042"], @"Input stays unchanged");
    NSDictionary *headers = @{@"X-TT-App-Version": @"37.9.0", @"X-TT-Version-Code": @"379042",
                              @"User-Agent": @"Aweme/37.9.0", @"X-Other": @"37.9.0"};
    NSDictionary *expectedHeaders = @{@"X-TT-App-Version": @"41.7.0", @"X-TT-Version-Code": @"417015",
                                      @"User-Agent": @"Aweme/41.7.0", @"X-Other": @"37.9.0"};
    NSCAssert([[v headers:headers] isEqual:expectedHeaders], @"Case insensitive header names");

    NSString *json = @"{\"app_version\":\"37.9.0\",\"unrelated\":\"379042\"}";
    id decoded = [NSJSONSerialization JSONObjectWithData:[[v JSONParameters:json]
                   dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
    NSCAssert([decoded isEqual:(@{@"app_version": @"41.7.0", @"unrelated": @"379042"})], @"JSON keys");
    NSString *unknown = @"[\"37.9.0\"]";
    NSCAssert([v JSONParameters:unknown] == unknown, @"Only JSON dictionaries are rewritten");

    NSString *url = @"https://example.invalid/AWEME/v1/feed?app_version=37.9.0&item=x%2Fy&&vc=379042&vc=0#keep";
    NSString *expectedURL = @"https://example.invalid/AWEME/v1/feed?app_version=41.7.0&item=x%2Fy&&vc=417015&vc=0#keep";
    NSCAssert(FVRouteForURL(url) == FVRouteFeed, @"Feed matching");
    NSCAssert([[v URL:url] isEqual:expectedURL], @"Raw query, duplicate key, empty item and fragment");
    NSURL *update = [NSURL URLWithString:@"https://example.invalid/check_version?build_number=379042"];
    NSCAssert(FVRouteForURL(update) == FVRouteUpdate, @"Update matching");
    NSCAssert([[[v URL:update] absoluteString] hasSuffix:@"build_number=417015"], @"NSURL input");
    for (NSString *skip in @[@"https://example.invalid/commerce/aweme/v1/feed?vc=379042",
                             @"https://example.invalid/x?next=/aweme/v1/feed&vc=379042",
                             @"https://example.invalid/x#/check_version?vc=379042"]) {
        NSCAssert(FVRouteForURL(skip) == FVRouteUnchanged && [v URL:skip] == skip, @"Exclusions");
    }
    FVVersion *same = [[FVVersion alloc] initWithVersion:FVTargetVersion build:FVTargetBuild];
    NSCAssert(!same.active && [same parameters:input] == input, @"Matching bundles leave metadata alone");
}

static void runtime(void) {
    BOOL installed = FVHook("FVChild", NO, "name", "@", ^IMP(IMP original, SEL selector) {
        return imp_implementationWithBlock(^id(id object) { return @"child"; });
    });
    NSCAssert(installed && [[[FVChild new] name] isEqual:@"child"] &&
             [[[FVParent new] name] isEqual:@"original"], @"Class local inherited override");
    BOOL mismatch = FVHook("FVChild", NO, "name", "v@", ^IMP(IMP original, SEL selector) {
        abort();
    });
    NSCAssert(!mismatch, @"Method signature mismatch refused");
    FVInstallUpdateHooks();
    AWEVersionUpdateAlert *alert = [AWEVersionUpdateAlert new];
    __block NSInteger answer = -1;
    [alert prepareWithContext:nil onCompletion:^(BOOL available) { answer = available; }];
    NSCAssert(![alert canShow] && answer == 0, @"Suppress prompt and complete with false");
    NSInteger result = [[AWEVersionUpdateNetworkModule new] checkNewVersionResult];
    __block NSInteger accountResult = -1;
    __block NSUInteger calls = 0;
    NSString *message = @"Account notice";
    [[AWEAccountForceUpgradeManager new] showUpgradeAPPPanelWithMessage:message
        completion:^(NSInteger value) { ++calls; accountResult = value; }];
    BOOL visible = [AWEAccountForceUpgradeManager shouldShowUpgradeAPPPanel];
    NSCAssert(result == 0 && visible && calls == 1 && accountResult == (NSInteger)message.length,
              @"Unexpected update state: result=%ld accountVisible=%d callbacks=%lu callbackValue=%ld",
              (long)result, visible, (unsigned long)calls, (long)accountResult);
    NSCAssert([[AWEMRLaunchForceUpdateManager needBlockLaunch] isEqual:(@[@NO, [NSNull null]])],
              @"Return the host's nonblocking decision");
}

int main(void) {
    @autoreleasepool {
        metadata();
        runtime();
        NSLog(@"FakeVersion offline regression checks passed");
    }
    return 0;
}
