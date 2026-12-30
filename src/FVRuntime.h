#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// The signature starts with the return type and omits self and _cmd.
// '@': object; 'b': block; 'B': Boolean; 'z': integer or Boolean returning zero.
BOOL FVHook(const char *className, BOOL classMethod, const char *methodName,
            const char *signature, IMP (^replacement)(IMP original, SEL selector));
BOOL FVHasSignature(Method method, const char *signature);
void FVInstallVersionHooks(void);
void FVInstallUpdateHooks(void);

#ifdef FV_TESTING
void FVSetHostVersionForTesting(NSString *version, NSString *build);
#endif
