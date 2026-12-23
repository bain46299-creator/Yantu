#import "Polyline.h"
@interface YTStep : NSObject
@property(nonatomic, copy) NSString *instructions;
@property(nonatomic) double distance;
@end
@implementation YTStep
@end

@interface YTPath : NSObject
@property(nonatomic) BOOL fromSystem;
@property(nonatomic, strong) MKPolyline *polyline;
@property(nonatomic, strong) MLNPolyline *line;
@property(nonatomic, copy) NSString *name;
@property(nonatomic) double distance, expectedTravelTime;
@property(nonatomic, strong) NSArray<YTStep *> *steps;
@end
@implementation YTPath
@end

static YTPath *YTParsePath(id root) {
    if (![root isKindOfClass:NSDictionary.class])
        return nil;
    NSDictionary *trip = root[@"trip"];
    if (![trip isKindOfClass:NSDictionary.class] || ![trip[@"legs"] isKindOfClass:NSArray.class])
        return nil;
    NSDictionary *leg = [trip[@"legs"] firstObject], *sum = trip[@"summary"];
    if (![leg isKindOfClass:NSDictionary.class] || ![sum isKindOfClass:NSDictionary.class])
        return nil;
    NSString *shape = YTText(leg[@"shape"]);
    if (!shape.length || shape.length > 2000000 || ![leg[@"maneuvers"] isKindOfClass:NSArray.class] ||
        ![sum[@"length"] isKindOfClass:NSNumber.class] || ![sum[@"time"] isKindOfClass:NSNumber.class])
        return nil;
    NSData *data = [shape dataUsingEncoding:NSASCIIStringEncoding];
    if (!data.length)
        return nil;
    const unsigned char *p = data.bytes, *end = p + data.length;
    NSMutableData *coords = [NSMutableData dataWithCapacity:MIN(data.length * 3, 1024 * 1024)];
    int64_t lat = 0, lon = 0;
    while (p < end) {
        if (!YTNextPoint(&p, end, &lat, &lon))
            return nil;
        CLLocationCoordinate2D c = {lat / 1e6, lon / 1e6};
        [coords appendBytes:&c length:sizeof(c)];
    }
    NSUInteger count = coords.length / sizeof(CLLocationCoordinate2D);
    if (count < 2 || count > 100000)
        return nil;
    double distance = [sum[@"length"] doubleValue] * 1000;
    double duration = [sum[@"time"] doubleValue];
    if (!isfinite(distance) || distance <= 0 || distance >= 50000000 || !isfinite(duration) ||
        duration < 0 || duration >= 1e8)
        return nil;
    YTPath *route = [[YTPath alloc] init];
    route.polyline = [MKPolyline polylineWithCoordinates:coords.bytes count:count];
    route.line = [MLNPolyline polylineWithCoordinates:coords.bytes count:count];
    route.distance = distance;
    route.expectedTravelTime = duration;
    route.name = @"OpenStreetMap · Valhalla";
    NSMutableArray *steps = [NSMutableArray array];
    for (id row in leg[@"maneuvers"]) {
        if (![row isKindOfClass:NSDictionary.class] || ![row[@"length"] isKindOfClass:NSNumber.class])
            return nil;
        double stepLength = [row[@"length"] doubleValue] * 1000;
        if (!isfinite(stepLength) || stepLength < 0)
            return nil;
        YTStep *step = [[YTStep alloc] init];
        step.distance = stepLength;
        step.instructions = YTText(row[@"instruction"]) ?: @"";
        [steps addObject:step];
    }
    route.steps = steps;
    return steps.count ? route : nil;
}

static YTPath *YTSystemPath(MKRoute *native) {
    NSUInteger n = native.polyline.pointCount;
    if (n < 2 || n > 500000 || !(native.distance > 0))
        return nil;
    NSMutableData *data = [NSMutableData dataWithLength:n * sizeof(CLLocationCoordinate2D)];
    [native.polyline getCoordinates:data.mutableBytes range:NSMakeRange(0, n)];
    YTPath *path = [[YTPath alloc] init];
    path.line = [MLNPolyline polylineWithCoordinates:data.bytes count:n];
    path.fromSystem = YES;
    path.polyline = native.polyline;
    path.distance = native.distance;
    path.expectedTravelTime = native.expectedTravelTime;
    path.name = native.name.length ? native.name : @"系统地图";
    NSMutableArray *steps = [NSMutableArray array];
    for (MKRouteStep *step in native.steps) {
        YTStep *item = [[YTStep alloc] init];
        item.distance = step.distance;
        item.instructions = step.instructions ?: @"";
        [steps addObject:item];
    }
    path.steps = steps;
    return steps.count ? path : nil;
}
@interface YTDirections : NSObject
@property(nonatomic, strong) NSArray<YTPath *> *choices;
@property(nonatomic, strong) MKDirections *systemTask;
@property(nonatomic, strong) MKMapItem *source, *destination;
@property(nonatomic) MKDirectionsTransportType mode;
@property(nonatomic, strong) NSURLSessionDataTask *task;
- (void)cancel;
- (void)calculate:(void (^)(YTPath *))done;
@end
@implementation YTDirections
- (void)cancel {
    [_systemTask cancel];
    _systemTask = nil;
    [_task cancel];
    _task = nil;
}
- (void)calculate:(void (^)(YTPath *))done {
    if (_mode == YTElectricMode) {
        done(nil);
        return;
    }
    CLLocationCoordinate2D a = _source.location.coordinate, b = _destination.location.coordinate;
    if (YTLocalRoute(a.latitude, a.longitude, b.latitude, b.longitude)) {
        MKDirectionsRequest *request = [[MKDirectionsRequest alloc] init];
        request.source = _source;
        request.destination = _destination;
        request.transportType = _mode;
        request.requestsAlternateRoutes = YES;
        __weak YTDirections *owner = self;
        _systemTask = [[MKDirections alloc] initWithRequest:request];
        [_systemTask
            calculateDirectionsWithCompletionHandler:^(MKDirectionsResponse *response, NSError *error) {
                void (^finish)(void) = ^{
                    YTDirections *operation = owner;
                    if (!operation || !operation.systemTask)
                        return;
                    operation.systemTask = nil;
                    if (error) {
                        done(nil);
                        return;
                    }
                    NSMutableArray *valid = [NSMutableArray array];
                    for (MKRoute *item in response.routes) {
                        YTPath *path = YTSystemPath(item);
                        if (path)
                            [valid addObject:path];
                        if (valid.count == 3)
                            break;
                    }
                    operation.choices = [valid copy];
                    done(valid.firstObject);
                };
                if (NSThread.isMainThread)
                    finish();
                else
                    dispatch_async(dispatch_get_main_queue(), finish);
            }];
        return;
    }
    NSString *cost = _mode == MKDirectionsTransportTypeWalking   ? @"pedestrian"
                     : _mode == MKDirectionsTransportTypeCycling ? @"bicycle"
                                                                 : @"auto";
    NSDictionary *params = @{
        @"locations" : @[
            @{@"lat" : @(a.latitude), @"lon" : @(a.longitude)},
            @{@"lat" : @(b.latitude), @"lon" : @(b.longitude)}
        ],
        @"costing" : cost,
        @"units" : @"kilometers",
        @"language" : @"zh-CN",
        @"shape_format" : @"polyline6"
    };
    NSMutableURLRequest *request =
        YTRequest([NSURL URLWithString:@"https://valhalla1.openstreetmap.de/route"]);
    request.HTTPMethod = @"POST";
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:params options:0 error:NULL];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    __weak YTDirections *owner = self;
    _task = [NSURLSession.sharedSession
        dataTaskWithRequest:request
          completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
              NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class]
                                   ? [(NSHTTPURLResponse *)resp statusCode]
                                   : 0;
              id json = (!err && data.length && data.length < 12000000 && code == 200)
                            ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]
                            : nil;
              dispatch_async(dispatch_get_main_queue(), ^{
                  YTDirections *operation = owner;
                  if (!operation || !operation.task)
                      return;
                  operation.task = nil;
                  done(YTParsePath(json));
              });
          }];
    [_task resume];
}
@end
