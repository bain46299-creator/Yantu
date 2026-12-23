#import <UIKit/UIKit.h>
#import <MapKit/MapKit.h>
#import "Coverage.h"
#import "World.m"
#import "Basic.m"
#if !YANTU_BASIC
#import <CoreLocation/CoreLocation.h>
#import <QuartzCore/QuartzCore.h>
#import <AVFAudio/AVFAudio.h>
#import <Speech/Speech.h>
#import "Motion.h"
#import "ServiceAreas.h"
#import "Domestic.m"
#import "Ride.h"
#import "MapProbe.h"
#import "Routing.m"
#import "Journey.m"
#import "Voice.m"
#import "Phone.m"
#if YANTU_CARPLAY
#import <CarPlay/CarPlay.h>
#import "Car.m"
#endif
#endif

@interface YantuApplication : UIResponder <UIApplicationDelegate>
@end
@implementation YantuApplication
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    return YES;
}
@end

@interface YantuScene : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation YantuScene
#if !YANTU_BASIC
// A launch interrupted during UI setup uses the basic controller next time.
// No coordinates, diagnostics or phone identifiers are written to this file.
- (NSURL *)startupMarker {
    NSURL *cache = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory
                                                        inDomains:NSUserDomainMask]
                       .firstObject;
    return [cache URLByAppendingPathComponent:@"yt-opening-25"];
}
- (void)finishStartup {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(finishStartup) object:nil];
    NSURL *url = self.startupMarker;
    if (url)
        [NSFileManager.defaultManager removeItemAtURL:url error:NULL];
}
- (void)startFull {
    NSURL *url = self.startupMarker;
    if (url)
        [[NSData data] writeToURL:url atomically:YES];
    self.window.rootViewController = [[YTMapViewController alloc] init];
    [self performSelector:@selector(finishStartup) withObject:nil afterDelay:6];
}
- (void)sceneDidEnterBackground:(UIScene *)scene {
    [self finishStartup];
}
#endif
- (void)scene:(UIScene *)scene
    willConnectToSession:(UISceneSession *)session
                 options:(UISceneConnectionOptions *)options {
    if (![scene isKindOfClass:UIWindowScene.class])
        return;
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
#if YANTU_BASIC
    self.window.rootViewController = [[YTBasicController alloc] init];
#else
    NSURL *marker = self.startupMarker;
    if (marker && [NSFileManager.defaultManager fileExistsAtPath:marker.path]) {
        YTBasicController *basic = [[YTBasicController alloc] init];
        __weak YantuScene *owner = self;
        basic.retry = ^{
            [owner startFull];
        };
        self.window.rootViewController = basic;
        [self finishStartup];
    } else {
        [self startFull];
    }
#endif
    [self.window makeKeyAndVisible];
}
- (void)sceneDidDisconnect:(UIScene *)scene {
#if !YANTU_BASIC
    [self finishStartup];
    if ([self.window.rootViewController isKindOfClass:YTMapViewController.class])
        [(YTMapViewController *)self.window.rootViewController ytDetach];
#endif
    self.window = nil;
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(YantuApplication.class));
    }
}
