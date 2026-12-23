// Phone engine handoff. Only the visible renderer owns gestures, attribution and GPS.
- (void)ytInstallDomestic {
    _china = [[MKMapView alloc] initWithFrame:self.view.bounds];
    _localDelegate = [[YTLocalDelegate alloc] init];
    _localDelegate.target = self;
    _china.delegate = _localDelegate;
    _china.showsCompass = YES;
    _china.showsScale = NO;
    _china.zoomEnabled = YES;
    _china.scrollEnabled = YES;
    _china.rotateEnabled = YES;
    _china.pitchEnabled = YES;
    _china.showsBuildings = YES;
    _china.selectableMapFeatures = MKMapFeatureOptionPointsOfInterest | MKMapFeatureOptionPhysicalFeatures |
                                   MKMapFeatureOptionTerritories;
    [self.view insertSubview:_china atIndex:0];
    [self ytSetLocalLayer:_localLayer];
}
- (void)ytSetLocalLayer:(YTLayer)layer {
    if (!_china)
        return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(ytImageryTimeout:)
                                               object:_china];
    _awaitingImagery = NO;
    _localLayer = layer;
    if (layer == YTSatellite) {
        _china.preferredConfiguration =
            [[MKImageryMapConfiguration alloc] initWithElevationStyle:MKMapElevationStyleFlat];
    } else if (layer == YTHybrid) {
        MKHybridMapConfiguration *style =
            [[MKHybridMapConfiguration alloc] initWithElevationStyle:MKMapElevationStyleFlat];
        style.showsTraffic = _traffic;
        _china.preferredConfiguration = style;
    } else {
        MKStandardMapConfiguration *style =
            [[MKStandardMapConfiguration alloc] initWithElevationStyle:MKMapElevationStyleFlat];
        style.showsTraffic = _traffic;
        style.pointOfInterestFilter = [MKPointOfInterestFilter filterIncludingAllCategories];
        _china.preferredConfiguration = style;
    }
    if (layer == YTHybrid || layer == YTSatellite) {
        _awaitingImagery = YES;
        [self performSelector:@selector(ytImageryTimeout:) withObject:_china afterDelay:10];
    }
    if (_layers)
        [self ytLayerButtons];
}
- (void)ytLocalRendered:(MKMapView *)map {
    if (!_awaitingImagery || map != _china || _detached)
        return;
    _awaitingImagery = NO;
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(ytImageryTimeout:)
                                               object:map];
}
- (void)ytImageryTimeout:(MKMapView *)map {
    if (_detached || !_awaitingImagery || map != _china)
        return;
    [self ytRestoreBase];
    [self ytNotice:@"卫星图加载超时，已恢复标准地图" transient:YES];
}
- (void)ytUseSystemPhoto:(YTLayer)layer {
    if (_china || _detached)
        return;
    _preSatelliteMode = _engine;
    _temporarySystem = YES;
    _engine = YTSystemOnly;
    _localLayer = layer;
    [self ytDisplayEngine:YES];
}
- (void)ytRestoreBase {
    if (_detached || !_china)
        return;
    [self ytSetLocalLayer:YTOSM];
    if (_temporarySystem) {
        _temporarySystem = NO;
        [self ytSelectEngine:_preSatelliteMode];
    }
}
- (void)ytLocalFailed:(MKMapView *)map {
    if (map != _china || _detached)
        return;
    if (_localLayer == YTSatellite || _localLayer == YTHybrid) {
        __weak YTMapViewController *owner = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            YTMapViewController *vc = owner;
            if (!vc || vc->_detached || vc->_china != map || vc->_localLayer < YTSatellite)
                return;
            [vc ytRestoreBase];
            [vc ytNotice:@"影像暂不可用，已恢复标准地图" transient:YES];
        });
    } else
        [self ytNotice:@"地图未载入，请检查网络或切换图源" transient:YES];
}
- (void)ytLocalChanged:(MKMapView *)map {
    if (_detached || map != _china)
        return;
    BOOL flat = map.camera.pitch <= 8;
    [_dimension setTitle:flat ? @"3D" : @"2D" forState:UIControlStateNormal];
    _dimension.accessibilityLabel = flat ? @"切换到立体地图" : @"切换到平面地图";
    [self ytScheduleArea];
}
- (void)ytShowCountry {
    if (_engine == YTWorldOnly || _temporarySystem) {
        _engine = YTAutomatic;
        _temporarySystem = NO;
        _localLayer = YTOSM;
        if (_china)
            [self ytSetLocalLayer:YTOSM];
    }
    _followFirst = NO;
    _manualPan = YES;
    [self ytStopTracking];
    [self ytSwitchEngineIfNeeded:YTChinaRegion().center];
    if (_china)
        [_china setRegion:YTChinaRegion() animated:NO];
    else
        YTOverview(_map, NO);
}
- (void)ytStopTracking {
    if (_china && _china.userTrackingMode != MKUserTrackingModeNone)
        [_china setUserTrackingMode:MKUserTrackingModeNone animated:NO];
    if (_map)
        YTTrack(_map, MLNUserTrackingModeNone, NO);
}
- (CLLocationCoordinate2D)ytMapCenter {
    return _china ? _china.centerCoordinate : _map.centerCoordinate;
}
- (void)ytScheduleArea {
    if (!_started || _detached || _swapping || _engine != YTAutomatic)
        return;
    // Repeated GPS camera callbacks must not keep postponing the decision indefinitely.
    if (_areaScheduled)
        return;
    _areaScheduled = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ytEvaluateArea) object:nil];
    [self performSelector:@selector(ytEvaluateArea) withObject:nil afterDelay:.42];
}
- (void)ytEvaluateArea {
    _areaScheduled = NO;
    if (_detached || _engine != YTAutomatic || _swapping || !_panel)
        return;
    UIView *view = _china ?: (UIView *)_map;
    for (UIGestureRecognizer *g in view.gestureRecognizers) {
        if (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged) {
            [self ytScheduleArea];
            return;
        }
    }
    CLLocationCoordinate2D target = [self ytMapCenter];
    if (!_manualPan && _trip.active && _trip.usable)
        target = _trip.fix.coordinate;
    else if (!_manualPan && _page == Detail && _trip.destination)
        target = _trip.destination.location.coordinate;
    [self ytSwitchEngineIfNeeded:target];
}
- (void)ytSelectEngine:(YTMode)mode {
    if (_temporarySystem) {
        _temporarySystem = NO;
        if (_china)
            [self ytSetLocalLayer:YTOSM];
    }
    if (mode == YTWorldOnly && _trip.route.fromSystem) {
        [self ytNotice:@"系统路线使用系统底图，关闭路线后可切换" transient:YES];
        return;
    }
    _engine = mode;
    [self ytCancelWorld];
    [self ytHideNotice];
    [self ytSwitchEngineIfNeeded:[self ytMapCenter]];
    [self ytLayerButtons];
}
- (void)ytSwitchEngineIfNeeded:(CLLocationCoordinate2D)point {
    if (_detached || _swapping || !CLLocationCoordinate2DIsValid(point))
        return;
    BOOL local = YTUseLocal(_engine, point.latitude, point.longitude);
    if (_trip.route.fromSystem && YTMainland(point.latitude, point.longitude))
        local = YES;
    if (local != (_china != nil))
        [self ytDisplayEngine:local];
}
- (void)ytDisplayEngine:(BOOL)domestic {
    if (_detached || _swapping || domestic == (_china != nil))
        return;
    if (_china)
        [NSObject cancelPreviousPerformRequestsWithTarget:self
                                                 selector:@selector(ytImageryTimeout:)
                                                   object:_china];
    _awaitingImagery = NO;
    _swapping = YES;
    _areaScheduled = NO;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ytEvaluateArea) object:nil];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ytMapTimedOut) object:nil];
    [self ytCancelWorld];
    [self ytCancelFeature];
    [self ytHideNotice];
    _changingStyle = NO;
    CLLocationCoordinate2D c = [self ytMapCenter];
    double distance = _china ? _china.camera.centerCoordinateDistance : _map.camera.viewingDistance;
    if (!isfinite(distance) || distance <= 0)
        distance = 3000;
    distance = YClamp(distance, 45, 25000000);
    double pitch = YClamp(_china ? _china.camera.pitch : _map.camera.pitch, 0, 55);
    double heading = _china ? _china.camera.heading : _map.direction;
    if (!isfinite(heading))
        heading = 0;
    BOOL tracking = _china ? _china.userTrackingMode != MKUserTrackingModeNone
                           : _map.userTrackingMode != MLNUserTrackingModeNone;
    BOOL orient = _china ? _china.userTrackingMode == MKUserTrackingModeFollowWithHeading
                         : _map.userTrackingMode == MLNUserTrackingModeFollowWithHeading;
    _map.delegate = nil;
    _china.delegate = nil;
    _china.showsUserLocation = NO;
    _map.showsUserLocation = NO;
    [_map removeFromSuperview];
    [_china removeFromSuperview];
    _china = nil;
    _localPin = nil;
    _localStart = nil;
    _localRoute = nil;
    _map = nil;
    _hold = nil;
    _mapPan = nil;
    _mapPinch = nil;
    if (domestic) {
        [self ytInstallDomestic];
        [self ytMapInsets];
        _china.camera = [MKMapCamera cameraLookingAtCenterCoordinate:c
                                                        fromDistance:distance
                                                               pitch:pitch
                                                             heading:heading];
        _china.showsUserLocation = _trip.authorized;
        [self ytSyncLocal];
    } else {
        _layer = YTOSM;
        _map = YTMap(self.view.bounds);
        _map.showsScale = NO;
        _map.delegate = self;
        _changingStyle = YES;
        [self performSelector:@selector(ytMapTimedOut) withObject:nil afterDelay:16];
        [self.view insertSubview:_map atIndex:0];
        [self ytMapInsets];
        [_map setCamera:[MLNMapCamera cameraLookingAtCenterCoordinate:c
                                                       acrossDistance:distance
                                                                pitch:pitch
                                                              heading:heading]
               animated:NO];
        _map.showsUserLocation = _trip.authorized;
        if (_displayed.line && !_displayed.fromSystem)
            [_map addAnnotation:_displayed.line];
        if (_pin)
            [_map addAnnotation:_pin];
        if (_startPin)
            [_map addAnnotation:_startPin];
    }
    [self ytAttachGestures];
    [self ytLayerButtons];
    [self.view setNeedsLayout];
    _swapping = NO;
    if (tracking && !_manualPan && _trip.authorized) {
        if (_china)
            [_china
                setUserTrackingMode:orient ? MKUserTrackingModeFollowWithHeading : MKUserTrackingModeFollow
                           animated:NO];
        else
            YTTrack(_map, orient ? MLNUserTrackingModeFollowWithHeading : MLNUserTrackingModeFollow, NO);
    }
    if (!domestic && _engine == YTAutomatic &&
        [NSUserDefaults.standardUserDefaults boolForKey:@"yt.world.tomtom"]) {
        NSString *key = YTKey();
        if (key.length)
            [self ytCheck:YTTomTom key:key save:NO keepLocal:YES];
    }
}
- (void)ytObservePan:(UIGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) {
        _manualPan = YES;
        _followFirst = NO;
        [self ytStopTracking];
        if (_street)
            [self ytStopStreet];
    }
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled)
        [self ytScheduleArea];
}
- (void)ytAttachGestures {
    if (_china) {
        _mapPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(ytObservePan:)];
        _mapPan.delegate = self;
        _mapPan.cancelsTouchesInView = NO;
        [_china addGestureRecognizer:_mapPan];
        _mapPinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(ytObservePan:)];
        _mapPinch.delegate = self;
        _mapPinch.cancelsTouchesInView = NO;
        [_china addGestureRecognizer:_mapPinch];
        _hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(ytDrop:)];
        [_china addGestureRecognizer:_hold];
        return;
    }
    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(ytSelectMapPoint:)];
    tap.cancelsTouchesInView = NO;
    tap.delegate = self;
    for (UIGestureRecognizer *g in _map.gestureRecognizers)
        if ([g isKindOfClass:UITapGestureRecognizer.class] &&
            [(UITapGestureRecognizer *)g numberOfTapsRequired] > 1)
            [tap requireGestureRecognizerToFail:g];
    [_map addGestureRecognizer:tap];
    _hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(ytDrop:)];
    [_map addGestureRecognizer:_hold];
}
- (void)ytSyncLocal {
    if (!_china)
        return;
    if (_localRoute != _trip.route.polyline) {
        if (_localRoute)
            [_china removeOverlay:_localRoute];
        _localRoute = _trip.route.polyline;
        if (_localRoute)
            [_china addOverlay:_localRoute];
    }
    if (_localPin)
        [_china removeAnnotation:_localPin];
    if (_localStart)
        [_china removeAnnotation:_localStart];
    _localPin = _trip.destination ? YTSystemPin(_trip.destination) : nil;
    _localStart = _trip.destination && _trip.origin ? YTSystemPin(_trip.origin) : nil;
    if (_localPin)
        [_china addAnnotation:_localPin];
    if (_localStart)
        [_china addAnnotation:_localStart];
}
- (void)ytLocalSelected:(MKMapView *)map annotation:(id<MKAnnotation>)annotation {
    if (map != _china || !_panel || _trip.active ||
        ![annotation isKindOfClass:MKMapFeatureAnnotation.class])
        return;
    [self ytCancelFeature];
    _feature = [[MKMapItemRequest alloc] initWithMapFeatureAnnotation:(MKMapFeatureAnnotation *)annotation];
    [map deselectAnnotation:annotation animated:NO];
    __weak MKMapItemRequest *request = _feature;
    __weak YTMapViewController *owner = self;
    [_feature getMapItemWithCompletionHandler:^(MKMapItem *place, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            YTMapViewController *vc = owner;
            if (!vc || !request || request != vc->_feature || vc->_detached)
                return;
            vc->_feature = nil;
            if (YTValidPlace(place))
                [vc ytChoose:place];
            else
                [vc alert:@"未获取到地点信息，可以长按地图标记位置。"];
        });
    }];
}
