// iOS only connects this delegate when the signed application has the navigation entitlement.
@interface YantuCar : UIResponder <CPTemplateApplicationSceneDelegate, CPMapTemplateDelegate,
                                   MLNMapViewDelegate, YTRouteDisplay> {
    YTRouteSession *_state;
    CPInterfaceController *_controller;
    CPWindow *_window;
    MLNMapView *_map;
    CPMapTemplate *_template;
    CPTrip *_trip;
    CPNavigationSession *_session;
    CPManeuver *_turn;
    NSString *_current;
    YTPath *_drawn;
    MLNPointAnnotation *_pin;
    BOOL _ready;
}
@end

@implementation YantuCar
- (void)templateApplicationScene:(CPTemplateApplicationScene *)scene
    didConnectInterfaceController:(CPInterfaceController *)controller
                         toWindow:(CPWindow *)window {
    _state = [YTRouteSession shared];
    _state.car = self;
    _window = window;
    _controller = controller;
    UIViewController *vc = [[UIViewController alloc] init];
    _map = YTMap(window.bounds);
    _map.delegate = self;
    _map.showsUserLocation = _state.authorized;
    vc.view = _map;
    window.rootViewController = vc;
    _template = [[CPMapTemplate alloc] init];
    _template.mapDelegate = self;
    __weak YantuCar *owner = self;
    [controller setRootTemplate:_template
                       animated:NO
                     completion:^(BOOL success, NSError *problem) {
                         YantuCar *car = owner;
                         if (!car || !success || car->_controller != controller)
                             return;
                         car->_ready = YES;
                         [car journeyChanged];
                     }];
    if (_state.authorized)
        [_state request];
}
- (void)templateApplicationScene:(CPTemplateApplicationScene *)scene
    didDisconnectInterfaceController:(CPInterfaceController *)controller
                          fromWindow:(CPWindow *)window {
    _ready = NO;
    _state.car = nil;
    _map.delegate = nil;
    _template.mapDelegate = nil;
    [_session cancelTrip];
    _session = nil;
    _turn = nil;
    _current = nil;
    _drawn = nil;
    _pin = nil;
    window.rootViewController = nil;
    _map = nil;
    _controller = nil;
    _window = nil;
    _template = nil;
    _trip = nil;
}
- (CPTravelEstimates *)estimate:(double)m time:(double)t {
    if (!isfinite(m) || m < 0)
        m = 0;
    if (!isfinite(t) || t < 0)
        t = 0;
    NSMeasurement *d = [[NSMeasurement alloc] initWithDoubleValue:m unit:[NSUnitLength meters]];
    return [[CPTravelEstimates alloc] initWithDistanceRemaining:d timeRemaining:t];
}
- (CPBarButton *)placeButton:(NSString *)title key:(NSString *)key {
    __weak YTRouteSession *journey = _state;
    CPBarButton *button =
        [[CPBarButton alloc] initWithTitle:title
                                   handler:^(CPBarButton *sender) {
                                       MKMapItem *item = Stored(key).firstObject;
                                       if (item) {
                                           journey.origin = nil;
                                           [journey preview:item mode:MKDirectionsTransportTypeAutomobile];
                                       }
                                   }];
    button.enabled = Stored(key).count > 0 && _state.authorized && !_state.active;
    return button;
}
- (void)journeyChanged {
    if (!_ready)
        return;
    if (!_state.active && _session) {
        if (_state.arrived)
            [_session finishTrip];
        else
            [_session cancelTrip];
        _session = nil;
        _current = nil;
        _turn = nil;
    }
    if (_drawn && _drawn != _state.route) {
        [_map removeAnnotation:_drawn.line];
        _drawn = nil;
    }
    if (_pin) {
        [_map removeAnnotation:_pin];
        _pin = nil;
    }
    if (_state.origin || !_state.route || _state.mode != MKDirectionsTransportTypeAutomobile ||
        _state.arrived) {
        [_template hideTripPreviews];
        _trip = nil;
        _template.leadingNavigationBarButtons =
            @[ [self placeButton:@"家" key:@"home"], [self placeButton:@"公司" key:@"work"] ];
        _template.trailingNavigationBarButtons = @[ [self placeButton:@"上次目的地" key:@"history"] ];
        if (_state.authorized)
            YTTrack(_map, MLNUserTrackingModeFollow, NO);
        return;
    }
    _template.leadingNavigationBarButtons = [NSArray array];
    _template.trailingNavigationBarButtons = [NSArray array];
    if (!_drawn) {
        _drawn = _state.route;
        [_map addAnnotation:_drawn.line];
    }
    _pin = [[MLNPointAnnotation alloc] init];
    _pin.coordinate = _state.destination.location.coordinate;
    [_map addAnnotation:_pin];
    if (!_session) {
        CPRouteChoice *choice =
            [[CPRouteChoice alloc] initWithSummaryVariants:@[ YTTravelTime(_drawn.expectedTravelTime) ]
                             additionalInformationVariants:@[ _drawn.name ?: @"驾车" ]
                                  selectionSummaryVariants:@[ Distance(_drawn.distance) ]];
        if (!_trip || !_state.active)
            _trip = [[CPTrip alloc] initWithOrigin:[MKMapItem mapItemForCurrentLocation]
                                       destination:_state.destination
                                      routeChoices:@[ choice ]];
        if (_state.active) {
            [_template hideTripPreviews];
            _session = [_template startNavigationSessionForTrip:_trip];
        } else {
            YTTrack(_map, MLNUserTrackingModeNone, NO);
            [_map setVisibleCoordinateBounds:_drawn.line.overlayBounds
                                 edgePadding:UIEdgeInsetsMake(36, 120, 48, 40)
                                    animated:YES
                           completionHandler:nil];
            [_template showTripPreviews:@[ _trip ] textConfiguration:nil];
            [_template updateTravelEstimates:[self estimate:_drawn.distance time:_drawn.expectedTravelTime]
                                     forTrip:_trip];
            return;
        }
    }
    YTTrack(_map, MLNUserTrackingModeFollowWithHeading, YES);
    [self positionChanged];
}
- (void)positionChanged {
    if (!_ready)
        return;
    if (_map.showsUserLocation != _state.authorized) {
        _map.showsUserLocation = _state.authorized;
        if (!_state.active)
            [self journeyChanged];
    }
    if (!_session || !_state.active)
        return;
    if (!_state.usable || _state.misses >= 3) {
        _session.upcomingManeuvers = [NSArray array];
        _turn = nil;
        _current = nil;
        return;
    }
    NSString *text = _state.instruction;
    if (!text.length)
        return;
    double seconds =
        _state.remaining > 0 ? YClamp(_state.eta * _state.untilTurn / _state.remaining, 0, _state.eta) : 0;
    CPTravelEstimates *estimate = [self estimate:_state.untilTurn time:seconds];
    if (![_current isEqualToString:text]) {
        _current = text;
        _turn = [[CPManeuver alloc] init];
        _turn.instructionVariants = @[ text ];
        _turn.initialTravelEstimates = estimate;
        _session.upcomingManeuvers = @[ _turn ];
    }
    [_session updateTravelEstimates:estimate forManeuver:_turn];
    [_template updateTravelEstimates:[self estimate:_state.remaining time:_state.eta] forTrip:_trip];
}
- (void)mapTemplate:(CPMapTemplate *)mapTemplate
         startedTrip:(CPTrip *)trip
    usingRouteChoice:(CPRouteChoice *)choice {
    if (trip == _trip)
        [_state start];
}
- (void)mapTemplateDidCancelNavigation:(CPMapTemplate *)mapTemplate {
    _session = nil;
    _turn = nil;
    _current = nil;
    if (_state.mode == MKDirectionsTransportTypeAutomobile)
        [_state clear];
}
- (UIColor *)mapView:(MLNMapView *)map strokeColorForShapeAnnotation:(MLNShape *)line {
    return UIColor.systemBlueColor;
}
- (CGFloat)mapView:(MLNMapView *)map lineWidthForPolylineAnnotation:(MLNPolyline *)line {
    return 7;
}
@end
