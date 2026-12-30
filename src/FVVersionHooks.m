#import "FVRuntime.h"
#import "FVVersion.h"
#import <dispatch/dispatch.h>
#import <objc/message.h>

static _Thread_local unsigned versionDepth;
static _Thread_local unsigned loginDepth;

#ifdef FV_TESTING
static FVVersion *testHost;
void FVSetHostVersionForTesting(NSString *version, NSString *build) {
    testHost = [[FVVersion alloc] initWithVersion:version build:build];
}
#endif

static FVVersion *HostVersion(void) {
#ifdef FV_TESTING
    if (testHost) return testHost;
#endif
    static FVVersion *host;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *info = [NSBundle mainBundle].infoDictionary;
        host = [[FVVersion alloc] initWithVersion:info[@"CFBundleShortVersionString"]
                                           build:info[@"CFBundleVersion"]];
    });
    return host;
}

static id RequestURL(id request) {
    if ([request isKindOfClass:[NSURL class]] || [request isKindOfClass:[NSString class]]) return request;
    SEL names[] = {@selector(URLString), @selector(urlString), @selector(URL),
                   @selector(url), @selector(requestURL)};
    for (NSUInteger i = 0; i < sizeof(names) / sizeof(names[0]); ++i) {
        SEL selector = names[i];
        if (!FVHasSignature(class_getInstanceMethod(object_getClass(request), selector), "@")) continue;
        id value = ((id (*)(id, SEL))objc_msgSend)(request, selector);
        if ([value isKindOfClass:[NSURL class]] ||
            ([value isKindOfClass:[NSString class]] && [value length])) return value;
    }
    return nil;
}

static BOOL Scoped(id url) {
    return (FVRouteForURL(url) != FVRouteUnchanged || loginDepth) && HostVersion().active;
}

static id Invoke(BOOL scoped, id (^body)(void)) {
    if (!scoped) return body();
    ++versionDepth;
    @try {
        return body();
    } @finally {
        --versionDepth;
    }
}

static id FinishRequest(BOOL scoped, id (^body)(void)) {
    id result = Invoke(scoped, body);
    if (!scoped || ![result isKindOfClass:[NSMutableURLRequest class]]) return result;
    NSMutableURLRequest *request = result;
    NSURL *oldURL = request.URL;
    NSURL *newURL = [HostVersion() URL:oldURL];
    if (oldURL != newURL) request.URL = newURL;
    NSDictionary *oldHeaders = request.allHTTPHeaderFields;
    NSDictionary *newHeaders = [HostVersion() headers:oldHeaders];
    if (newHeaders != oldHeaders) {
        for (NSString *key in newHeaders) {
            id value = newHeaders[key];
            if ([value isKindOfClass:[NSString class]] && ![value isEqual:oldHeaders[key]])
                [request setValue:value forHTTPHeaderField:key];
        }
    }
    return result;
}

typedef NS_ENUM(unsigned char, VersionHook) {
    Params0, Value0, Agent0, ParamsURL, ParamsModel, HeadersModel, JSONModel,
    RequestModel, RequestPlain, RequestHeaders, RequestFlag, RequestFilter, LoginJSON,
};

typedef struct {
    const char *cls;
    BOOL classMethod;
    const char *selector;
    VersionHook kind;
} Binding;

static void Install(Binding binding) {
    const char *cls = binding.cls;
    BOOL c = binding.classMethod;
    const char *sel = binding.selector;
    switch (binding.kind) {
        case Params0:
        case Value0:
        case Agent0: {
            VersionHook kind = binding.kind;
            FVHook(cls, c, sel, "@", ^IMP(IMP original, SEL s) {
                id (*call)(id, SEL) = (id (*)(id, SEL))original;
                return imp_implementationWithBlock(^id(id object) {
                    id value = call(object, s);
                    if (!versionDepth) return value;
                    if (kind == Value0) return [HostVersion() versionValue:value];
                    if (kind == Agent0) return [HostVersion() userAgent:value];
                    return [HostVersion() parameters:value];
                });
            });
            break;
        }
        case ParamsURL:
        case ParamsModel:
        case HeadersModel:
        case JSONModel: {
            VersionHook kind = binding.kind;
            FVHook(cls, c, sel, "@@", ^IMP(IMP original, SEL s) {
                id (*call)(id, SEL, id) = (id (*)(id, SEL, id))original;
                return imp_implementationWithBlock(^id(id object, id arg) {
                    if (kind == JSONModel) {
                        id params = versionDepth ? [HostVersion() parameters:arg] : arg;
                        id result = call(object, s, params);
                        return versionDepth ? [HostVersion() JSONParameters:result] : result;
                    }
                    BOOL scoped = Scoped(kind == ParamsURL ? arg : RequestURL(arg));
                    id result = Invoke(scoped, ^id{ return call(object, s, arg); });
                    if (!scoped) return result;
                    if (kind == HeadersModel) return [HostVersion() headers:result];
                    return [HostVersion() parameters:result];
                });
            });
            break;
        }
        case RequestModel:
            FVHook(cls, c, sel, "@@@", ^IMP(IMP original, SEL s) {
                id (*call)(id, SEL, id, id) = (id (*)(id, SEL, id, id))original;
                return imp_implementationWithBlock(^id(id object, id model, id common) {
                    BOOL scoped = Scoped(RequestURL(model));
                    id p = scoped ? [HostVersion() parameters:common] : common;
                    return FinishRequest(scoped, ^id{ return call(object, s, model, p); });
                });
            });
            break;
        case RequestPlain:
            FVHook(cls, c, sel, "@@@@@@", ^IMP(IMP original, SEL s) {
                typedef id (*Call)(id, SEL, id, id, id, id, id);
                return imp_implementationWithBlock(^id(id object, id url, id params, id method,
                                                         id bodyBuilder, id common) {
                    BOOL scoped = Scoped(url);
                    id u = scoped ? [HostVersion() URL:url] : url;
                    id p = scoped ? [HostVersion() parameters:params] : params;
                    id q = scoped ? [HostVersion() parameters:common] : common;
                    return FinishRequest(scoped, ^id{ return ((Call)original)(object, s, u, p, method, bodyBuilder, q); });
                });
            });
            break;
        case RequestHeaders:
        case RequestFlag:
        case RequestFilter: {
            VersionHook kind = binding.kind;
            const char *signature = kind == RequestFlag ? "@@@@@@@B" : "@@@@@@@";
            FVHook(cls, c, sel, signature, ^IMP(IMP original, SEL s) {
                id (^run)(id, id, id, id, id, id, id, BOOL) =
                    ^id(id object, id url, id headers, id params, id method,
                        id bodyBuilder, id common, BOOL bypass) {
                    BOOL scoped = Scoped(url);
                    id u = scoped ? [HostVersion() URL:url] : url;
                    id h = scoped ? [HostVersion() headers:headers] : headers;
                    id p = scoped ? [HostVersion() parameters:params] : params;
                    id q = scoped ? [HostVersion() parameters:common] : common;
                    return FinishRequest(scoped, ^id{
                        if (kind == RequestFlag) {
                            typedef id (*Call)(id, SEL, id, id, id, id, id, id, BOOL);
                            return ((Call)original)(object, s, u, h, p, method, bodyBuilder, q, bypass);
                        }
                        typedef id (*Call)(id, SEL, id, id, id, id, id, id);
                        return kind == RequestFilter ? ((Call)original)(object, s, u, h, p, method, q, bodyBuilder)
                                                     : ((Call)original)(object, s, u, h, p, method, bodyBuilder, q);
                    });
                };
                if (kind == RequestFlag) {
                    return imp_implementationWithBlock(^id(id object, id url, id headers, id params,
                                                             id method, id bodyBuilder, id common, BOOL bypass) {
                        return run(object, url, headers, params, method, bodyBuilder, common, bypass);
                    });
                }
                return imp_implementationWithBlock(^id(id object, id url, id headers, id params,
                                                         id method, id a, id b) {
                    return kind == RequestFilter ? run(object, url, headers, params, method, b, a, NO)
                                                 : run(object, url, headers, params, method, a, b, NO);
                });
            });
            break;
        }
        case LoginJSON:
            FVHook(cls, c, sel, "v@@@@@B@", ^IMP(IMP original, SEL s) {
                typedef void (*Call)(id, SEL, id, id, id, id, id, BOOL, id);
                return imp_implementationWithBlock(^(id object, id method, id url, id params,
                                                      id headers, id extra, BOOL picture, id completion) {
                    if (FVRouteForURL(url) != FVRouteLogin || !HostVersion().active) {
                        ((Call)original)(object, s, method, url, params, headers, extra, picture, completion);
                        return;
                    }
                    id u = [HostVersion() URL:url];
                    id p = [HostVersion() parameters:params];
                    id h = [HostVersion() headers:headers];
                    ++versionDepth;
                    ++loginDepth;
                    @try {
                        ((Call)original)(object, s, method, u, p, h, extra, picture, completion);
                    } @finally {
                        --loginDepth;
                        --versionDepth;
                    }
                });
            });
            break;
    }
}

void FVInstallVersionHooks(void) {
    static const Binding bindings[] = {
        {"AWENetworkCommonParamUtilites", YES, "commonParameters", Params0},
        {"AWENetworkCommonParamUtilites", YES, "commonParamsWithoutL0", Params0},
        {"AWENetworkCommonParamUtilites", YES, "buildCommonParams", Params0},
        {"AWENetworkCommonParamUtilites", YES, "buildCommonParamsWithoutL0", Params0},
        {"AWENetworkCommonParamUtilites", YES, "commonParamsWithURLString:", ParamsURL},
        {"AWENetworkCommonParamUtilites", YES, "hostCommonParams", Params0},
        {"AWENetworkCommonParamUtilitesCommonAdapter", YES, "commonParametersDictionary", Params0},
        {"AWENetworkCommonParamUtilitesV2", YES, "commonParameters", Params0},
        {"AWENetworkCommonParamUtilitesV2", YES, "commonParamsWithoutL0", Params0},
        {"AWENetworkCommonParamUtilitesV2", YES, "buildDynamicCommonParams", Params0},
        {"AWENetworkCommonParamUtilitesV2", YES, "buildDynamicCommonParamsL0", Params0},
        {"AWENetworkCommonParamUtilitesV2", YES, "buildConsistentCommonParams", Params0},
        {"AWENetworkConfigImpl", NO, "commonParams", Params0},
        {"AWENetworkConfigImpl", YES, "commonParamsWithoutL0", Params0},
        {"AWENetworkConfigImpl", YES, "commonParamsWithURLString:", ParamsURL},
        {"AWENetworkCommonParamsQuickBuffer", YES, "tncUpdateVersionCode", Value0},
        {"TTInstallUtil", YES, "commonURLParameters", Params0},
        {"IESAccountNetworkCommonParams", YES, "commonParams", Params0},
        {"IESAccountNetworkCommonParams", YES, "saasInternalCommonParams", Params0},
        {"IESAccountNetwork", YES, "requestJSONWithMethod:URLString:parameters:headers:extraGetParams:needHandlePictureVerify:completion:", LoginJSON},
        {"TTNetworkManager", NO, "commonParams", Params0},
        {"TTNetworkManager", NO, "userAgent", Agent0},
        {"TTNetworkManagerChromium", NO, "defaultUserAgentString", Agent0},
        {"TTNetworkManagerChromium", NO, "defaultUserAgent", Agent0},
        {"TTNetworkManagerChromium", NO, "commonParamsL0Level", Params0},
        {"TTNetworkManagerChromium", YES, "runPreRequestFilterWithURL:headerField:params:method:commonParams:constructingBodyBlock:", RequestFilter},
        {"TTHTTPRequestSerializerBaseChromium", NO, "userAgentString", Agent0},
        {"TTHTTPRequestSerializerBaseChromium", NO, "defaultUserAgentString", Agent0},
        {"TTHTTPRequestSerializerBaseChromium", NO, "URLRequestWithRequestModel:commonParams:", RequestModel},
        {"TTHTTPRequestSerializerBaseChromium", NO, "URLRequestWithURL:params:method:constructingBodyBlock:commonParams:", RequestPlain},
        {"TTHTTPRequestSerializerBaseChromium", NO, "URLRequestWithURL:headerField:params:method:constructingBodyBlock:commonParams:bypassXWwwFormUrlencoded:", RequestFlag},
        {"TTHTTPRequestSerializerBaseChromium", NO, "URLRequestWithURL:headerField:params:method:constructingBodyBlock:commonParams:", RequestHeaders},
        {"TTHTTPRequestSerializerBase", NO, "userAgentString", Agent0},
        {"TTHTTPRequestSerializerBase", NO, "URLRequestWithRequestModel:commonParams:", RequestModel},
        {"TTHTTPRequestSerializerBase", NO, "URLRequestWithURL:params:method:constructingBodyBlock:commonParams:", RequestPlain},
        {"TTHTTPRequestSerializerBase", NO, "URLRequestWithURL:headerField:params:method:constructingBodyBlock:commonParams:bypassXWwwFormUrlencoded:", RequestFlag},
        {"TTHTTPRequestSerializerBase", NO, "URLRequestWithURL:headerField:params:method:constructingBodyBlock:commonParams:", RequestHeaders},
        {"TTAccountHTTPRequestSerializer", NO, "URLRequestWithRequestModel:commonParams:", RequestModel},
        {"TTAccountHTTPRequestSerializer", NO, "URLRequestWithURL:params:method:constructingBodyBlock:commonParams:", RequestPlain},
        {"TTAccountHTTPRequestSerializer", NO, "URLRequestWithURL:headerField:params:method:constructingBodyBlock:commonParams:", RequestHeaders},
        {"AWENetworkRequestSerializer", NO, "URLRequestWithURL:headerField:params:method:constructingBodyBlock:commonParams:", RequestHeaders},
        {"AWENetworkRequestSerializer", NO, "URLRequestWithURL:params:method:constructingBodyBlock:commonParams:", RequestPlain},
        {"AWENetworkRequestSerializer", NO, "URLRequestWithRequestModel:commonParams:", RequestModel},
        {"AWEKmpNetworkCommonParamsProvider", NO, "getCommonParamsByRequest:", ParamsModel},
        {"AWEKmpNetworkCommonParamsProvider", NO, "getCommonHeadersByRequest:", HeadersModel},
        {"AWEKmpNetworkCommonParamsProvider", NO, "getCommonParams:", ParamsModel},
        {"AWEKmpNetworkCommonParamsProvider", NO, "getCommonHeaders:", HeadersModel},
        {"AWEKmpNetworkCommonParamsProvider", NO, "jsonStringFromCommonParams:", JSONModel},
        {"LynxRequestSerializer", NO, "URLRequestWithURL:params:method:constructingBodyBlock:commonParams:", RequestPlain},
        {"LynxRequestSerializer", NO, "URLRequestWithURL:headerField:params:method:constructingBodyBlock:commonParams:", RequestHeaders},
        {"BDXBridgeJSONRequestSerializer", NO, "URLRequestWithURL:params:method:constructingBodyBlock:commonParams:", RequestPlain},
        {"BDXBridgeJSONRequestSerializer", NO, "URLRequestWithURL:headerField:params:method:constructingBodyBlock:commonParams:", RequestHeaders},
    };
    for (NSUInteger i = 0; i < sizeof(bindings) / sizeof(bindings[0]); ++i) Install(bindings[i]);
}
