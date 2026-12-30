#import "FVRuntime.h"
#import <objc/message.h>

typedef NS_ENUM(unsigned char, UpdateAction) {
    Ignore0, Ignore1, Ignore2, Ignore3, Ignore5, False0, Zero0, False5, Nil0, Nil1,
    Prepare, Close, Complete, Badge, Launch, Dismiss, Continue1, False1,
};

typedef struct {
    const char *cls;
    BOOL classMethod;
    const char *selector;
    UpdateAction action;
} Binding;

typedef void (^Finish)(void);
typedef void (^Decision)(BOOL);

static const char *Signature(UpdateAction action) {
    switch (action) {
        case Ignore0: case Dismiss: return "v";
        case Ignore1: return "v@";
        case Ignore2: case Continue1: return "v@@";
        case Ignore3: return "v@@@";
        case Ignore5: return "v@@@@@";
        case False0: return "B";
        case False1: return "B@";
        case Zero0: return "z";
        case False5: return "B@@@@@";
        case Nil0: case Launch: return "@";
        case Nil1: return "@@";
        case Prepare: case Complete: return "v@b";
        case Close: case Badge: return "vb";
    }
}

static IMP Handler(UpdateAction action) {
    switch (action) {
        case Ignore0: return imp_implementationWithBlock(^(id object) {});
        case Ignore1: return imp_implementationWithBlock(^(id object, id a) {});
        case Ignore2: return imp_implementationWithBlock(^(id object, id a, id b) {});
        case Ignore3: return imp_implementationWithBlock(^(id object, id a, id b, id c) {});
        case Ignore5: return imp_implementationWithBlock(^(id object, id a, id b, id c, id d, id e) {});
        case False0: return imp_implementationWithBlock(^BOOL(id object) { return NO; });
        case Zero0: return imp_implementationWithBlock(^NSInteger(id object) { return 0; });
        case False5: return imp_implementationWithBlock(^BOOL(id object, id a, id b, id c, id d, id e) {
            return NO;
        });
        case Nil0: return imp_implementationWithBlock(^id(id object) { return nil; });
        case Nil1: return imp_implementationWithBlock(^id(id object, id a) { return nil; });
        case Prepare:
            return imp_implementationWithBlock(^(id object, id context, Decision callback) {
                if (callback) callback(NO);
            });
        case Close:
            return imp_implementationWithBlock(^(id object, Finish callback) {
                if (callback) callback();
            });
        case Complete:
            return imp_implementationWithBlock(^(id object, id context, Finish callback) {
                if (callback) callback();
            });
        case Badge:
            return imp_implementationWithBlock(^(id object, Decision callback) {
                if (callback) callback(NO);
            });
        case Launch:
            return imp_implementationWithBlock(^id(id object) {
                SEL judge = sel_registerName("judgeResultWithNeedBlock:reason:");
                return ((id (*)(id, SEL, BOOL, id))objc_msgSend)(object, judge, NO, nil);
            });
        case Dismiss:
            return imp_implementationWithBlock(^(id object) {
                SEL getter = sel_registerName("dismissBlock");
                Finish dismiss = ((Finish (*)(id, SEL))objc_msgSend)(object, getter);
                if (dismiss) dismiss();
            });
        case False1: return imp_implementationWithBlock(^BOOL(id object, id a) { return NO; });
        case Continue1:
            return imp_implementationWithBlock(^(id object, id message, id completion) {
                if (completion) ((void (^)(NSInteger))completion)(1);
            });
    }
}

void FVInstallUpdateHooks(void) {
    static const Binding bindings[] = {
        {"AWENewVersionAlertManager", NO, "checkAppNewVersion", Ignore0},
        {"AWENewVersionAlertManager", NO, "checkAppNewVersionInhouse", Ignore0},
        {"AWENewVersionAlertManager", NO, "checkAppNewVersionTestFlight", Ignore0},
        {"AWENewVersionAlertManager", NO, "checkInhouseNewVersionWithDelay", Ignore0},
        {"AWENewVersionAlertManager", NO, "checkAppNewVersionInhouseWithDelay", Ignore0},
        {"AWENewVersionAlertManager", NO, "checkInhouseNewVersion", Ignore0},
        {"AWENewVersionAlertManager", NO, "splashDidFinished", Ignore0},
        {"AWENewVersionAlertManager", NO, "showAlertViewWithInfo:confirmAction:cancelAction:", Ignore3},
        {"AWEVersionUpdateAlert", YES, "delayTriggerVersionUpdateIfNeeded", False0},
        {"AWEVersionUpdateAlert", NO, "canShow", False0},
        {"AWEVersionUpdateAlert", NO, "canShowWithUpgradeStatus", False0},
        {"AWEVersionUpdateAlert", NO, "versionCompareForNeedUpgrade", False0},
        {"AWEVersionUpdateAlert", NO, "prepareWithContext:onCompletion:", Prepare},
        {"AWEVersionUpdateAlert", NO, "businessPrepareWithContext:onCompletion:", Prepare},
        {"AWEVersionUpdateAlert", NO, "showWithCloseCallback:", Close},
        {"AWEVersionUpdateAlert", NO, "_showUpgradeModal", Ignore0},
        {"AWEVersionUpdateAlert", NO, "showDialog", Ignore0},
        {"AWEVersionUpdateAlert", NO, "requestNewVersion", Ignore0},
        {"AWEVersionUpdateABSettings", YES, "upgradeStatus", Zero0},
        {"AWEVersionUpdateABSettings", YES, "forceUpgradeAlwaysShowingEnable", False0},
        {"AWEVersionUpdatePopup", YES, "showWithConfig:", Nil1},
        {"AWEVersionUpdatePopup", NO, "showDialog", Ignore0},
        {"AWEVersionUpdatePopup", NO, "showInfoPanel", Ignore0},
        {"AWEVersionUpdatePopup", NO, "p_showDialog", Ignore0},
        {"AWEVersionUpdatePopup", NO, "p_showInfoPanel", Ignore0},
        {"AWEVersionUpdateManager", NO, "startVersionUpdateWorkflow:completion:", Complete},
        {"AWEVersionUpdateManager", NO, "workflow", Nil0},
        {"AWEVersionUpdateManager", NO, "badgeModule", Nil0},
        {"AWEVersionUpdateWorkflow", NO, "startVersionUpdateWorkflow:completion:", Complete},
        {"AWEVersionUpdateWorkflow", NO, "openAppStore", Ignore0},
        {"AWEVersionUpdateNetworkModule", NO, "checkNewVersionResult", Zero0},
        {"AWEVersionUpdateNetworkModule", NO, "checkNewVersionWithBody:completion:", Ignore2},
        {"AWEVersionUpdateNetworkModule", NO, "fetchLatestVersionInfoWithBody:completion:", Ignore2},
        {"AWEVersionUpdateNetworkModule", NO, "p_handleResponse:", Ignore1},
        {"AWEVersionUpdateBadgeModule", NO, "checkCanShowBadgeLeftSidebar:", Badge},
        {"AWEVersionUpdateBadgeModule", NO, "checkCanShowBadgeSettingPage:", Badge},
        {"AWEVersionUpdateBadgeModule", NO, "checkCanShowBadgeAboutDouyin:", Badge},
        {"AWEVersionUpdateBadgeModule", NO, "p_canShowBadgeLeftSidebar", False0},
        {"AWEVersionUpdateBadgeModule", NO, "p_canShowBadgeSettingPage", False0},
        {"AWEVersionUpdateBadgeModule", NO, "p_canShowBadgeAboutDouyin", False0},
        {"AWECheckVersionTask", YES, "execute", Ignore0},
        {"AWELaunchForceUpdateCheckTask", YES, "execute", Ignore0},
        {"AWELaunchForceUpdateCheckTask", YES, "forceUpdateEnable", False0},
        {"AWEMRLaunchForceUpdateManager", YES, "needBlockLaunch", Launch},
        {"AWEMRForceUpdateViewController", NO, "showForceUpdateDialog", Dismiss},
        {"AWETeenVersionUpdateManager", NO, "canShow", False0},
        {"AWETeenVersionUpdateManager", NO, "showWithCloseCallback:", Close},
        {"AWEAccountForceUpgradeManager", YES, "shouldShowUpgradeAPPPanel", False0},
        {"AWEAccountForceUpgradeManager", NO, "showUpgradeAPPPanelWithMessage:", Ignore1},
        {"AWEAccountForceUpgradeManager", NO, "showUpgradeAPPPanelWithMessage:completion:", Continue1},
        {"AWEUserContextManager", NO, "showUpgradeAPPMessage:", False1},
        {"AWEAccountForceUpgradeManager", NO, "showIdentityUpgradeAPPPanelWithTitle:message:confirmTitle:cancelTitle:completion:", False5},
        {"AWEAccountForceUpgradeManager", NO, "showIdentityUpgradeAPPPanelWithTitle:message:confirmTitle:cancelTitle:onViewController:", Ignore5},
    };
    for (NSUInteger i = 0; i < sizeof(bindings) / sizeof(bindings[0]); ++i) {
        Binding b = bindings[i];
        Class cls = objc_getClass(b.cls);
        if (b.action == Launch && !FVHasSignature(class_getClassMethod(cls,
                sel_registerName("judgeResultWithNeedBlock:reason:")), "@B@")) continue;
        if (b.action == Dismiss && !FVHasSignature(class_getInstanceMethod(cls,
                sel_registerName("dismissBlock")), "b")) continue;
        FVHook(b.cls, b.classMethod, b.selector, Signature(b.action), ^IMP(IMP original, SEL selector) {
            return Handler(b.action);
        });
    }
}
