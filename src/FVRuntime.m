#import "FVRuntime.h"
#include <stdlib.h>
#include <string.h>

static BOOL Matches(const char *type, char expected) {
    if (type == NULL) return NO;
    while (*type && strchr("rnNoORV", *type)) ++type;
    switch (expected) {
        case '@': return *type == '@';
        case 'b': return strcmp(type, "@?") == 0;
        case 'B': return *type == 'B' || *type == 'c';
        case 'z': return *type && strchr("BcsilqCSILQ", *type) != NULL;
        default: return *type == expected;
    }
}

BOOL FVHasSignature(Method method, const char *signature) {
    if (!method || method_getNumberOfArguments(method) != strlen(signature) + 1) return NO;
    for (size_t i = 0; signature[i]; ++i) {
        char *type = i ? method_copyArgumentType(method, (unsigned int)i + 1)
                       : method_copyReturnType(method);
        BOOL matches = Matches(type, signature[i]);
        free(type);
        if (!matches) return NO;
    }
    return YES;
}

BOOL FVHook(const char *className, BOOL classMethod, const char *methodName,
            const char *signature, IMP (^replacement)(IMP, SEL)) {
    Class cls = objc_getClass(className);
    if (!cls) return NO;
    if (classMethod) cls = object_getClass(cls);
    SEL selector = sel_registerName(methodName);
    Method method = class_getInstanceMethod(cls, selector);
    if (!FVHasSignature(method, signature)) return NO;
    IMP next = replacement(method_getImplementation(method), selector);
    // An inherited method gets a local override so the superclass is unaffected.
    if (!class_addMethod(cls, selector, next, method_getTypeEncoding(method))) {
        method_setImplementation(class_getInstanceMethod(cls, selector), next);
    }
    return YES;
}

#ifdef FV_ENABLE_TWEAK
__attribute__((constructor))
static void FVInstall(void) {
    @autoreleasepool {
        if (![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.ss.iphone.ugc.Aweme"]) return;
        FVInstallVersionHooks();
        FVInstallUpdateHooks();
    }
}
#endif
