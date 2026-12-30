#import "FVVersion.h"
#import "FVRuntime.h"
#include <stdlib.h>

@interface FVParent : NSObject
- (NSString *)name;
@end
@implementation FVParent
- (NSString *)name { return @"original"; }
@end

@interface AWEUserContextManager : NSObject
- (BOOL)showUpgradeAPPMessage:(NSString *)message;
@end
static NSUInteger upgradeMessages;
@implementation AWEUserContextManager
- (BOOL)showUpgradeAPPMessage:(NSString *)message {
    ++upgradeMessages;
    return YES;
}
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

static NSDictionary *accountParameters;
static NSDictionary *accountHeaders;
static NSString *accountURL;
static NSDictionary *mergedParameters;
static NSDictionary *serializerParameters;
static NSMutableURLRequest *serializedRequest;
static NSUInteger accountRequests;
static NSUInteger accountCompletions;
static BOOL accountCompletionOK;
static id accountCompletionValue;
static NSString *accountMethod;
static id accountExtra;
static BOOL accountPicture;
static id accountReceivedCompletion;
static BOOL throwOnAccountRequest;

@interface IESAccountNetworkCommonParams : NSObject
+ (NSDictionary *)commonParams;
+ (NSDictionary *)saasInternalCommonParams;
@end
@implementation IESAccountNetworkCommonParams
+ (NSDictionary *)commonParams {
    return @{@"version_code": @"391014", @"version_name": @"39.1.0"};
}
+ (NSDictionary *)saasInternalCommonParams {
    return @{@"version_code": @"391014", @"version_name": @"39.1.0",
             @"app_version": @"39.1.0", @"update_version_code": @391000};
}
@end

@interface TTAccountHTTPRequestSerializer : NSObject
+ (instancetype)serializer;
- (NSMutableURLRequest *)URLRequestWithRequestModel:(id)model commonParams:(NSDictionary *)common;
- (NSMutableURLRequest *)URLRequestWithURL:(NSString *)url params:(NSDictionary *)params
    method:(NSString *)method constructingBodyBlock:(id)block commonParams:(NSDictionary *)common;
- (NSMutableURLRequest *)URLRequestWithURL:(NSString *)url headerField:(NSDictionary *)headers
    params:(NSDictionary *)params method:(NSString *)method constructingBodyBlock:(id)block
    commonParams:(NSDictionary *)common;
- (void)commonHandleWithRequest:(NSMutableURLRequest *)request;
@end
@implementation TTAccountHTTPRequestSerializer
+ (instancetype)serializer { return [self new]; }
- (NSMutableURLRequest *)URLRequestWithRequestModel:(id)model commonParams:(NSDictionary *)common {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://example.invalid"]];
    [self commonHandleWithRequest:request];
    return request;
}
- (NSMutableURLRequest *)URLRequestWithURL:(NSString *)url params:(NSDictionary *)params
    method:(NSString *)method constructingBodyBlock:(id)block commonParams:(NSDictionary *)common {
    serializerParameters = [params copy];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    [request setHTTPMethod:method];
    [self commonHandleWithRequest:request];
    return request;
}
- (NSMutableURLRequest *)URLRequestWithURL:(NSString *)url headerField:(NSDictionary *)headers
    params:(NSDictionary *)params method:(NSString *)method constructingBodyBlock:(id)block
    commonParams:(NSDictionary *)common {
    NSMutableURLRequest *request = [self URLRequestWithURL:url params:params method:method
                                    constructingBodyBlock:block commonParams:common];
    for (NSString *key in headers) [request setValue:headers[key] forHTTPHeaderField:key];
    [self commonHandleWithRequest:request];
    return request;
}
- (void)commonHandleWithRequest:(NSMutableURLRequest *)request {
    [request setValue:@"39.1.0" forHTTPHeaderField:@"X-TT-App-Version"];
    [request setValue:@"391014" forHTTPHeaderField:@"X-TT-Version-Code"];
    [request setValue:@"Aweme/39.1.0 (391014)" forHTTPHeaderField:@"User-Agent"];
}
@end

@interface IESAccountNetwork : NSObject
+ (void)requestJSONWithMethod:(NSString *)method URLString:(NSString *)url
    parameters:(NSDictionary *)params headers:(NSDictionary *)headers
    extraGetParams:(NSDictionary *)extra needHandlePictureVerify:(BOOL)verify
    completion:(void (^)(id, BOOL))completion;
@end
@implementation IESAccountNetwork
+ (void)requestJSONWithMethod:(NSString *)method URLString:(NSString *)url
    parameters:(NSDictionary *)params headers:(NSDictionary *)headers
    extraGetParams:(NSDictionary *)extra needHandlePictureVerify:(BOOL)verify
    completion:(void (^)(id, BOOL))completion {
    ++accountRequests;
    accountMethod = method;
    accountExtra = extra;
    accountPicture = verify;
    accountReceivedCompletion = completion;
    accountParameters = [params copy];
    accountHeaders = [headers copy];
    accountURL = [url copy];
    if (throwOnAccountRequest) {
        throwOnAccountRequest = NO;
        [NSException raise:@"FVTestException" format:@"Expected failure inside account request"];
    }
    NSMutableDictionary *combined = [params mutableCopy] ?: [NSMutableDictionary dictionary];
    [combined addEntriesFromDictionary:[IESAccountNetworkCommonParams saasInternalCommonParams]];
    mergedParameters = [combined copy];
    serializedRequest = [[TTAccountHTTPRequestSerializer serializer]
        URLRequestWithURL:url headerField:headers params:combined method:method
        constructingBodyBlock:nil commonParams:combined];
    if (completion) {
        ++accountCompletions;
        id value = @{@"accepted": @YES};
        accountCompletionValue = value;
        accountCompletionOK = verify;
        completion(value, YES);
    }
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

    for (NSString *login in @[@"https://api.example.invalid/passport/user/login/",
            @"https://api.example.invalid/passport/mobile/login?next=/passport/auth/login",
            @"https://api.example.invalid/passport/mobile/sms_login#login",
            @"https://api.example.invalid/passport/auth/login",
            @"https://api.example.invalid/passport/upsms/login/",
            @"https://api.example.invalid/passport/email/quick_login",
            @"https://api.example.invalid/passport/mobile/bind_login/",
            @"https://api.example.invalid/passport/auth/validate_mobile_login",
            @"https://api.example.invalid/passport/auth/one_login/",
            @"https://api.example.invalid/passport/auth/share_login?app_version=37.9.0",
            @"/passport/user/login?version_name=37.9.0",
            @"HTTPS://API.EXAMPLE.INVALID/passport/user/login/?vc=379042"]) {
        NSCAssert(FVRouteForURL(login) == FVRouteLogin, @"Login path");
    }
    NSString *loginQuery = @"https://api.example.invalid/passport/user/login/?app_version=37.9.0&vc=379042#keep";
    NSCAssert([[v URL:loginQuery] isEqual:@"https://api.example.invalid/passport/user/login/?app_version=41.7.0&vc=417015#keep"],
              @"Login query uses the same safelist as feed metadata");
    for (NSString *skip in @[@"https://api.example.invalid/passport/login/env/?next=/passport/user/login",
            @"https://api.example.invalid/passport/user/login_extra",
            @"https://api.example.invalid/passport/user/loginfo",
            @"https://api.example.invalid/passport/user/login/extra",
            @"https://api.example.invalid/passport/auth/logout",
            @"https://api.example.invalid/passport?next=/passport/user/login#/passport/auth/login",
            @"https://api.example.invalid/not-passport/user/login",
            @"ftp://api.example.invalid/passport/user/login",
            @"passport/user/login",
            @"/passport/can_aweme_quick_login/"]) {
        NSCAssert(FVRouteForURL(skip) == FVRouteUnchanged && [v URL:skip] == skip, @"Login path boundaries");
    }
}

static void accounts(void) {
    NSDictionary *inputParams = @{@"version_code": @"391014", @"version_name": @"39.1.0",
                                  @"app_version": @"39.1.0", @"update_version_code": @391000,
                                  @"unrelated": @"391014"};
    NSDictionary *inputHeaders = @{@"X-TT-App-Version": @"39.1.0", @"X-TT-Version-Code": @"391014",
                                   @"X-Other": @"39.1.0", @"User-Agent": @"Aweme/39.1.0 (391014)"};
    NSString *inputURL = @"https://api.example.invalid/passport/user/login/?app_version=39.1.0&vc=391014";
    accountRequests = accountCompletions = 0;
    accountCompletionOK = NO;
    accountCompletionValue = nil;
    accountMethod = nil;
    accountExtra = nil;
    accountPicture = NO;
    accountReceivedCompletion = nil;
    FVSetHostVersionForTesting(@"39.1.0", @"391014");
    NSString *method = @"POST";
    NSDictionary *extra = @{@"cursor": @"391014"};
    void (^completion)(id, BOOL) = ^(id value, BOOL handled) {
            accountCompletionValue = value;
            accountCompletionOK = handled;
        };
    [IESAccountNetwork requestJSONWithMethod:method URLString:inputURL parameters:inputParams headers:inputHeaders
        extraGetParams:extra needHandlePictureVerify:YES completion:completion];
    NSDictionary *targets = @{@"version_code": @"417015", @"version_name": @"41.7.0",
                              @"app_version": @"41.7.0", @"update_version_code": @417000};
    NSCAssert(accountRequests == 1 && accountCompletions == 1 && accountCompletionOK,
              @"One login request and its original completion result");
    NSCAssert([accountCompletionValue isEqual:(@{@"accepted": @YES})], @"Completion payload preserved");
    NSCAssert(accountMethod == method && accountExtra == extra && accountPicture &&
              accountReceivedCompletion == completion, @"Login arguments are forwarded unchanged");
    for (NSString *key in targets) {
        NSCAssert([accountParameters[key] isEqual:targets[key]], @"Login request parameter rewritten: %@", key);
        NSCAssert([mergedParameters[key] isEqual:targets[key]], @"Version survives common parameter merge: %@", key);
        NSCAssert([serializerParameters[key] isEqual:targets[key]], @"Version reaches account serializer: %@", key);
    }
    NSCAssert([accountParameters[@"unrelated"] isEqual:@"391014"], @"Unrelated login parameter unchanged");
    NSCAssert([accountHeaders[@"X-TT-App-Version"] isEqual:@"41.7.0"] &&
              [accountHeaders[@"X-TT-Version-Code"] isEqual:@"417015"] &&
              [accountHeaders[@"X-Other"] isEqual:@"39.1.0"], @"Login request headers rewritten");
    NSCAssert([accountURL isEqual:@"https://api.example.invalid/passport/user/login/?app_version=41.7.0&vc=417015"],
              @"Login URL rewritten");
    NSCAssert([[serializedRequest valueForHTTPHeaderField:@"X-TT-App-Version"] isEqual:@"41.7.0"] &&
              [[serializedRequest valueForHTTPHeaderField:@"X-TT-Version-Code"] isEqual:@"417015"] &&
              [[serializedRequest valueForHTTPHeaderField:@"User-Agent"] isEqual:@"Aweme/41.7.0 (417015)"],
              @"Serializer post-processing cannot restore the host version");
    NSCAssert([inputParams[@"version_code"] isEqual:@"391014"] && [inputParams[@"app_version"] isEqual:@"39.1.0"] &&
              [inputHeaders[@"X-TT-App-Version"] isEqual:@"39.1.0"], @"Caller dictionaries remain unchanged");

    throwOnAccountRequest = YES;
    @try {
        [IESAccountNetwork requestJSONWithMethod:@"POST" URLString:inputURL parameters:inputParams headers:inputHeaders
            extraGetParams:nil needHandlePictureVerify:NO completion:^(id value, BOOL handled) { abort(); }];
        NSCAssert(NO, @"Expected host exception");
    } @catch (NSException *exception) {
        NSCAssert([exception.name isEqual:@"FVTestException"], @"Host exception propagated");
    }
    [IESAccountNetwork requestJSONWithMethod:@"POST" URLString:inputURL parameters:inputParams headers:inputHeaders
        extraGetParams:nil needHandlePictureVerify:YES completion:nil];
    NSCAssert([accountParameters[@"version_code"] isEqual:@"417015"] && accountRequests == 3 &&
              accountCompletions == 1 && [accountParameters[@"version_code"] isEqual:@"417015"],
              @"Exception restores scoped state and nil completion is accepted");

    NSString *plainURL = @"https://api.example.invalid/passport/user/login_extra?app_version=39.1.0";
    [IESAccountNetwork requestJSONWithMethod:method URLString:plainURL parameters:inputParams headers:inputHeaders
        extraGetParams:extra needHandlePictureVerify:YES completion:nil];
    NSCAssert(accountParameters == inputParams && accountHeaders == inputHeaders && accountURL == plainURL &&
              accountMethod == method && accountExtra == extra && accountPicture && accountReceivedCompletion == nil &&
              [[serializedRequest valueForHTTPHeaderField:@"X-TT-App-Version"] isEqual:@"39.1.0"],
              @"A non-login passport path does not enter the login scope");

    FVSetHostVersionForTesting(FVTargetVersion, FVTargetBuild);
    [IESAccountNetwork requestJSONWithMethod:@"POST" URLString:inputURL parameters:inputParams headers:inputHeaders
        extraGetParams:nil needHandlePictureVerify:YES completion:^(id value, BOOL handled) {}];
    NSCAssert(accountParameters == inputParams && accountHeaders == inputHeaders && accountURL == inputURL &&
              [[serializedRequest valueForHTTPHeaderField:@"X-TT-App-Version"] isEqual:@"39.1.0"],
              @"A target-version host keeps account requests untouched");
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
    upgradeMessages = 0;
    [[AWEAccountForceUpgradeManager new] showUpgradeAPPPanelWithMessage:message
        completion:^(NSInteger value) { ++calls; accountResult = value; }];
    BOOL visible = [AWEAccountForceUpgradeManager shouldShowUpgradeAPPPanel];
    AWEUserContextManager *context = [AWEUserContextManager new];
    BOOL fallback = [context showUpgradeAPPMessage:message];
    [[AWEAccountForceUpgradeManager new] showUpgradeAPPPanelWithMessage:message completion:nil];
    NSCAssert(result == 0 && !visible && calls == 1 && accountResult == 1 && !fallback && upgradeMessages == 0,
              @"Unexpected update state: result=%ld accountVisible=%d callbacks=%lu callbackValue=%ld",
              (long)result, visible, (unsigned long)calls, (long)accountResult);
    NSCAssert([[AWEMRLaunchForceUpdateManager needBlockLaunch] isEqual:(@[@NO, [NSNull null]])],
              @"Return the host's nonblocking decision");
}

int main(void) {
    @autoreleasepool {
        metadata();
        FVInstallVersionHooks();
        accounts();
        runtime();
        NSLog(@"FakeVersion offline regression checks passed");
    }
    return 0;
}
