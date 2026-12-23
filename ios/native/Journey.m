// Navigation state is shared across the handset and a separately connected CarPlay scene.
// CLLocation and MKMapItem stay in the system coordinate space throughout.
static NSString *Distance(double meters) {
    if (!isfinite(meters) || meters < 0)
        meters = 0;
    return meters < 999.5 ? [NSString stringWithFormat:@"%.0f 米", meters]
                          : [NSString stringWithFormat:@"%.1f 公里", meters / 1000];
}
static NSString *YTTravelTime(double seconds) {
    if (!isfinite(seconds) || seconds < 0)
        seconds = 0;
    else if (seconds > 86400.0 * 30)
        seconds = 86400.0 * 30;
    long m = (long)((seconds + 59) / 60);
    if (m < 1)
        m = 1;
    if (m >= 60)
        return m % 60 ? [NSString stringWithFormat:@"%ld 小时 %ld 分钟", m / 60, m % 60]
                      : [NSString stringWithFormat:@"%ld 小时", m / 60];
    return [NSString stringWithFormat:@"%ld 分钟", m];
}
static NSString *Address(MKMapItem *item) {
    return item.address.shortAddress ?: item.address.fullAddress ?: @"地图标记";
}
static NSArray *Stored(NSString *key) {
    NSData *data = [[NSUserDefaults standardUserDefaults] dataForKey:key];
    if (!data.length || data.length > 4 * 1024 * 1024)
        return @[];
    NSSet *classes = [NSSet setWithObjects:NSArray.class, MKMapItem.class, nil];
    @try {
        id list = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:NULL];
        if (![list isKindOfClass:NSArray.class] || [list count] > 12)
            return @[];
        NSMutableArray *valid = [NSMutableArray array];
        for (id item in list)
            if (YTValidPlace(item))
                [valid addObject:item];
        return valid;
    } @catch (NSException *exception) {
        // Ignore unreadable archives left by an earlier app or system release.
        return @[];
    }
}
static void Save(NSString *key, NSArray *places) {
    NSData *data;
    @try {
        data = [NSKeyedArchiver archivedDataWithRootObject:places requiringSecureCoding:YES error:NULL];
    } @catch (NSException *exception) {
        return;
    }
    if (data)
        [[NSUserDefaults standardUserDefaults] setObject:data forKey:key];
}
static void SaveFirst(NSString *key, MKMapItem *item) {
    NSMutableArray *list = [NSMutableArray array];
    [list addObject:item];
    for (MKMapItem *old in Stored(key)) {
        if ([old.location distanceFromLocation:item.location] > 15)
            [list addObject:old];
        if (list.count >= 12)
            break;
    }
    Save(key, list);
}
@protocol YTRouteDisplay
- (void)journeyChanged;
- (void)positionChanged;
@end

@interface YTRouteSession : NSObject <CLLocationManagerDelegate, AVSpeechSynthesizerDelegate>
@property(nonatomic, weak) id<YTRouteDisplay> phone, car;
@property(nonatomic, strong) CLLocationManager *gps;
@property(nonatomic, strong) CLLocation *fix;
@property(nonatomic, strong) NSTimer *expiry;
@property(nonatomic, strong) MKMapItem *destination, *origin;
@property(nonatomic, strong) YTDirections *pending;
@property(nonatomic, strong) NSArray<YTPath *> *routes;
@property(nonatomic, strong) YTPath *route;
@property(nonatomic, strong) NSString *status, *instruction;
@property(nonatomic, strong) AVSpeechSynthesizer *speech;
@property(nonatomic) MKDirectionsTransportType mode;
@property(nonatomic) BOOL active, muted, arrived, waiting, remotePreview;
@property(nonatomic) double remaining, eta, untilTurn, progress, rerouteTime;
@property(nonatomic) NSInteger misses, announced;
+ (instancetype)shared;
- (void)request;
- (BOOL)authorized;
- (BOOL)usable;
- (void)preview:(MKMapItem *)place mode:(MKDirectionsTransportType)mode;
- (void)select:(YTPath *)route;
- (void)requestRemoteRoute;
- (void)start;
- (void)clear;
@end

@implementation YTRouteSession
+ (instancetype)shared {
    static YTRouteSession *state;
    if (!state)
        state = [[YTRouteSession alloc] init];
    return state;
}
- (instancetype)init {
    if ((self = [super init])) {
        _mode = MKDirectionsTransportTypeAutomobile;

        _muted = [[NSUserDefaults standardUserDefaults] boolForKey:@"quiet"];
    }
    return self;
}
- (void)changed {
    [self.phone journeyChanged];
    [self.car journeyChanged];
}
- (void)position {
    [self.phone positionChanged];
    [self.car positionChanged];
}
- (BOOL)authorized {
    return _gps && (_gps.authorizationStatus == kCLAuthorizationStatusAuthorizedWhenInUse ||
                    _gps.authorizationStatus == kCLAuthorizationStatusAuthorizedAlways);
}
- (BOOL)usable {
    return self.authorized && _gps.accuracyAuthorization == CLAccuracyAuthorizationFullAccuracy && _fix &&
           _fix.horizontalAccuracy <= 65 &&
           YFresh(_fix.horizontalAccuracy, -_fix.timestamp.timeIntervalSinceNow);
}
- (void)request {
    if (!_gps) {
        _gps = [[CLLocationManager alloc] init];
        _gps.desiredAccuracy = kCLLocationAccuracyBest;
        _gps.distanceFilter = 3;
        _gps.delegate = self;
    }
    if (_gps.authorizationStatus == kCLAuthorizationStatusNotDetermined)
        [_gps requestWhenInUseAuthorization];
    else if (self.authorized) {
        if (!self.usable)
            _gps.distanceFilter = -1;
        [_gps startUpdatingLocation];
    }
    [self position];
}
- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    if (self.authorized)
        [manager startUpdatingLocation];
    else {
        [manager stopUpdatingLocation];
        _fix = nil;
        [_expiry invalidate];
        _expiry = nil;
    }
    if (!self.authorized || _gps.accuracyAuthorization != CLAccuracyAuthorizationFullAccuracy) {
        if (!_origin && (_active || _pending || _route))
            [self clear];
    }
    [self position];
}
- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    if ([error.domain isEqualToString:kCLErrorDomain] && error.code == kCLErrorLocationUnknown)
        return;
    [_expiry invalidate];
    _expiry = nil;
    _fix = nil;
    [self position];
}
- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    CLLocation *next = locations.lastObject;
    if (!self.authorized || !next || !CLLocationCoordinate2DIsValid(next.coordinate) ||
        !YFresh(next.horizontalAccuracy, -next.timestamp.timeIntervalSinceNow))
        return;
    NSTimeInterval dt = _fix ? [next.timestamp timeIntervalSinceDate:_fix.timestamp] : 1;
    if (_fix && (dt < 0 || (dt == 0 && next.horizontalAccuracy >= _fix.horizontalAccuracy)))
        return;
    _fix = next;
    _gps.distanceFilter = self.usable ? (_active ? 1 : 3) : -1;
    [_expiry invalidate];
    __weak YTRouteSession *owner = self;
    _expiry = [NSTimer
        scheduledTimerWithTimeInterval:YClamp(15.1 + next.timestamp.timeIntervalSinceNow, .1, 16)
                               repeats:NO
                                 block:^(NSTimer *timer) {
                                     YTRouteSession *journey = owner;
                                     if (!journey || timer != journey.expiry)
                                         return;
                                     journey.expiry = nil;
                                     journey.fix = nil;
                                     journey.gps.distanceFilter = -1;
                                     if (journey.active)
                                         [journey.speech stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
                                     [journey position];
                                 }];
    if (_waiting && self.usable && !_pending)
        [self calculate];
    if (_active && self.usable)
        [self advance:next];
    [self position];
}
- (void)ytCancelDirections {
    YTDirections *old = _pending;
    if (!old)
        return;
    _pending = nil;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ytTimeout:) object:old];
    [old cancel];
}
- (void)ytFailed:(NSString *)message {
    _status = message;
    if (_active) {
        _instruction = @"暂时偏离路线";
        _misses = 3;
        _rerouteTime = NSDate.date.timeIntervalSince1970;
    }
    [self changed];
    [self position];
}
- (void)ytTimeout:(YTDirections *)task {
    if (task != _pending || !task)
        return;
    [self ytCancelDirections];
    [self ytFailed:@"路线请求超时，请检查网络后重试"];
}
- (void)clear {
    [self ytCancelDirections];
    _routes = nil;
    _route = nil;
    _remotePreview = NO;
    _destination = nil;
    _origin = nil;
    _active = NO;
    _waiting = NO;
    _arrived = NO;
    _instruction = nil;
    _status = nil;
    _progress = 0;
    _misses = 0;
    [_speech stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    [self releaseAudio];
    _gps.distanceFilter = 3;
    _gps.desiredAccuracy = kCLLocationAccuracyBest;
    _gps.allowsBackgroundLocationUpdates = NO;
    UIApplication.sharedApplication.idleTimerDisabled = NO;
    [self changed];
}
- (void)preview:(MKMapItem *)place mode:(MKDirectionsTransportType)mode {
    if (!YTValidPlace(place) || self.active)
        return;
    [self ytCancelDirections];
    _route = nil;
    _routes = nil;
    _arrived = NO;
    _destination = place;
    _mode = mode;
    _remotePreview = NO;
    _instruction = nil;
    if (_mode == YTElectricMode) {
        _waiting = NO;
        _status = nil;
        [self changed];
        return;
    }
    _waiting = YES;
    _status = @"等待精确定位…";
    if (_origin || self.usable)
        [self calculate];
    else {
        if (self.authorized)
            [self request];
        [self changed];
    }
}
- (void)requestRemoteRoute {
    if (!_remotePreview || _active || _pending || !_destination || _mode == YTElectricMode)
        return;
    if (!_origin && !self.usable) {
        [self request];
        return;
    }
    [self calculate];
}
- (void)calculate {
    if (_mode == YTElectricMode || !_destination || _pending || (!_origin && !self.usable))
        return;
    _waiting = NO;
    if (!_origin && !_active && !_remotePreview) {
        CLLocationCoordinate2D a = _fix.coordinate, b = _destination.location.coordinate;
        if (YTRemotePreview(a.latitude, a.longitude, b.latitude, b.longitude)) {
            _remotePreview = YES;
            _status = @"目的地较远，可改选当地出发地";
            [self changed];
            return;
        }
    }
    _remotePreview = NO;
    _pending = [[YTDirections alloc] init];
    _pending.source = _origin ?: [[MKMapItem alloc] initWithLocation:_fix address:nil];
    _pending.destination = _destination;
    _pending.mode = _mode;
    _status = _active ? @"正在重新规划…" : @"正在规划路线…";
    [self changed];
    [self performSelector:@selector(ytTimeout:) withObject:_pending afterDelay:14];
    __weak YTDirections *task = _pending;
    [_pending calculate:^(YTPath *route) {
        if (!task || task != self.pending)
            return;
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ytTimeout:) object:task];
        NSArray *choices = task.choices;
        self.pending = nil;
        if (!route) {
            [self ytFailed:self.active ? @"路线暂不可用，请留意路标"
                                       : @"未找到路线，请检查网络或切换出行方式"];
            return;
        }
        self.routes = choices.count ? choices : @[ route ];
        [self select:route];
    }];
}
- (void)select:(YTPath *)route {
    if (!route || route.polyline.pointCount < 2)
        return;
    _route = route;
    _status = nil;
    _progress = 0;
    _misses = 0;
    _announced = -1;
    _remaining = route.distance;
    _eta = route.expectedTravelTime;
    _instruction = nil;
    if (_active && self.usable)
        [self advance:_fix];
    [self changed];
    [self position];
}
- (void)start {
    if (_mode == YTElectricMode || !_route || _active || _arrived || _origin)
        return;
    if (!self.usable) {
        _status = @"请等待精确定位后再出发";
        [self request];
        [self changed];
        return;
    }
    _status = nil;
    _active = YES;
    _gps.distanceFilter = 1;
    _gps.desiredAccuracy = kCLLocationAccuracyBestForNavigation;
    _gps.allowsBackgroundLocationUpdates = YES;
    _gps.showsBackgroundLocationIndicator = YES;
    UIApplication.sharedApplication.idleTimerDisabled = YES;
    _rerouteTime = 0;
    [self advance:_fix];
    [self changed];
    [self position];
}
- (void)advance:(CLLocation *)fix {
    MKPolyline *line = _route.polyline;
    NSUInteger count = line.pointCount;
    if (count < 2)
        return;
    const MKMapPoint *points = line.points;
    MKMapPoint q = MKMapPointForCoordinate(fix.coordinate);
    double scale = MKMetersPerMapPointAtLatitude(fix.coordinate.latitude);
    double total = 0;
    YMatch match = {0, 1e12, 1e12};
    for (NSUInteger i = 1; i < count; i++) {
        MKMapPoint p = points[i - 1];
        double dx = (points[i].x - p.x) * scale, dy = (points[i].y - p.y) * scale;
        double len = __builtin_sqrt(dx * dx + dy * dy);
        YConsider(&match, (q.x - p.x) * scale, (q.y - p.y) * scale, dx, dy, len, total, _progress);
        total += len;
    }
    if (total <= 0)
        return;
    if (match.gap > YClamp(fix.horizontalAccuracy * 1.6, 45, 100)) {
        _misses++;
        double now = fix.timestamp.timeIntervalSince1970;
        if (_misses >= 3) {
            if (_misses == 3)
                [_speech stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
            _instruction = @"偏离路线";
            _untilTurn = 0;
            if (!_pending && now - _rerouteTime > 15) {
                _rerouteTime = now;
                [self calculate];
            }
        }
        return;
    }
    if (_misses >= 3) {
        [self ytCancelDirections];
        _status = nil;
    }
    _misses = 0;
    _progress = match.along;
    double fraction = YClamp(1 - _progress / total, 0, 1);
    _remaining = fraction * _route.distance;
    _eta = fraction * _route.expectedTravelTime;
    if (_remaining < 22 && fix.horizontalAccuracy < 35 &&
        [fix distanceFromLocation:_destination.location] < 50) {
        _active = NO;
        _arrived = YES;
        _instruction = @"已到达目的地";
        _remaining = 0;
        _eta = 0;
        _gps.allowsBackgroundLocationUpdates = NO;
        _gps.desiredAccuracy = kCLLocationAccuracyBest;
        _gps.distanceFilter = 3;
        UIApplication.sharedApplication.idleTimerDisabled = NO;
        [self speak:_instruction];
        [self changed];
        return;
    }
    double traversed = _route.distance - _remaining, offset = 0;
    NSString *text = @"到达目的地";
    _untilTurn = _remaining;
    NSInteger index = 0;
    for (YTStep *step in _route.steps) {
        if (offset > traversed + 5 && step.instructions.length) {
            text = step.instructions;
            _untilTurn = offset - traversed;
            break;
        }
        index++;
        offset += step.distance;
    }
    _instruction = text;
    NSInteger cue = index * 2 + (_untilTurn <= 80 ? 1 : 0);
    if (_untilTurn <= 450 && cue != _announced) {
        _announced = cue;
        [self speak:_untilTurn >= 10 ? [NSString stringWithFormat:@"%@后，%@", Distance(_untilTurn), text]
                                     : text];
    }
}
- (void)releaseAudio {
    if (_speech && !_speech.speaking)
        [[AVAudioSession sharedInstance]
              setActive:NO
            withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                  error:NULL];
}
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer
    didFinishSpeechUtterance:(AVSpeechUtterance *)utterance {
    [self releaseAudio];
}
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer
    didCancelSpeechUtterance:(AVSpeechUtterance *)utterance {
    [self releaseAudio];
}
- (void)speak:(NSString *)text {
    if (_muted || !text.length)
        return;
    AVAudioSession *audio = [AVAudioSession sharedInstance];
    [audio setCategory:AVAudioSessionCategoryPlayback
           withOptions:AVAudioSessionCategoryOptionMixWithOthers | AVAudioSessionCategoryOptionDuckOthers
                 error:NULL];
    [audio setActive:YES error:NULL];
    if (!_speech) {
        _speech = [[AVSpeechSynthesizer alloc] init];
        _speech.delegate = self;
    }
    [_speech stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    AVSpeechUtterance *u = [AVSpeechUtterance speechUtteranceWithString:text];
    u.voice = [AVSpeechSynthesisVoice voiceWithLanguage:@"zh-CN"];
    [_speech speakUtterance:u];
}
@end
