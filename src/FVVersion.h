#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const FVTargetVersion;
FOUNDATION_EXPORT NSString *const FVTargetBuild;

typedef NS_ENUM(NSUInteger, FVRoute) {
    FVRouteUnchanged,
    FVRouteFeed,
    FVRouteUpdate,
    FVRouteLogin,
};

@interface FVVersion : NSObject

@property(nonatomic, readonly, getter=isActive) BOOL active;

- (instancetype)initWithVersion:(nullable id)version build:(nullable id)build;
- (nullable id)versionValue:(nullable id)value;
- (nullable id)userAgent:(nullable id)value;
- (nullable id)parameters:(nullable id)value;
- (nullable id)headers:(nullable id)value;
- (nullable id)URL:(nullable id)value;
- (nullable id)JSONParameters:(nullable id)value;

@end

FVRoute FVRouteForURL(id _Nullable value);

NS_ASSUME_NONNULL_END
