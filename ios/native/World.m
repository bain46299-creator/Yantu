#import <MapLibre/MapLibre.h>
static NSString *YTStyle(void) {
    static NSString *style;
    if (!style)
        style = [NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"World"
                                                                        withExtension:@"json"]
                                         encoding:NSUTF8StringEncoding
                                            error:NULL];
    return style;
}
static MLNMapView *YTMap(CGRect frame) {
    MLNMapView *map = [[MLNMapView alloc] initWithFrame:frame styleJSON:YTStyle()];
    map.automaticallyAdjustsContentInset = NO;
    map.zoomEnabled = YES;
    map.scrollEnabled = YES;
    map.pitchEnabled = YES;
    map.rotateEnabled = YES;
    map.preferredFramesPerSecond = MLNMapViewPreferredFramesPerSecondMaximum;
    return map;
}
static void YTTrack(MLNMapView *map, MLNUserTrackingMode mode, BOOL animated) {
    [map setUserTrackingMode:mode animated:animated completionHandler:nil];
}
static void YTOverview(MLNMapView *map, BOOL animated) {
    YTTrack(map, MLNUserTrackingModeNone, NO);
    MLNCoordinateBounds bounds = MLNCoordinateBoundsMake((CLLocationCoordinate2D){YTSouth, YTWest},
                                                         (CLLocationCoordinate2D){YTNorth, YTEast});
    [map setVisibleCoordinateBounds:bounds
                        edgePadding:UIEdgeInsetsMake(12, 12, 12, 12)
                           animated:animated && !UIAccessibilityIsReduceMotionEnabled()
                  completionHandler:nil];
}
static NSString *YTText(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}
static MKMapItem *YTPlace(CLLocationCoordinate2D c, NSString *name, NSString *address) {
    if (!CLLocationCoordinate2DIsValid(c))
        return nil;
#if YANTU_BASIC
    MKMapItem *item = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:c]];
#else
    MKAddress *postal =
        address.length ? [[MKAddress alloc] initWithFullAddress:address shortAddress:nil] : nil;
    MKMapItem *item = [[MKMapItem alloc] initWithLocation:[[CLLocation alloc] initWithLatitude:c.latitude
                                                                                     longitude:c.longitude]
                                                  address:postal];
#endif
    item.name = name.length ? name : @"标记的位置";
    return item;
}
static NSMutableURLRequest *YTRequest(NSURL *url) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:url
                                                     cachePolicy:NSURLRequestUseProtocolCachePolicy
                                                 timeoutInterval:16];
    [r setValue:@"YantuMap/2.5 (iPhone; app.yantu.localmap)" forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    return r;
}
// Search is explicit only. Reuse results, do not send keystrokes, and limit network requests.
@interface YTSearch : NSObject
@property (nonatomic, strong) NSURLSessionDataTask *task;
@property (nonatomic) BOOL cancelled;
- (void)cancel;
- (void)search:(NSString *)term
           map:(MLNMapView *)map
         local:(BOOL)local
          done:(void (^)(NSArray *, NSString *))done;
@end
@implementation YTSearch
- (void)cancel {
    self.cancelled = YES;
    [_task cancel];
}
- (void)search:(NSString *)term
           map:(MLNMapView *)map
         local:(BOOL)local
          done:(void (^)(NSArray *, NSString *))done {
    static NSCache *cache;
    static NSTimeInterval last = 0;
    if (!cache) {
        cache = [[NSCache alloc] init];
        cache.countLimit = 40;
    }
    NSString *q = [term stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!q.length || q.length > 160) {
        done(@[], @"请输入有效的地点名称");
        return;
    }
    NSURLComponents *parts =
        [NSURLComponents componentsWithString:@"https://nominatim.openstreetmap.org/search"];
    NSMutableArray *fields = [@[
        [NSURLQueryItem queryItemWithName:@"format" value:@"jsonv2"],
        [NSURLQueryItem queryItemWithName:@"q" value:q],
        [NSURLQueryItem queryItemWithName:@"limit" value:@"12"],
        [NSURLQueryItem queryItemWithName:@"accept-language" value:@"zh-CN,zh,en"]
    ] mutableCopy];
    if (local && map) {
        MLNCoordinateBounds box = map.visibleCoordinateBounds;
        NSString *bounds = [NSString stringWithFormat:@"%.5f,%.5f,%.5f,%.5f", box.sw.longitude,
                                                      box.ne.latitude, box.ne.longitude, box.sw.latitude];
        [fields addObject:[NSURLQueryItem queryItemWithName:@"viewbox" value:bounds]];
        [fields addObject:[NSURLQueryItem queryItemWithName:@"bounded" value:@"1"]];
    }
    parts.queryItems = fields;
    NSString *key = parts.URL.absoluteString;
    NSArray *old = [cache objectForKey:key];
    if (old) {
        done(old, nil);
        return;
    }
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (last && now - last < 1.1) {
        done(@[], @"请稍后再点搜索");
        return;
    }
    last = now;
    __weak YTSearch *owner = self;
    self.task = [NSURLSession.sharedSession
        dataTaskWithRequest:YTRequest(parts.URL)
          completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
              NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class]
                                   ? [(NSHTTPURLResponse *)resp statusCode]
                                   : 0;
              id json = (!error && data.length && data.length < 1500000 && code == 200)
                            ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]
                            : nil;
              dispatch_async(dispatch_get_main_queue(), ^{
                  YTSearch *search = owner;
                  if (!search)
                      return;
                  search.task = nil;
                  if (search.cancelled)
                      return;
                  if (![json isKindOfClass:NSArray.class]) {
                      done(@[], @"搜索服务暂不可用，请稍后重试");
                      return;
                  }
                  NSMutableArray *places = [NSMutableArray array];
                  for (id row in json) {
                      if (![row isKindOfClass:NSDictionary.class])
                          continue;
                      NSString *lat = YTText(row[@"lat"]), *lon = YTText(row[@"lon"]);
                      double y, x;
                      if (!lat.length || !lon.length ||
                          ![[NSScanner scannerWithString:lat] scanDouble:&y] ||
                          ![[NSScanner scannerWithString:lon] scanDouble:&x])
                          continue;
                      NSString *title = YTText(row[@"name"]), *address = YTText(row[@"display_name"]);
                      MKMapItem *place =
                          YTPlace((CLLocationCoordinate2D){y, x}, title.length ? title : address, address);
                      if (place)
                          [places addObject:place];
                  }
                  [cache setObject:places forKey:key];
                  done(places, nil);
              });
          }];
    [self.task resume];
}
@end
