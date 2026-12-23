static CGRect Box(double x, double y, double w, double h) { return (CGRect){{x, y}, {w, h}}; }
static UIImage *Symbol(NSString *name, double size) {
    return [UIImage systemImageNamed:name
                   withConfiguration:[UIImageSymbolConfiguration
                                         configurationWithPointSize:size
                                                             weight:UIImageSymbolWeightSemibold]];
}
static void Round(UIView *v, double radius) {
    v.layer.cornerRadius = radius;
    v.layer.cornerCurve = kCACornerCurveContinuous;
    v.clipsToBounds = YES;
}
static UIVisualEffectView *Glass(UIView *parent, BOOL interactive) {
    UIVisualEffect *effect = nil;
    if (!UIAccessibilityIsReduceTransparencyEnabled()) {
        UIGlassEffect *glass = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
        glass.interactive = interactive;
        effect = glass;
    }
    UIVisualEffectView *v = [[UIVisualEffectView alloc] initWithEffect:effect];
    if (!effect)
        v.backgroundColor = UIColor.secondarySystemBackgroundColor;
    [parent addSubview:v];
    return v;
}
static UILabel *Label(UIView *parent, CGRect frame, NSString *text, double size, BOOL bold) {
    UILabel *v = [[UILabel alloc] initWithFrame:frame];
    v.text = text;
    v.textColor = bold ? [UIColor labelColor] : [UIColor secondaryLabelColor];
    v.font = [[UIFontMetrics defaultMetrics]
        scaledFontForFont:[UIFont systemFontOfSize:size
                                            weight:bold ? UIFontWeightSemibold : UIFontWeightRegular]
         maximumPointSize:size * 1.3];
    v.adjustsFontForContentSizeCategory = YES;
    v.adjustsFontSizeToFitWidth = YES;
    v.minimumScaleFactor = .75;
    v.userInteractionEnabled = NO;
    [parent addSubview:v];
    return v;
}
static UIButton *Button(UIView *parent, CGRect frame, NSString *title, NSString *icon, double iconSize,
                        id target, SEL action) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = frame;
    b.accessibilityLabel = title;
    if (icon)
        [b setImage:Symbol(icon, iconSize) forState:UIControlStateNormal];
    else
        [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    if (action)
        [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:b];
    return b;
}
#import "Account.m"
#import "Layers.h"

static void RemoveAll(UIView *view) {
    for (UIView *v in view.subviews)
        [v removeFromSuperview];
}
static NSString *KeyFor(NSInteger slot) { return slot == 1 ? @"home" : slot == 2 ? @"work" : @"saved"; }
static NSString *SlotName(NSInteger slot) {
    return slot == 1   ? @"家"
           : slot == 2 ? @"公司"
           : slot == 4 ? @"出发地"
           : slot == 5 ? @"目的地"
                       : @"收藏地点";
}
static const double Fold = 61;
typedef enum { Browse, Find, Detail, Guide } Page;

@interface YTMapViewController : UIViewController <MLNMapViewDelegate, UITextFieldDelegate, YTRouteDisplay,
                                                   UIGestureRecognizerDelegate, YTLocalEvents> {
    MKMapView *_china;
    MKLocalSearch *_localQuery;
    MKMapItemRequest *_feature;
    YTLocalDelegate *_localDelegate;
    MKPointAnnotation *_localPin, *_localStart;
    MKPolyline *_localRoute;
    UIPanGestureRecognizer *_mapPan;
    UIPinchGestureRecognizer *_mapPinch;
    YTMode _engine;
    NSInteger _scope;
    YTLayer _localLayer;
    BOOL _awaitingImagery, _temporarySystem;
    YTMode _preSatelliteMode;
    NSInteger _streetAttempt;
    BOOL _swapping, _traffic, _areaScheduled;
    CLLocationCoordinate2D _streetPoint;
    MLNMapView *_map;
    MKLookAroundSceneRequest *_street;
    UIButton *_dimension, *_look;
    UIVisualEffectView *_worldTools;
    UILabel *_credit;
    BOOL _manualPan, _changingStyle;
    NSInteger _tileErrors;
    NSURLSessionDataTask *_tomCheck;
    NSInteger _requestNumber;
    UILongPressGestureRecognizer *_hold;
    YTLayer _layer;

    NSInteger _badgeGeneration;
    YTRouteSession *_trip;
    UIVisualEffectView *_panel, *_tools, *_badge;
    UIView *_handle, *_well;
    UITextField *_field;
    UIButton *_profile, *_mic, *_layers, *_location, *_accuracy;
    UIScrollView *_body;
    UIView *_items;
    UILabel *_turn, *_tripLine;
    YTSearch *_search;

    UILabel *_network;
    NSArray<MKMapItem *> *_results;
    NSString *_hint;
    MLNPointAnnotation *_pin, *_startPin;
    YTPath *_displayed;
    CADisplayLink *_link;
    double _height, _target, _speed, _begin, _time, _damping, _width, _available, _panelWidth;
    BOOL _dragging, _followFirst, _restoreTrip, _started, _detached, _bikeAreaSupported;
    NSInteger _slot;
    Page _page;
    YTVoiceInput *_voice;
}
- (void)ytDetach;
- (CLLocationCoordinate2D)ytMapCenter;
- (void)ytScheduleArea;
- (void)ytSelectEngine:(YTMode)mode;
- (void)ytSwitchEngineIfNeeded:(CLLocationCoordinate2D)point;
- (void)ytDisplayEngine:(BOOL)domestic;
- (void)ytStopTracking;
- (void)ytAttachGestures;
- (void)ytSyncLocal;
- (void)ytInstallDomestic;
- (void)ytShowCountry;
- (void)ytSetLocalLayer:(YTLayer)layer;
- (void)ytRestoreBase;
- (void)ytUseSystemPhoto:(YTLayer)layer;
- (void)ytProbeStreet;
- (void)ytStreetOptions:(CLLocationCoordinate2D)point message:(NSString *)reason;
- (BOOL)ytBikeArea;
@end

@implementation YTMapViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    [self ytInstallDomestic];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_started || _detached)
        return;
    _started = YES;
    [self ytShowCountry];
    // Let the native map reach its first layout before attaching any accessory UI.
    [self performSelector:@selector(ytAttachControls) withObject:nil afterDelay:0];
}
- (void)ytAttachControls {
    if (_detached || _panel)
        return;
    _trip = [YTRouteSession shared];
    _trip.phone = self;
    [self ytAttachGestures];
    _badge = Glass(self.view, YES);
    Round(_badge, 21);
    _accuracy =
        Button(_badge.contentView, Box(0, 0, 100, 42), @"正在定位", nil, 0, self, @selector(ytAccuracy));
    _accuracy.tintColor = [UIColor labelColor];
    _accuracy.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    _tools = Glass(self.view, NO);
    Round(_tools, 25);
    _layers = Button(_tools.contentView, Box(0, 0, 48, 46), @"地图外观", @"map.fill", 18, self, NULL);
    [self ytInstallLayerMenu];
    [self ytWorldControls];
    _layers.tintColor = [UIColor labelColor];
    _location = Button(_tools.contentView, Box(0, 46, 48, 46), @"定位到我", @"location.fill", 19, self,
                       @selector(ytLocate));

    _panel = Glass(self.view, NO);
    UIView *content = _panel.contentView;
    _handle = [[UIView alloc] init];
    _handle.backgroundColor = [UIColor tertiaryLabelColor];
    Round(_handle, 2);
    [content addSubview:_handle];
    // An untitled control, not a text button. The grabber is the only visible mark.
    UIControl *grip = [[UIControl alloc] initWithFrame:CGRectZero];
    grip.isAccessibilityElement = YES;
    grip.accessibilityTraits = UIAccessibilityTraitButton;
    grip.accessibilityLabel = @"切换面板高度";
    [grip addTarget:self action:@selector(ytToggleSheet) forControlEvents:UIControlEventTouchUpInside];
    grip.tag = 700;
    [content addSubview:grip];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                          action:@selector(ytDrag:)];
    pan.delegate = self;
    [_panel addGestureRecognizer:pan];
    _well = [[UIView alloc] init];
    Round(_well, 21);
    _well.backgroundColor = [[UIColor secondarySystemGroupedBackgroundColor] colorWithAlphaComponent:.58];
    _well.layer.borderWidth = .5;
    _well.layer.borderColor = [UIColor separatorColor].CGColor;
    [content addSubview:_well];
    UIImageView *magnifier = [[UIImageView alloc] initWithImage:Symbol(@"magnifyingglass", 17)];
    magnifier.tintColor = [UIColor labelColor];
    magnifier.frame = Box(13, 11, 19, 19);
    [_well addSubview:magnifier];
    _field = [[UITextField alloc] init];
    _field.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    _field.delegate = self;
    _field.returnKeyType = UIReturnKeySearch;
    _field.accessibilityLabel = @"搜索地点或地址";
    _field.clearButtonMode = UITextFieldViewModeWhileEditing;
    [_field addTarget:self action:@selector(ytQueryChanged) forControlEvents:UIControlEventEditingChanged];
    [_well addSubview:_field];
    _mic = Button(_well, Box(0, 0, 42, 42), @"语音搜索", @"mic.fill", 16, self, @selector(ytDictate));
    _mic.tintColor = [UIColor labelColor];
    _profile = Button(content, Box(0, 0, 42, 42), @"个人资料", @"person.crop.circle.fill", 36, self,
                      @selector(ytSettings));
    _profile.backgroundColor = [UIColor tertiarySystemFillColor];
    _profile.tintColor = UIColor.secondaryLabelColor;
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(ytAccountRevoked:)
               name:ASAuthorizationAppleIDProviderCredentialRevokedNotification
             object:nil];
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"yt.restoreProfile"])
        [self performSelector:@selector(ytRestoreProfileBadge) withObject:nil afterDelay:1.0];
    Round(_profile, 21);
    _body = [[UIScrollView alloc] init];
    _body.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _body.showsVerticalScrollIndicator = NO;
    [_body.panGestureRecognizer requireGestureRecognizerToFail:pan];
    _items = [[UIView alloc] init];
    [_body addSubview:_items];
    [content addSubview:_body];
    [content bringSubviewToFront:grip];
    _height = _target = Fold;
    _restoreTrip = _trip.destination != nil;
    [self positionChanged];
    [self.view setNeedsLayout];
}
- (void)dealloc {
    [self ytStopLink];
}
- (void)ytDetach {
    _detached = YES;
    [NSNotificationCenter.defaultCenter removeObserver:self];
    ++_badgeGeneration;
    [self ytCancelWorld];
    [self ytCancelFeature];
    [self ytStopLink];
    [_localQuery cancel];
    _localQuery = nil;
    [_search cancel];
    [_voice stop];
    _china.delegate = nil;
    _map.delegate = nil;
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    if (_trip.phone == self)
        _trip.phone = nil;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    double w = self.view.bounds.size.width, h = self.view.bounds.size.height;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    _map.frame = self.view.bounds;
    _china.frame = self.view.bounds;

    if (!_body || w < 100 || h < 100)
        return;
    _badge.frame = Box(safe.left + 16, safe.top + 8, 102, 42);
    _network.frame = Box(safe.left + 15, safe.top + 56, MIN(275, w - safe.left - safe.right - 30), 34);
    double keyboard = self.view.keyboardLayoutGuide.layoutFrame.origin.y;
    if (_page != Find || keyboard <= 0 || keyboard > h - safe.bottom)
        keyboard = h - safe.bottom;
    _available = keyboard - safe.top - 8;
    if (_available < 121)
        _available = 121;
    _width = w;
    double panelWidth = YClamp(w - safe.left - safe.right - 16, 230, 420);
    BOOL resize = panelWidth != _panelWidth;
    _panelWidth = panelWidth;
    if (resize && (_page != Browse || _height > Fold || _items.subviews.count))
        [self ytRender];
    if (_restoreTrip && _trip.destination) {
        _restoreTrip = NO;
        [self journeyChanged];
    }
    if (!_dragging && !_link) {
        if (_page == Find)
            _height = _target = [self ytHigh];
        else
            _height = _target = YClamp(_target, Fold, [self ytHigh]);
    }
    [self ytLayoutSheet];
    if (!_dragging && !_link)
        [self ytMapInsets];
}
- (double)ytHigh {
    return YClamp(_available - 4, Fold, 645);
}
- (double)ytMedium {
    return YClamp(363, Fold, [self ytHigh]);
}
- (void)ytLayoutSheet {
    if (!_panelWidth)
        return;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    double t = YClamp((_height - Fold) / 125, 0, 1);
    double w = _panelWidth - ((_page == Detail || _page == Guide) ? 0 : 36 * (1 - t)),
           h = YClamp(_height, 52, _available + 8);
    double x = (_width - w) / 2;
    double bottom = self.view.bounds.size.height - safe.bottom - 6;
    if (_page == Find && self.view.keyboardLayoutGuide.layoutFrame.origin.y > 0)
        bottom = YClamp(self.view.keyboardLayoutGuide.layoutFrame.origin.y - 6, 0, bottom);
    BOOL side = _width > 650;
    if (side)
        x = safe.left + 10;
    _panel.frame = Box(x, bottom - h, w, h);
    Round(_panel, 30 + 6 * t);
    _handle.frame = Box((w - 48) / 2, 5, 48, 4);
    _handle.hidden = _page == Guide;
    UIView *grip = [_panel.contentView viewWithTag:700];
    grip.frame = Box((w - 108) / 2, 0, 108, _page == Detail ? 44 : 14);
    grip.hidden = _page == Guide;
    double inset = 14 + 3 * t;
    double profileSpace = _page == Find && _slot >= 4 ? 0 : 50;
    double wellW = MAX(0, w - inset * 2 - profileSpace);
    _well.frame = Box(inset, 12, wellW, 42);
    _field.frame = Box(39, 0, MAX(0, wellW - 81), 42);
    _mic.frame = Box(MAX(0, wellW - 42), 0, 42, 42);
    _profile.frame = Box(w - inset - 42, 12, 42, 42);
    NSString *placeholder = _slot     ? [NSString stringWithFormat:@"设置%@", SlotName(_slot)]
                            : t < .35 ? @"沿途地图"
                                      : @"搜索地点或地址";
    if (![_field.placeholder isEqualToString:placeholder])
        _field.placeholder = placeholder;
    BOOL normal = _page == Browse || _page == Find;
    _well.hidden = !normal;
    _profile.hidden = !normal || (_page == Find && _slot >= 4);
    double top = normal ? 64 : 14;
    _body.frame = Box(0, top, w, YClamp(h - top, 0, h));
    if (_page == Detail && h <= 140 && _body.contentOffset.y > 0)
        _body.contentOffset = CGPointZero;
    _body.alpha = normal ? YClamp((h - 65) / 52, 0, 1) : 1;
    double toolsY = (side ? bottom : bottom - h) - 105;
    _tools.hidden = !side && toolsY < safe.top + 12;
    _tools.frame = Box(_width - safe.right - 19 - 48, toolsY, 48, 92);
    _worldTools.frame = Box(_width - safe.right - 67, toolsY - 104, 48, 94);
    _worldTools.hidden = _tools.hidden || toolsY - 104 < safe.top + 46;
    _credit.frame = Box(safe.left + 9, side ? safe.top + 56 : MAX(safe.top + 58, bottom - h - 26),
                        MIN(268, _width - safe.left - safe.right - 89), 19);
    _credit.hidden =
        _china || (!side && bottom - h < safe.top + 87) || (side && !_network.hidden && _network);
}
- (void)ytMapInsets {
    // Keep the attribution and compass in the visible area without relaying out the map every frame.
    BOOL side = _width > 650;
    UIEdgeInsets insets =
        (UIEdgeInsets){8, side ? _panelWidth + 20 : 8,
                       side ? 8 : YClamp(_height + 10, 8, self.view.bounds.size.height * .55), 8};
    if (_china && !UIEdgeInsetsEqualToEdgeInsets(_china.layoutMargins, insets))
        _china.layoutMargins = insets;
    if (_map && !UIEdgeInsetsEqualToEdgeInsets(_map.contentInset, insets))
        _map.contentInset = insets;
}
- (void)ytStopLink {
    [_link invalidate];
    _link = nil;
    _time = 0;
}
- (void)ytSnap:(double)target velocity:(double)v {
    _target = YClamp(target, Fold, [self ytHigh]);
    if (_target > Fold && _page == Browse && !_items.subviews.count)
        [self ytRender];
    if (v != 0)
        _speed = v;
    _damping = YAbs(v) > 100 ? .82 : 1;
    if (UIAccessibilityIsReduceMotionEnabled() || YAbs(_height - _target) < .1) {
        [self ytStopLink];
        _height = _target;
        _speed = 0;
        [self ytLayoutSheet];
        [self ytMapInsets];
        return;
    }
    if (_link)
        return;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(ytTick:)];
    NSInteger fps = self.view.window.windowScene.screen.maximumFramesPerSecond;
    float peak = (float)YClamp(fps, 60, 120);
    _link.preferredFrameRateRange = (CAFrameRateRange){60, peak, peak};
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}
- (void)ytTick:(CADisplayLink *)link {
    double now = link.targetTimestamp;
    YSpring(&_height, &_speed, _target, _time ? now - _time : now - link.timestamp, _damping);
    _time = now;
    if (YAbs(_speed) < 1 && YAbs(_height - _target) < .2) {
        _height = _target;
        _speed = 0;
        [self ytStopLink];
        [self ytMapInsets];
    }
    [self ytLayoutSheet];
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (gesture.view != _panel || ![gesture isKindOfClass:UIPanGestureRecognizer.class])
        return YES;
    if (_page == Guide)
        return NO;
    CGPoint velocity = [(UIPanGestureRecognizer *)gesture velocityInView:_panel];
    if (YAbs(velocity.x) > YAbs(velocity.y))
        return NO;
    if ([gesture locationInView:_panel].y < 55)
        return YES;
    if (_body.contentOffset.y > 1)
        return NO;
    if (velocity.y < 0 && _height >= [self ytHigh] - 2)
        return NO;
    return YES;
}
- (void)ytDrag:(UIPanGestureRecognizer *)pan {
    if (_page == Guide)
        return;
    if (pan.state == UIGestureRecognizerStateBegan) {
        [self ytStopLink];
        if (_page == Browse && !_items.subviews.count)
            [self ytRender];
        _begin = _height;
        _dragging = YES;
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        double lo = _page == Detail ? 126 : Fold;
        _height = YResistance(_begin - [pan translationInView:self.view].y, lo, [self ytHigh]);
        [self ytLayoutSheet];
    } else if (pan.state == UIGestureRecognizerStateEnded ||
               pan.state == UIGestureRecognizerStateCancelled) {
        _dragging = NO;
        double v = YClamp(-[pan velocityInView:self.view].y, -2400, 2400);
        double dest = YSnap(_height, v, Fold, [self ytMedium], [self ytHigh]);
        if (_page == Find && dest < [self ytHigh]) {
            [self ytBrowse];
            dest = Fold;
        }
        if (_page == Detail && dest == Fold)
            dest = 126;
        [self ytSnap:dest velocity:v];
    }
}
- (void)ytToggleSheet {
    if (_page == Guide)
        return;
    if (_page == Find) {
        [self ytBrowse];
        return;
    }
    [self ytSnap:_target < 180 ? [self ytMedium] : (_page == Detail ? 126 : Fold) velocity:0];
}
- (void)ytFollow {
    if (!_trip.authorized)
        return;
    _manualPan = NO;
    _followFirst = NO;
    if (_trip.usable)
        [self ytSwitchEngineIfNeeded:_trip.fix.coordinate];
    if (_china) {
        _china.showsUserLocation = YES;
        [_china setUserTrackingMode:_trip.active ? MKUserTrackingModeFollowWithHeading
                                                 : MKUserTrackingModeFollow
                           animated:!UIAccessibilityIsReduceMotionEnabled()];
        return;
    }
    _map.showsUserLocation = YES;
    YTTrack(_map, _trip.active ? MLNUserTrackingModeFollowWithHeading : MLNUserTrackingModeFollow,
            !UIAccessibilityIsReduceMotionEnabled());
}
- (void)positionChanged {
    BOOL auth = _trip.authorized;
    if (_china && auth != _china.showsUserLocation)
        _china.showsUserLocation = auth;
    if (_map && auth != _map.showsUserLocation)
        _map.showsUserLocation = auth;
    if (auth && _followFirst && !_trip.destination)
        [self ytFollow];
    CLLocation *fix = _trip.fix;
    NSString *text = @"正在定位";
    if (!auth)
        text = !_trip.gps || _trip.gps.authorizationStatus == kCLAuthorizationStatusNotDetermined
                   ? @"开启定位"
                   : @"定位未开启";
    else if (_trip.gps.accuracyAuthorization == CLAccuracyAuthorizationReducedAccuracy)
        text = @"大致位置";
    else if (fix && YFresh(fix.horizontalAccuracy, -fix.timestamp.timeIntervalSinceNow))
        text = [NSString stringWithFormat:@"± %.0f 米", fix.horizontalAccuracy];
    [_accuracy setTitle:text forState:UIControlStateNormal];
    _accuracy.accessibilityLabel = [@"定位精度 " stringByAppendingString:text];
    if (_page == Detail && _trip.mode == YTElectricMode && [self ytBikeArea] != _bikeAreaSupported)
        [self ytRender];
    if (_page == Detail && !_trip.route && _trip.waiting && !_trip.usable) {
        UILabel *waiting = (UILabel *)[_body viewWithTag:701];
        waiting.text = !auth ? @"选择出发地以获取路线"
                       : _trip.gps.accuracyAuthorization == CLAccuracyAuthorizationReducedAccuracy
                           ? @"请轻点左上角开启精确位置"
                           : @"正在等待更准确的定位…";
    }
    if (_page == Guide) {
        _turn.text = !_trip.usable       ? @"正在获取精确位置…"
                     : _trip.pending ? @"正在重新规划…"
                     : _trip.misses >= 3 ? @"暂时偏离路线"
                     : _trip.instruction ?: @"正在确认路线…";
        _tripLine.text = _trip.usable && _trip.misses < 3
                             ? [NSString
                                   stringWithFormat:@"%@ 后 · 剩余 %@ · %@", Distance(_trip.untilTurn),
                                                    Distance(_trip.remaining), YTTravelTime(_trip.eta)]
                             : (_trip.usable && !_trip.pending && _trip.status.length ? _trip.status
                                                                                      : @"请留意道路标志");
    }
}
- (void)ytLocate {
    if (!_trip.authorized || _trip.gps.accuracyAuthorization != CLAccuracyAuthorizationFullAccuracy) {
        [self ytAccuracy];
        return;
    }
    if (_page == Find)
        [self ytBrowse];
    [_trip request];
    if (_page == Browse)
        [self ytSnap:Fold velocity:0];
    if (_china && _china.userTrackingMode == MKUserTrackingModeFollow)
        [_china setUserTrackingMode:MKUserTrackingModeFollowWithHeading animated:YES];
    else if (_map && _map.userTrackingMode == MLNUserTrackingModeFollow)
        YTTrack(_map, MLNUserTrackingModeFollowWithHeading, YES);
    else
        [self ytFollow];
}
- (void)alert:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"沿途"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    if (!self.presentedViewController)
        [self presentViewController:alert animated:YES completion:nil];
}
- (void)ytAccuracy {
    if (!_trip.gps || _trip.gps.authorizationStatus == kCLAuthorizationStatusNotDetermined) {
        _followFirst = YES;
        [_trip request];
        return;
    }
    if (_trip.authorized && _trip.gps.accuracyAuthorization == CLAccuracyAuthorizationReducedAccuracy) {
        __weak YTMapViewController *owner = self;
        [_trip.gps
            requestTemporaryFullAccuracyAuthorizationWithPurposeKey:@"Route"
                                                         completion:^(NSError *error) {
                                                             dispatch_async(dispatch_get_main_queue(), ^{
                                                                 YTMapViewController *vc = owner;
                                                                 if (!vc || vc->_detached)
                                                                     return;
                                                                 if (vc->_trip.gps.accuracyAuthorization ==
                                                                     CLAccuracyAuthorizationFullAccuracy)
                                                                     [vc ytFollow];
                                                                 else
                                                                     [vc ytOpenSettings];
                                                             });
                                                         }];
        return;
    }
    if (!_trip.authorized) {
        [self ytOpenSettings];
        return;
    }
    [_trip request];
    [self ytFollow];
    [self
        alert:@"左上角数值为系统估算的水平定位误差。室内或高楼间信号可能不稳定，请在开阔处等待定位更新。"];
}
#import "Layers.m"
#import "Hybrid.m"
- (void)ytOpenSettings {
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString]
                                     options:@{}
                           completionHandler:nil];
}
- (void)ytSetProfileName:(NSString *)name {
    _profile.accessibilityLabel = name.length ? name : @"个人资料";
    _profile.tintColor = name.length ? UIColor.systemBlueColor : UIColor.secondaryLabelColor;
    UIImage *symbol = name.length ? Symbol(@"person.crop.circle.badge.checkmark", 34) : nil;
    [_profile setImage:symbol ?: Symbol(@"person.crop.circle.fill", 36) forState:UIControlStateNormal];
}
- (void)ytAccountRevoked:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        ++self->_badgeGeneration;
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"yt.restoreProfile"];
        YTWriteAccount(nil);
        [self ytSetProfileName:nil];
    });
}
- (void)ytRestoreProfileBadge {
    if (_detached || self.presentedViewController)
        return;
    NSDictionary *saved = YTReadAccount();
    if (!saved)
        return;
    NSInteger generation = ++_badgeGeneration;
    __weak YTMapViewController *owner = self;
    [[[ASAuthorizationAppleIDProvider alloc] init]
        getCredentialStateForUserID:saved[@"user"]
                         completion:^(ASAuthorizationAppleIDProviderCredentialState state, NSError *error) {
                             dispatch_async(dispatch_get_main_queue(), ^{
                                 YTMapViewController *vc = owner;
                                 if (!vc || vc->_badgeGeneration != generation || error)
                                     return;
                                 if (state == ASAuthorizationAppleIDProviderCredentialAuthorized)
                                     [vc ytSetProfileName:saved[@"name"]];
                                 else
                                     [vc ytAccountRevoked:nil];
                             });
                         }];
}
- (void)ytSettings {
    if (self.presentedViewController)
        return;
    [_voice stop];
    [_field resignFirstResponder];
    YTAccountSheet *profile = [[YTAccountSheet alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak YTMapViewController *owner = self;
    ++_badgeGeneration;
    profile.change = ^(NSString *name) {
        [owner ytSetProfileName:name];
    };
    profile.action = ^(NSInteger index) {
        YTMapViewController *vc = owner;
        if (!vc)
            return;
        if (index == 3) {
            Save(@"history", @[]);
            if (vc->_page == Find)
                [vc ytQueryChanged];
            else
                [vc ytRender];
        } else if (index == 2)
            [vc ytOpenSettings];
        else
            [vc ytBeginSearchForSlot:index + 1];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:profile];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.sheetPresentationController.prefersGrabberVisible = YES;
    [self presentViewController:nav animated:YES completion:nil];
}
- (void)ytCancelFeature {
    [_feature cancel];
    _feature = nil;
    [self ytStopStreet];
}
- (void)ytBrowse {
    [self ytCancelFeature];
    [_voice stop];
    [_field resignFirstResponder];
    _field.text = @"";
    [_localQuery cancel];
    _localQuery = nil;
    [_search cancel];
    _search = nil;
    BOOL resume = _slot >= 4 && _trip.destination;
    _slot = 0;
    _results = nil;
    _scope = 0;
    _page = Browse;
    if (resume) {
        [self journeyChanged];
        return;
    }
    [self ytRender];
    [self ytSnap:Fold velocity:0];
}
- (void)ytBeginSearchForSlot:(NSInteger)slot {
    _slot = slot;
    _page = Find;
    _field.text = @"";
    [self ytQueryChanged];
    [_field becomeFirstResponder];
    [self ytSnap:[self ytHigh] velocity:0];
}
- (void)textFieldDidBeginEditing:(UITextField *)field {
    if (_page != Find) {
        _page = Find;
        [self ytQueryChanged];
    }
    [self ytSnap:[self ytHigh] velocity:0];
}
- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [_field resignFirstResponder];
    [self ytSearchNow];
    return YES;
}
- (void)ytDictate {
    if (!_voice)
        _voice = [[YTVoiceInput alloc] init];
    if (_voice.listening) {
        [_voice stop];
        return;
    }
    if (_page != Find)
        [self ytBeginSearchForSlot:0];
    [_field resignFirstResponder];
    __weak YTMapViewController *owner = self;
    [_voice listen:^(NSString *result, NSString *problem) {
        YTMapViewController *p = owner;
        if (!p || p->_page != Find)
            return;
        p->_mic.tintColor = p->_voice.listening ? [UIColor systemRedColor] : [UIColor labelColor];
        if (result.length) {
            p->_field.text = result;
            [p ytQueryChanged];
        }
        if (problem)
            [p alert:problem];
    }];
}
- (BOOL)ytLocalSearchEnabled {
    if (_scope == 2)
        return YES;
    if (_scope == 3)
        return NO;
    return _china != nil;
}
- (void)ytAmapSearch {
    NSString *query =
        [_field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!query.length || _detached)
        return;
    NSURLComponents *link = [NSURLComponents componentsWithString:@"https://uri.amap.com/search"];
    link.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"keyword" value:query],
        [NSURLQueryItem queryItemWithName:@"src" value:@"Yantu"],
        [NSURLQueryItem queryItemWithName:@"callnative" value:@"1"]
    ];
    __weak YTMapViewController *owner = self;
    [UIApplication.sharedApplication openURL:link.URL
                                     options:@{}
                           completionHandler:^(BOOL opened) {
                               if (!opened)
                                   [owner ytNotice:@"无法打开高德地图" transient:YES];
                           }];
}
- (void)ytQueryChanged {
    [self ytCancelFeature];
    [_localQuery cancel];
    _localQuery = nil;
    [_search cancel];
    _search = nil;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ytSearchNow) object:nil];
    _hint = _field.text.length
                ? ([self ytLocalSearchEnabled] ? @"搜索小区、门牌或地点" : @"通过 Nominatim 搜索")
                : @"输入小区、地名或街道";
    _results = _field.text.length ? [NSArray array] : Stored(@"history");
    [self ytRender];
}
- (void)ytSearchNow {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ytSearchNow) object:nil];
    if (_page != Find || !_field.text.length)
        return;
    [_localQuery cancel];
    _localQuery = nil;
    [_search cancel];
    _search = nil;
    _hint = @"正在搜索…";
    if ([self ytLocalSearchEnabled]) {
        MKLocalSearchRequest *query = [[MKLocalSearchRequest alloc] init];
        query.naturalLanguageQuery = _field.text;
        BOOL inView = _scope == 1 && _china;
        BOOL biasCity = _scope == 0 && _china && _china.region.span.latitudeDelta < 4;
        query.region = inView || biasCity ? _china.region : YTChinaRegion();
        query.regionPriority =
            inView ? MKLocalSearchRegionPriorityRequired : MKLocalSearchRegionPriorityDefault;
        query.resultTypes = MKLocalSearchResultTypeAddress | MKLocalSearchResultTypePointOfInterest |
                            MKLocalSearchResultTypePhysicalFeature;
        _localQuery = [[MKLocalSearch alloc] initWithRequest:query];
        [self ytRender];
        __weak MKLocalSearch *current = _localQuery;
        __weak YTMapViewController *owner = self;
        [_localQuery startWithCompletionHandler:^(MKLocalSearchResponse *response, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                YTMapViewController *vc = owner;
                if (!vc || !current || vc->_detached || vc->_localQuery != current || vc->_page != Find)
                    return;
                vc->_localQuery = nil;
                NSMutableArray *valid = [NSMutableArray array];
                for (MKMapItem *place in response.mapItems)
                    if (YTValidPlace(place))
                        [valid addObject:place];
                vc->_results = valid;
                vc->_hint = error && error.code != MKErrorPlacemarkNotFound
                                ? @"搜索暂不可用，请检查网络"
                                : (inView ? @"此区域没有结果，试试全国搜索" : @"试试加上城市名，或切换到全球");
                [vc ytRender];
            });
        }];
        return;
    }
    _search = [[YTSearch alloc] init];
    [self ytRender];
    __weak YTSearch *current = _search;
    __weak YTMapViewController *owner = self;
    [_search search:_field.text
                map:_map
              local:_scope == 1
               done:^(NSArray *places, NSString *problem) {
                   YTMapViewController *vc = owner;
                   if (!vc || !current || current != vc->_search || vc->_page != Find)
                       return;
                   vc->_search = nil;
                   vc->_results = places;
                   vc->_hint = problem ?: @"没有找到地点，可加上城市名再搜索";
                   [vc ytRender];
               }];
}
- (void)ytChoose:(MKMapItem *)item {
    if (!YTValidPlace(item) || _trip.active)
        return;
    _manualPan = NO;
    NSInteger slot = _slot;
    _slot = 0;
    if (slot >= 4 && _trip.destination) {
        [self ytCancelFeature];
        [_voice stop];
        [_field resignFirstResponder];
        _field.text = @"";
        [_localQuery cancel];
        _localQuery = nil;
        [_search cancel];
        _search = nil;
        _results = nil;
        _scope = 0;
        _page = Detail;
        if (slot == 5) {
            SaveFirst(@"history", item);
            [_trip preview:item mode:_trip.mode];
        } else {
            _trip.origin = item;
            [_trip preview:_trip.destination mode:_trip.mode];
        }
        return;
    }
    [self ytBrowse];
    if (slot && slot < 4) {
        if (slot == 3)
            SaveFirst(@"saved", item);
        else
            Save(KeyFor(slot), @[ item ]);
        [self ytRender];
        [self ytSnap:[self ytMedium] velocity:0];
        return;
    }
    _trip.origin = nil;
    SaveFirst(@"history", item);
    [_trip preview:item mode:MKDirectionsTransportTypeAutomobile];
}
- (void)ytShortcut:(UIButton *)sender {
    NSInteger slot = sender.tag;
    MKMapItem *item = slot == 3 ? nil : Stored(KeyFor(slot)).firstObject;
    if (item)
        [self ytChoose:item];
    else
        [self ytBeginSearchForSlot:slot];
}
- (void)ytPick:(UIButton *)sender {
    if (sender.tag >= 0 && (NSUInteger)sender.tag < _results.count)
        [self ytChoose:_results[sender.tag]];
}
- (void)ytDrop:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || _trip.active)
        return;
    CLLocationCoordinate2D c =
        _china ? [_china convertPoint:[g locationInView:_china] toCoordinateFromView:_china]
               : [_map convertPoint:[g locationInView:_map] toCoordinateFromView:_map];
    if (!isfinite(c.latitude) || !isfinite(c.longitude))
        return;
    while (c.longitude > 180.)
        c.longitude -= 360.;
    while (c.longitude < -180.)
        c.longitude += 360.;
    if (!CLLocationCoordinate2DIsValid(c))
        return;
    MKMapItem *place = [[MKMapItem alloc] initWithLocation:[[CLLocation alloc] initWithLatitude:c.latitude
                                                                                      longitude:c.longitude]
                                                   address:nil];
    place.name = @"标记的位置";
    [self ytChoose:place];
}
- (void)ytRender {
    if (_panelWidth < 10)
        return;
    RemoveAll(_items);
    _body.contentOffset = (CGPoint){0, 0};
    double w = _panelWidth;
    if (_page == Browse) {
        Label(_items, Box(20, 7, w - 40, 32), @"地点", 19, YES);
        for (NSInteger i = 1; i <= 3; i++) {
            double x = 17 + (i - 1) * (w - 34) / 3;
            double width = YClamp((w - 34) / 3, 60, 95);
            MKMapItem *place = Stored(KeyFor(i)).firstObject;
            NSString *text = i == 3 ? @"加入" : SlotName(i);
            NSString *icon = i == 1 ? @"house.fill" : i == 2 ? @"briefcase.fill" : @"plus";
            UIButton *b = Button(_items, Box(x + (width - 68) / 2, 46, 68, 68), text, icon, 31, self,
                                 @selector(ytShortcut:));
            b.tag = i;
            Round(b, 34);
            b.backgroundColor = [[UIColor systemBlueColor] colorWithAlphaComponent:.105];
            UILabel *title = Label(_items, Box(x, 116, width, 23), text, 15, YES);
            title.textAlignment = NSTextAlignmentCenter;
            if (i != 3) {
                UILabel *hint = Label(_items, Box(x, 139, width, 19), place.name ?: @"添加", 13, NO);
                hint.textColor = [UIColor systemBlueColor];
                hint.textAlignment = NSTextAlignmentCenter;
            }
        }
        double y = 176;
        NSMutableArray *all = [NSMutableArray array];
        for (NSString *key in @[ @"history", @"saved" ]) {
            NSArray *items = Stored(key);
            if (!items.count && [key isEqualToString:@"saved"])
                continue;
            Label(_items, Box(20, y, w - 40, 29), [key isEqualToString:@"saved"] ? @"收藏" : @"搜索记录",
                  19, YES);
            y += 34;
            if (!items.count) {
                Label(_items, Box(22, y, w - 44, 36), @"搜索或长按地图来选择目的地", 15, NO);
                y += 47;
                continue;
            }
            UIScrollView *row = [[UIScrollView alloc] initWithFrame:Box(0, y, w, 68)];
            row.showsHorizontalScrollIndicator = NO;
            [_items addSubview:row];
            double cardWidth = YClamp(w - 56, 201, 318), x = 16;
            for (MKMapItem *item in items) {
                UIButton *card =
                    Button(row, Box(x, 0, cardWidth, 66), item.name, nil, 0, self, @selector(ytPick:));
                [card setTitle:nil forState:0];
                card.tag = all.count;
                [all addObject:item];
                card.backgroundColor = [UIColor tertiarySystemFillColor];
                Round(card, 21);
                UIImageView *dot = [[UIImageView alloc] initWithImage:Symbol(@"mappin.circle.fill", 29)];
                dot.tintColor = [UIColor systemBlueColor];
                dot.frame = Box(12, 17, 32, 32);
                [card addSubview:dot];
                Label(card, Box(53, 7, cardWidth - 66, 27), item.name, 17, YES);
                Label(card, Box(53, 34, cardWidth - 66, 23), Address(item), 14, NO);
                x += cardWidth + 10;
            }
            row.contentSize = (CGSize){x + 6, 68};
            y += 83;
        }
        _results = all;
        _body.contentSize = (CGSize){w, y + 10};
    } else if (_page == Find) {
        Label(_items, Box(22, 6, w - 106, 35),
              _slot                ? [NSString stringWithFormat:@"设置%@", SlotName(_slot)]
              : _field.text.length ? @"搜索结果"
                                   : @"最近搜索",
              18, YES);
        Button(_items, Box(w - 74, 1, 62, 44), @"取消", nil, 0, self, @selector(ytBrowse));
        UISegmentedControl *scope =
            [[UISegmentedControl alloc] initWithItems:@[ @"自动", @"当前地图", @"全国", @"全球" ]];
        scope.frame = Box(17, 48, w - 34, 34);
        scope.selectedSegmentIndex = _scope;
        [scope addTarget:self action:@selector(ytScope:) forControlEvents:UIControlEventValueChanged];
        [_items addSubview:scope];
        double y = 90;
        if (!_results.count) {
            BOOL canSearch = _field.text.length && !_search && !_localQuery;
            Label(_items, Box(22, y, w - (canSearch ? 108 : 44), 46), _hint, 15, NO);
            if (canSearch)
                Button(_items, Box(w - 83, y, 66, 46), @"搜索", nil, 0, self, @selector(ytSearchNow));
        }
        NSInteger index = 0;
        for (MKMapItem *item in _results) {
            UIButton *row =
                Button(_items, Box(14, y, w - 28, 61), item.name, nil, 0, self, @selector(ytPick:));
            [row setTitle:nil forState:0];
            row.tag = index++;
            Label(row, Box(9, 2, w - 55, 27), item.name, 17, YES);
            Label(row, Box(9, 29, w - 55, 24), Address(item), 14, NO);
            y += 61;
        }
        if (_field.text.length && [self ytLocalSearchEnabled] && !_localQuery) {
            if (!_results.count)
                y += 46;
            Button(_items, Box(16, y, w - 32, 46), @"在高德地图中搜索 ↗", nil, 0, self,
                   @selector(ytAmapSearch));
            y += 46;
        }
        _body.contentSize = (CGSize){w, y + 60};
    } else if (_page == Detail)
        [self ytDetail:w];
    else {
        _turn = Label(_items, Box(21, 3, w - 84, 44), @"", 19, YES);
        _turn.numberOfLines = 2;
        _tripLine = Label(_items, Box(21, 49, w - 42, 26), @"", 15, NO);
        Button(_items, Box(w - 59, 5, 44, 44), @"语音播报",
               _trip.muted ? @"speaker.slash.fill" : @"speaker.wave.2.fill", 19, self, @selector(ytSound));
        UIButton *end =
            Button(_items, Box(17, 84, w - 34, 46), @"结束导航", nil, 0, self, @selector(ytCloseRoute));
        end.tintColor = [UIColor whiteColor];
        end.backgroundColor = [UIColor systemRedColor];
        Round(end, 23);
        _body.contentSize = (CGSize){w, 140};
        [self positionChanged];
    }
    _items.frame = Box(0, 0, w, _body.contentSize.height);
}
- (void)ytScope:(UISegmentedControl *)sender {
    _scope = sender.selectedSegmentIndex;
    [self ytQueryChanged];
}
#import "RoutePanel.m"
- (void)ytCloseRoute {
    [_trip clear];
}
- (void)ytOrigin {
    [self ytBeginSearchForSlot:4];
}
- (void)ytGo {
    _manualPan = NO;
    if (_trip.origin)
        [self ytUseMyLocation];
    else
        [_trip start];
}
- (void)ytAlternate:(UIButton *)button {
    if (button.tag >= 0 && (NSUInteger)button.tag < _trip.routes.count) {
        _manualPan = NO;
        _body.contentOffset = CGPointZero;
        [_trip select:_trip.routes[button.tag]];
    }
}
- (void)ytTryRemote {
    if (!_trip.usable) {
        [self ytAccuracy];
        [self ytNotice:@"请在定位更新后重新点仍要规划" transient:YES];
    } else
        [_trip requestRemoteRoute];
}
- (void)ytRetry {
    if (!_trip.origin && !_trip.usable)
        [self ytAccuracy];
    else
        [_trip preview:_trip.destination mode:_trip.mode];
}
- (void)ytMode:(UISegmentedControl *)control {
    NSInteger i = control.selectedSegmentIndex;
    if (i == 4) {
        _body.contentOffset = CGPointZero;
        [_trip preview:_trip.destination mode:YTElectricMode];
        return;
    }
    if (i == 2) {
        [self ytOpenMode:MKLaunchOptionsDirectionsModeTransit];
        control.selectedSegmentIndex = [self ytModeIndex];
    } else
        [_trip preview:_trip.destination
                  mode:i == 0   ? MKDirectionsTransportTypeAutomobile
                       : i == 1 ? MKDirectionsTransportTypeWalking
                                : MKDirectionsTransportTypeCycling];
}
- (void)ytOpenMaps {
    NSString *mode = _trip.mode == MKDirectionsTransportTypeAutomobile ? MKLaunchOptionsDirectionsModeDriving
                     : _trip.mode == MKDirectionsTransportTypeWalking  ? MKLaunchOptionsDirectionsModeWalking
                                                                       : MKLaunchOptionsDirectionsModeCycling;
    [self ytOpenMode:mode];
}
- (void)ytOpenMode:(NSString *)mode {
    if (!_trip.destination)
        return;
    NSDictionary *options = @{MKLaunchOptionsDirectionsModeKey : mode};
    if (_trip.origin)
        [MKMapItem openMapsWithItems:@[ _trip.origin, _trip.destination ] launchOptions:options];
    else
        [_trip.destination openInMapsWithLaunchOptions:options];
}
- (void)ytShare {
    if (!_trip.destination || _detached || self.presentedViewController)
        return;
    CLLocationCoordinate2D d = _trip.destination.location.coordinate;
    if (!CLLocationCoordinate2DIsValid(d))
        return;
    NSString *start = @"";
    if (_trip.origin) {
        CLLocationCoordinate2D c = _trip.origin.location.coordinate;
        if (CLLocationCoordinate2DIsValid(c))
            start = [NSString stringWithFormat:@"saddr=%.7f,%.7f&", c.latitude, c.longitude];
    }
    NSURL *link =
        _trip.mode == YTElectricMode
            ? [NSURL URLWithString:[NSString stringWithFormat:@"https://maps.apple.com/?ll=%.7f,%.7f",
                                                              d.latitude, d.longitude]]
            : [NSURL
                  URLWithString:[NSString
                                    stringWithFormat:@"https://maps.apple.com/?%@daddr=%.7f,%.7f&dirflg=%@",
                                                     start, d.latitude, d.longitude,
                                                     _trip.mode == MKDirectionsTransportTypeAutomobile ? @"d"
                                                     : _trip.mode == MKDirectionsTransportTypeWalking  ? @"w"
                                                                                                       : @"b"]];
    if (!link)
        return;
    UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:@[ link ]
                                                                        applicationActivities:nil];
    sheet.popoverPresentationController.sourceView = _panel;
    sheet.popoverPresentationController.sourceRect = _panel.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}
- (void)ytSound {
    _trip.muted = !_trip.muted;
    [[NSUserDefaults standardUserDefaults] setBool:_trip.muted forKey:@"quiet"];
    if (_trip.muted)
        [_trip.speech stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    [self ytRender];
}
- (void)journeyChanged {
    if (_page == Find && _slot >= 4 && _trip.destination && !_trip.active)
        return;
    if (!_panelWidth) {
        _restoreTrip = (_trip.destination != nil);
        [self.view setNeedsLayout];
        return;
    }
    BOOL keepView = _manualPan && _page == Detail && _trip.destination && !_trip.active;
    if (_trip.route.fromSystem && _map &&
        (!keepView || YTMainland(_map.centerCoordinate.latitude, _map.centerCoordinate.longitude))) {
        [self ytDisplayEngine:YES];
        [self ytNotice:@"已对齐系统路线与底图" transient:YES];
    } else if (!keepView && _trip.destination && !_trip.active)
        [self ytSwitchEngineIfNeeded:_trip.destination.location.coordinate];
    [self ytSyncLocal];
    BOOL changed = _displayed != _trip.route;
    if (changed && _displayed && !_displayed.fromSystem)
        [_map removeAnnotation:_displayed.line];
    if (changed && _trip.route && !_trip.route.fromSystem)
        [_map addAnnotation:_trip.route.line];
    _displayed = _trip.route;
    if (_startPin) {
        [_map removeAnnotation:_startPin];
        _startPin = nil;
    }
    if (!_trip.destination) {
        if (_pin)
            [_map removeAnnotation:_pin];
        _pin = nil;
        if (_page == Guide || _page == Detail) {
            [self ytBrowse];
            [self ytStopTracking];
            [self ytSwitchEngineIfNeeded:[self ytMapCenter]];
        }
        return;
    }
    if (_pin)
        [_map removeAnnotation:_pin];
    _pin = [[MLNPointAnnotation alloc] init];
    _pin.coordinate = _trip.destination.location.coordinate;
    _pin.title = _trip.destination.name;
    [_map addAnnotation:_pin];
    if (_trip.origin) {
        _startPin = [[MLNPointAnnotation alloc] init];
        _startPin.coordinate = _trip.origin.location.coordinate;
        _startPin.title = _trip.origin.name ?: @"出发地";
        [_map addAnnotation:_startPin];
    }
    [_field resignFirstResponder];
    [_voice stop];
    [_localQuery cancel];
    _localQuery = nil;
    [_search cancel];
    _search = nil;
    _page = _trip.active ? Guide : Detail;
    [self ytRender];
    double height = _trip.active                   ? 158
                    : _trip.mode == YTElectricMode ? 446
                    : _trip.waiting                ? 288
                    : _trip.pending                ? 339
                    : _trip.routes.count > 1       ? 409
                    : _trip.route                  ? 355
                                                   : 388;
    // A closing keyboard must not leave a newly opened route card at keyboard height.
    UIEdgeInsets safe = self.view.safeAreaInsets;
    _available = MAX(121, self.view.bounds.size.height - safe.top - safe.bottom - 8);
    [self ytSnap:height velocity:0];
    if (_trip.active) {
        if (!_manualPan)
            [self ytFollow];
        return;
    }
    [self positionChanged];
    if (keepView)
        return;
    [self ytStopTracking];
    if (_china) {
        if (_localRoute && !MKMapRectIsEmpty(_localRoute.boundingMapRect)) {
            double bottom =
                _width > 650 ? 40 : YClamp(height + 20, 100, self.view.bounds.size.height * .53);
            double left = _width > 650 ? _panelWidth + 30 : 36;
            [_china setVisibleMapRect:_localRoute.boundingMapRect
                          edgePadding:UIEdgeInsetsMake(85, left, bottom, 42)
                             animated:!UIAccessibilityIsReduceMotionEnabled()];
        } else if (_localStart && _localPin) {
            [_china showAnnotations:@[ _localStart, _localPin ]
                           animated:!UIAccessibilityIsReduceMotionEnabled()];
        } else if (_localPin) {
            [_china setRegion:MKCoordinateRegionMakeWithDistance(_localPin.coordinate, 1500, 1500)
                     animated:!UIAccessibilityIsReduceMotionEnabled()];
        }
        return;
    }
    if (_trip.route) {
        [_map setVisibleCoordinateBounds:_trip.route.line.overlayBounds
                             edgePadding:UIEdgeInsetsMake(60, 22, 36, 36)
                                animated:!UIAccessibilityIsReduceMotionEnabled()
                       completionHandler:nil];
    } else if (_startPin) {
        [_map showAnnotations:@[ _startPin, _pin ] animated:!UIAccessibilityIsReduceMotionEnabled()];
    } else {
        [_map setCenterCoordinate:_pin.coordinate
                        zoomLevel:15
                         animated:!UIAccessibilityIsReduceMotionEnabled()];
    }
}
- (UIColor *)mapView:(MLNMapView *)map strokeColorForShapeAnnotation:(MLNShape *)line {
    return UIColor.systemBlueColor;
}
- (CGFloat)mapView:(MLNMapView *)map lineWidthForPolylineAnnotation:(MLNPolyline *)line {
    return 7;
}
@end
