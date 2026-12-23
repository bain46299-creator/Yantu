- (void)ytHideNotice {
    _network.hidden = YES;
}
- (void)ytNotice:(NSString *)text transient:(BOOL)transient {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ytHideNotice) object:nil];
    if (!text.length) {
        [self ytHideNotice];
        return;
    }
    if (!_network) {
        _network = Label(self.view, CGRectZero, @"", 13, YES);
        _network.backgroundColor = UIColor.secondarySystemBackgroundColor;
        _network.textAlignment = NSTextAlignmentCenter;
        Round(_network, 17);
    }
    _network.text = text;
    _network.hidden = NO;
    [self.view setNeedsLayout];
    if (transient)
        [self performSelector:@selector(ytHideNotice) withObject:nil afterDelay:4.5];
}
- (void)ytWorldControls {
    _worldTools = Glass(self.view, NO);
    Round(_worldTools, 24);
    _dimension =
        Button(_worldTools.contentView, Box(0, 0, 48, 47), @"3D", nil, 0, self, @selector(ytDimension));
    _dimension.tintColor = UIColor.labelColor;
    _look = Button(_worldTools.contentView, Box(0, 47, 48, 47), @"环视街景", @"binoculars.fill", 18, self,
                   @selector(ytStreet));
    _credit = Label(self.view, CGRectZero, @" © OpenStreetMap · OpenFreeMap · OpenMapTiles ", 10, YES);
    _credit.textAlignment = NSTextAlignmentCenter;
    _credit.backgroundColor = [UIColor.systemBackgroundColor colorWithAlphaComponent:.83];
    Round(_credit, 8);
    [self ytLayerButtons];
}
- (void)ytLayerButtons {
    YTLayer current = _china ? _localLayer : _layer;
    _credit.hidden = _china != nil;
    [_layers setImage:Symbol(current >= YTSatellite ? @"globe.asia.australia.fill" : @"map.fill", 19)
             forState:UIControlStateNormal];
    _layers.accessibilityValue =
        _china ? (current == YTSatellite ? @"系统卫星"
                  : current == YTHybrid  ? @"系统卫星与路名"
                                         : @"系统地图")
               : @[ @"OpenStreetMap", @"TomTom", @"TomTom 卫星", @"卫星与路名" ][_layer];
    _credit.text = _layer == YTOSM      ? @" © OpenStreetMap · OpenFreeMap · OpenMapTiles "
                   : _layer == YTHybrid ? @" © TomTom · OpenStreetMap · OpenFreeMap · OpenMapTiles "
                                        : @" © TomTom ";
}
#import "Street.m"
- (void)ytStopStreet {
    if (!_street)
        return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(ytStreetTimeout:)
                                               object:_street];
    MKLookAroundSceneRequest *old = _street;
    _street = nil;
    [old cancel];
    _look.enabled = YES;
    [self ytHideNotice];
}
- (void)ytStreetTimeout:(MKLookAroundSceneRequest *)request {
    if (!request || request != _street)
        return;
    [self ytStopStreet];
    [self ytStreetOptions:_streetPoint message:@"Apple 环视请求超时。"];
}
- (void)ytStreet {
    if (_street || self.presentedViewController)
        return;
    BOOL usePin = _trip.destination && _page == Detail && !_manualPan;
    CLLocationCoordinate2D target = usePin ? _trip.destination.location.coordinate : [self ytMapCenter];
    if (!CLLocationCoordinate2DIsValid(target))
        return;
    if ((_china ? _china.region.span.latitudeDelta > .25 : _map.zoomLevel < 11) && !usePin) {
        [self ytNotice:@"先放大到街道，或选择一个地点" transient:YES];
        return;
    }
    if (YTKorea(target.latitude, target.longitude)) {
        [self ytStreetOptions:target message:@"韩国可优先尝试 Kakao 路景，Apple 环视覆盖有限。"];
        return;
    }
    if (YTMainland(target.latitude, target.longitude)) {
        [self ytStreetOptions:target message:@"中国大陆暂无 Apple 环视，可在百度地图或高德地图查看此处。"];
        return;
    }
    [self ytRequestStreet:target];
}
- (void)ytRequestStreet:(CLLocationCoordinate2D)target {
    if (_street || _detached || !CLLocationCoordinate2DIsValid(target))
        return;
    _streetPoint = target;
    _streetAttempt = 0;
    _look.enabled = NO;
    [self ytNotice:@"正在查找环视街景…" transient:NO];
    [self ytProbeStreet];
}
- (void)ytProbeStreet {
    if (_street || _detached)
        return;
    CLLocationCoordinate2D target = _streetPoint, point;
    if (!YTStreetSample((int)_streetAttempt, target.latitude, target.longitude, &point.latitude,
                        &point.longitude)) {
        _look.enabled = YES;
        [self ytHideNotice];
        [self ytStreetOptions:target message:@"附近暂无 Apple 环视。"];
        return;
    }
    _street = [[MKLookAroundSceneRequest alloc] initWithCoordinate:point];
    if (!_street) {
        _look.enabled = YES;
        [self ytHideNotice];
        [self ytStreetOptions:target message:@"无法开始 Apple 环视。"];
        return;
    }
    [self performSelector:@selector(ytStreetTimeout:)
               withObject:_street
               afterDelay:_streetAttempt == 0 ? 5.0 : 1.4];
    __weak MKLookAroundSceneRequest *current = _street;
    __weak YTMapViewController *owner = self;
    [_street getSceneWithCompletionHandler:^(MKLookAroundScene *scene, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            YTMapViewController *vc = owner;
            if (!vc || vc->_detached || !current || vc->_street != current)
                return;
            [NSObject cancelPreviousPerformRequestsWithTarget:vc
                                                     selector:@selector(ytStreetTimeout:)
                                                       object:current];
            vc->_street = nil;
            BOOL missing = !error || ([error.domain isEqualToString:MKErrorDomain] &&
                                      error.code == MKErrorPlacemarkNotFound);
            if (!scene && missing && vc->_streetAttempt < 4) {
                ++vc->_streetAttempt;
                [vc ytNotice:@"正在查找附近道路…" transient:NO];
                [vc ytProbeStreet];
                return;
            }
            vc->_look.enabled = YES;
            [vc ytHideNotice];
            if (!scene) {
                [vc ytStreetOptions:target
                            message:missing ? @"附近暂无 Apple 环视。"
                                    : [error.domain isEqualToString:NSURLErrorDomain]
                                        ? @"Apple 环视网络请求失败。"
                                        : @"Apple 环视服务暂不可用。"];
                return;
            }
            if (vc.presentedViewController || !vc.view.window)
                return;
            MKLookAroundViewController *look = [[MKLookAroundViewController alloc] initWithScene:scene];
            look.navigationEnabled = YES;
            look.showsRoadLabels = YES;
            look.title = vc->_streetAttempt ? @"附近街景" : @"环视";
            look.navigationItem.rightBarButtonItem =
                [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                              target:vc
                                                              action:@selector(ytEndStreet)];
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:look];
            nav.modalPresentationStyle = UIModalPresentationFullScreen;
            [vc presentViewController:nav animated:YES completion:nil];
        });
    }];
}
- (void)ytEndStreet {
    [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)ytCancelWorld {
    [_tomCheck cancel];
    _tomCheck = nil;
    ++_requestNumber;
    [self ytStopStreet];
}
- (void)ytDimension {
    _manualPan = YES;
    _followFirst = NO;
    [self ytStopTracking];
    if (_china) {
        MKMapCamera *view = [_china.camera copy];
        if (view.pitch > 8)
            view.pitch = 0;
        else {
            if (_localLayer == YTSatellite)
                [self ytSetLocalLayer:YTOSM];
            view.centerCoordinateDistance = MIN(1700, view.centerCoordinateDistance);
            view.pitch = 55;
        }
        [_china setCamera:view animated:!UIAccessibilityIsReduceMotionEnabled()];
        return;
    }
    MLNMapCamera *camera = [_map.camera copy];
    if (camera.pitch > 8) {
        camera.pitch = 0;
    } else {
        if (_layer != YTOSM)
            [self ytApply:YTOSM style:YTStyle()];
        if (_map.zoomLevel < 14.5) {
            CLLocationCoordinate2D target =
                (_pin && _page == Detail) ? _pin.coordinate : [self ytMapCenter];
            camera = [MLNMapCamera cameraLookingAtCenterCoordinate:target
                                                    acrossDistance:950
                                                             pitch:55
                                                           heading:_map.direction];
        } else
            camera.pitch = 55;
        [self ytNotice:@"3D 建筑 · 双指上下滑动调整视角" transient:YES];
    }
    [_map setCamera:camera animated:!UIAccessibilityIsReduceMotionEnabled()];
}
- (void)mapView:(MLNMapView *)map
    regionWillChangeWithReason:(MLNCameraChangeReason)reason
                      animated:(BOOL)animated {
    if (reason & (MLNCameraChangeReasonGesturePan | MLNCameraChangeReasonGesturePinch |
                  MLNCameraChangeReasonGestureTilt | MLNCameraChangeReasonGestureRotate |
                  MLNCameraChangeReasonGestureZoomIn | MLNCameraChangeReasonGestureZoomOut |
                  MLNCameraChangeReasonGestureOneFingerZoom)) {
        _manualPan = YES;
        _followFirst = NO;
        if (map.userTrackingMode != MLNUserTrackingModeNone)
            YTTrack(map, MLNUserTrackingModeNone, NO);
        if (_street)
            [self ytStopStreet];
    }
}
- (void)mapView:(MLNMapView *)map didFinishLoadingStyle:(MLNStyle *)style {
    [style layerWithIdentifier:@"towers"].visible = map.camera.pitch > 8;
}
- (void)mapView:(MLNMapView *)map
    regionDidChangeWithReason:(MLNCameraChangeReason)reason
                     animated:(BOOL)animated {
    if (_detached || map != _map)
        return;
    [self ytScheduleArea];
    MLNStyleLayer *buildings = [map.style layerWithIdentifier:@"towers"];
    if (buildings && buildings.visible != (map.camera.pitch > 8))
        buildings.visible = map.camera.pitch > 8;
    [_dimension setTitle:map.camera.pitch > 8 ? @"2D" : @"3D" forState:UIControlStateNormal];
    _dimension.accessibilityLabel = map.camera.pitch > 8 ? @"切换到平面地图" : @"切换到立体地图";
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)a
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)b {
    if (a == _mapPan || b == _mapPan || a == _mapPinch || b == _mapPinch)
        return YES;
    return a.view == _map && b.view == _map;
}
- (void)ytSelectMapPoint:(UITapGestureRecognizer *)tap {
    if (_trip.active || !_panel || tap.state != UIGestureRecognizerStateEnded)
        return;
    CGPoint pt = [tap locationInView:_map];
    for (id<MLNFeature> feature in [_map visibleFeaturesAtPoint:pt]) {
        if (![feature isKindOfClass:MLNPointFeature.class])
            continue;
        NSString *name = YTText([feature attributeForKey:@"name:zh"])
                             ?: YTText([feature attributeForKey:@"name_zh"])
                             ?: YTText([feature attributeForKey:@"name"])
                             ?: YTText([feature attributeForKey:@"name:en"]);
        if (name.length) {
            [self ytChoose:YTPlace(feature.coordinate, name, nil)];
            return;
        }
    }
    if (_page == Find)
        [self ytBrowse];
}
- (void)ytApply:(YTLayer)layer style:(NSString *)style {
    if (!style.length || _detached || _china || !_map)
        return;
    [self ytCancelWorld];
    _layer = layer;
    _tileErrors = 0;
    _changingStyle = YES;
    _map.styleJSON = style;
    _map.scrollEnabled = YES;
    _map.zoomEnabled = YES;
    _map.pitchEnabled = YES;
    _map.userInteractionEnabled = YES;
    [self ytLayerButtons];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(ytMapTimedOut) object:nil];
    [self performSelector:@selector(ytMapTimedOut) withObject:nil afterDelay:16];
}
- (void)ytMapTimedOut {
    if (_detached || !_changingStyle)
        return;
    _changingStyle = NO;
    if (_layer != YTOSM) {
        [self ytApply:YTOSM style:YTStyle()];
        [self ytNotice:@"图层加载失败，已恢复 OpenStreetMap" transient:YES];
    } else
        [self ytNotice:@"底图未加载，请检查网络或切换图源" transient:YES];
}
- (void)mapViewDidFinishRenderingMap:(MLNMapView *)map fullyRendered:(BOOL)ready {
    if (ready && map == _map) {
        _changingStyle = NO;
        [NSObject cancelPreviousPerformRequestsWithTarget:self
                                                 selector:@selector(ytMapTimedOut)
                                                   object:nil];
    }
}
- (void)mapViewDidFailLoadingMap:(MLNMapView *)map withError:(NSError *)error {
    if (_detached || map != _map || error.code == NSURLErrorCancelled)
        return;
    [self ytNotice:@"地图暂时无法加载，请检查网络或切换图源" transient:YES];
}
- (void)mapView:(MLNMapView *)map
    tileDidTriggerAction:(MLNTileOperation)event
                       x:(NSInteger)x
                       y:(NSInteger)y
                       z:(NSInteger)z
                    wrap:(NSInteger)wrap
             overscaledZ:(NSInteger)overscaledZ
                sourceID:(NSString *)source {
    if (_detached || map != _map || _layer == YTOSM || ![source isEqualToString:@"tomtom"])
        return;
    if (event == MLNTileOperationLoadFromNetwork || event == MLNTileOperationLoadFromCache)
        _tileErrors = 0;
    if (event == MLNTileOperationError && ++_tileErrors == 4) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self->_map != map || self->_tileErrors < 4 || self->_layer == YTOSM || self->_detached)
                return;
            [self ytApply:YTOSM style:YTStyle()];
            [self ytNotice:@"TomTom 影像不可用，已恢复开放地图" transient:YES];
        });
    }
}
- (void)ytConfigure:(YTLayer)layer keepLocal:(BOOL)keepLocal {
    if (self.presentedViewController)
        return;
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:@"TomTom"
                         message:
                             @"输入已开通 Map Display API "
                             @"的密钥。卫星影像需要相应权限。密钥保存在本机钥匙串，用于请求 TomTom 瓦片。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [sheet addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.placeholder = @"API Key";
        f.secureTextEntry = YES;
        f.autocorrectionType = UITextAutocorrectionTypeNo;
        f.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    __weak UIAlertController *box = sheet;
    __weak YTMapViewController *owner = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    if (YTKey().length)
        [sheet addAction:[UIAlertAction actionWithTitle:@"移除密钥"
                                                  style:UIAlertActionStyleDestructive
                                                handler:^(UIAlertAction *a) {
                                                    YTMapViewController *vc = owner;
                                                    if (!vc || vc->_detached)
                                                        return;
                                                    BOOL cleared = YTSetKey(nil);
                                                    [NSUserDefaults.standardUserDefaults
                                                        removeObjectForKey:@"yt.world.tomtom"];
                                                    [vc ytApply:YTOSM style:YTStyle()];
                                                    if (!cleared)
                                                        [vc ytNotice:@"未能清除钥匙串记录" transient:YES];
                                                }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"验证并使用"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
                                                YTMapViewController *vc = owner;
                                                if (!vc || vc->_detached)
                                                    return;
                                                NSString *key = [box.textFields.firstObject.text
                                                    stringByTrimmingCharactersInSet:
                                                        NSCharacterSet.whitespaceAndNewlineCharacterSet];
                                                [vc ytCheck:layer key:key save:YES keepLocal:keepLocal];
                                            }]];
    [self presentViewController:sheet animated:YES completion:nil];
}
- (void)ytCheck:(YTLayer)layer key:(NSString *)key save:(BOOL)save keepLocal:(BOOL)keepLocal {
    NSCharacterSet *invalid = [[NSCharacterSet
        characterSetWithCharactersInString:
            @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~"] invertedSet];
    if (key.length < 8 || key.length > 256 ||
        [key rangeOfCharacterFromSet:invalid].location != NSNotFound) {
        [self ytNotice:@"密钥格式不正确，请在图层菜单重新设置" transient:YES];
        return;
    }
    [self ytCancelWorld];
    NSInteger version = _requestNumber;
    NSString *test = [YTTile(layer, key) stringByReplacingOccurrencesOfString:@"{z}/{x}/{y}"
                                                                   withString:@"1/1/1"];
    NSMutableURLRequest *request =
        [NSMutableURLRequest requestWithURL:[NSURL URLWithString:test]
                                cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                            timeoutInterval:12];
    [self ytNotice:@"正在检查 TomTom 图层…" transient:NO];
    __weak YTMapViewController *owner = self;
    _tomCheck = [NSURLSession.sharedSession
        dataTaskWithRequest:request
          completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
              NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class]
                                     ? [(NSHTTPURLResponse *)response statusCode]
                                     : 0;
              dispatch_async(dispatch_get_main_queue(), ^{
                  YTMapViewController *vc = owner;
                  if (!vc || version != vc->_requestNumber || vc->_detached)
                      return;
                  vc->_tomCheck = nil;
                  if (error || status != 200 || ![response.MIMEType hasPrefix:@"image/"] || !data.length) {
                      [vc ytNotice:(status == 401 || status == 403) ? @"密钥或当前图层未获授权"
                                   : status == 429                  ? @"TomTom 请求过多，请稍后重试"
                                                                    : @"TomTom 未响应，保留原地图"
                          transient:YES];
                      return;
                  }
                  if (save && !YTSetKey(key)) {
                      [vc ytNotice:@"无法保存密钥，请检查钥匙串权限" transient:YES];
                      return;
                  }
                  [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"yt.world.tomtom"];
                  if (vc->_china && keepLocal) {
                      [vc ytNotice:@"海外首选 TomTom，国内保持系统地图" transient:YES];
                      return;
                  }
                  if (vc->_china && vc->_trip.route.fromSystem) {
                      [vc ytNotice:@"关闭系统路线后即可切换海外底图" transient:YES];
                      return;
                  }
                  if (vc->_china) {
                      vc->_engine = YTWorldOnly;
                      [vc ytDisplayEngine:NO];
                  }
                  [vc ytApply:layer style:YTTomStyle(layer, key)];
                  [vc ytHideNotice];
              });
          }];
    [_tomCheck resume];
}
- (void)ytSwitch:(YTLayer)layer {
    if (layer == YTOSM) {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"yt.world.tomtom"];
        if (_china) {
            [self ytSelectEngine:YTWorldOnly];
            return;
        }
        [self ytApply:YTOSM style:YTStyle()];
        [self ytHideNotice];
        return;
    }
    NSString *key = YTKey();
    if (key.length)
        [self ytCheck:layer key:key save:NO keepLocal:NO];
    else if (layer >= YTSatellite)
        [self ytUseSystemPhoto:layer];
    else
        [self ytNotice:@"TomTom 未配置，保留当前地图" transient:YES];
}
- (NSArray<UIMenuElement *> *)ytLayerChoices {
    __weak YTMapViewController *owner = self;
    NSMutableArray *items = [NSMutableArray array];
    BOOL hasTom = YTKey().length > 0;
    UIAction *automatic = [UIAction actionWithTitle:@"自动切换"
                                              image:Symbol(@"arrow.triangle.2.circlepath", 17)
                                         identifier:nil
                                            handler:^(UIAction *a) {
                                                YTMapViewController *vc = owner;
                                                if (!vc)
                                                    return;
                                                [vc ytSelectEngine:YTAutomatic];
                                                [vc ytNotice:@"已开启自动切换，按地图区域选择图源"
                                                    transient:YES];
                                            }];
    automatic.state = _engine == YTAutomatic ? UIMenuElementStateOn : UIMenuElementStateOff;
    automatic.subtitle = hasTom && [NSUserDefaults.standardUserDefaults boolForKey:@"yt.world.tomtom"]
                             ? @"大陆系统地图 · 海外 TomTom"
                             : @"大陆系统地图 · 海外 OpenStreetMap";
    [items addObject:automatic];
    UIAction *osm =
        [UIAction actionWithTitle:@"OpenStreetMap"
                            image:Symbol(@"map", 17)
                       identifier:nil
                          handler:^(UIAction *a) {
                              YTMapViewController *vc = owner;
                              if (!vc)
                                  return;
                              [NSUserDefaults.standardUserDefaults removeObjectForKey:@"yt.world.tomtom"];
                              [vc ytSelectEngine:YTAutomatic];
                              if (vc->_map && vc->_layer != YTOSM)
                                  [vc ytApply:YTOSM style:YTStyle()];
                              [vc ytNotice:@"海外首选 OpenStreetMap" transient:YES];
                          }];
    UIAction *tom = [UIAction actionWithTitle:@"TomTom"
                                        image:Symbol(@"road.lanes", 17)
                                   identifier:nil
                                      handler:^(UIAction *a) {
                                          YTMapViewController *vc = owner;
                                          if (!vc)
                                              return;
                                          [vc ytSelectEngine:YTAutomatic];
                                          if (YTKey().length)
                                              [vc ytCheck:YTTomTom key:YTKey() save:NO keepLocal:YES];
                                          else
                                              [vc ytNotice:@"TomTom 未配置，已保留开放地图" transient:YES];
                                      }];
    BOOL preferTom = [NSUserDefaults.standardUserDefaults boolForKey:@"yt.world.tomtom"];
    tom.state = preferTom ? UIMenuElementStateOn : UIMenuElementStateOff;
    osm.state = preferTom ? UIMenuElementStateOff : UIMenuElementStateOn;
    if (hasTom)
        [items addObject:[UIMenu menuWithTitle:@"海外首选"
                                         image:Symbol(@"globe", 17)
                                    identifier:nil
                                       options:0
                                      children:@[ osm, tom ]]];
    NSMutableArray *types = [NSMutableArray array];
    UIAction *system = [UIAction actionWithTitle:@"系统地图"
                                           image:Symbol(@"map.fill", 17)
                                      identifier:nil
                                         handler:^(UIAction *a) {
                                             [owner ytSelectEngine:YTSystemOnly];
                                         }];
    system.state = _china ? UIMenuElementStateOn : UIMenuElementStateOff;
    system.subtitle = @"固定图源 · 大陆由系统提供高德数据";
    [types addObject:system];
    for (NSInteger n = 0; n < (hasTom ? 2 : 1); n++) {
        UIAction *choice = [UIAction actionWithTitle:n == 0 ? @"OpenStreetMap" : @"TomTom"
                                               image:Symbol(n ? @"road.lanes" : @"map", 17)
                                          identifier:nil
                                             handler:^(UIAction *a) {
                                                 [owner ytSwitch:(YTLayer)n];
                                             }];
        choice.state = !_china && _layer == (YTLayer)n ? UIMenuElementStateOn : UIMenuElementStateOff;
        choice.subtitle = _china ? @"固定图源并设为海外首选" : @"设为海外首选";
        [types addObject:choice];
    }
    [items addObject:[UIMenu menuWithTitle:@""
                                     image:nil
                                identifier:nil
                                   options:UIMenuOptionsDisplayInline
                                  children:types]];
    NSMutableArray *layers = [NSMutableArray array];
    NSArray *names = _china   ? @[ @"标准", @"卫星", @"卫星与路名" ]
                     : hasTom ? @[ @"标准", @"TomTom 卫星", @"卫星与路名" ]
                              : @[ @"标准", @"系统卫星", @"系统卫星与路名" ];
    NSArray *icons = @[ @"map", @"globe.asia.australia", @"globe.asia.australia.fill" ];
    for (NSInteger n = 0; n < 3; n++) {
        YTLayer style = n == 1 ? YTSatellite : n == 2 ? YTHybrid : YTOSM;
        UIAction *choice = [UIAction actionWithTitle:names[n]
                                               image:Symbol(icons[n], 17)
                                          identifier:nil
                                             handler:^(UIAction *a) {
                                                 YTMapViewController *vc = owner;
                                                 if (!vc)
                                                     return;
                                                 if (vc->_china && style == YTOSM)
                                                     [vc ytRestoreBase];
                                                 else if (vc->_china)
                                                     [vc ytSetLocalLayer:style];
                                                 else
                                                     [vc ytSwitch:(style == YTOSM && hasTom &&
                                                                   [NSUserDefaults.standardUserDefaults
                                                                       boolForKey:@"yt.world.tomtom"])
                                                                      ? YTTomTom
                                                                      : style];
                                             }];
        YTLayer current = _china ? _localLayer : _layer;
        choice.state =
            (current == YTTomTom ? YTOSM : current) == style ? UIMenuElementStateOn : UIMenuElementStateOff;
        [layers addObject:choice];
    }
    if (_china) {
        UIAction *traffic =
            [UIAction actionWithTitle:@"显示路况"
                                image:Symbol(@"car.fill", 17)
                           identifier:nil
                              handler:^(UIAction *a) {
                                  YTMapViewController *vc = owner;
                                  if (vc) {
                                      vc->_traffic = !vc->_traffic;
                                      [vc ytSetLocalLayer:vc->_localLayer == YTSatellite ? YTHybrid
                                                                                         : vc->_localLayer];
                                  }
                              }];
        traffic.state = _traffic ? UIMenuElementStateOn : UIMenuElementStateOff;
        [layers addObject:traffic];
    }
    [items addObject:[UIMenu menuWithTitle:@"地图外观"
                                     image:Symbol(@"square.3.layers.3d", 17)
                                identifier:nil
                                   options:0
                                  children:layers]];
    [items addObject:[UIAction actionWithTitle:@"3D 建筑"
                                         image:Symbol(@"building.2.fill", 17)
                                    identifier:nil
                                       handler:^(UIAction *a) {
                                           [owner ytDimension];
                                       }]];
    [items addObject:[UIAction actionWithTitle:@"环视街景"
                                         image:Symbol(@"binoculars.fill", 17)
                                    identifier:nil
                                       handler:^(UIAction *a) {
                                           [owner ytStreet];
                                       }]];
    if (!_trip.active)
        [items addObject:[UIAction actionWithTitle:@"全国视图"
                                             image:Symbol(@"arrow.up.left.and.arrow.down.right", 16)
                                        identifier:nil
                                           handler:^(UIAction *a) {
                                               YTMapViewController *vc = owner;
                                               if (!vc || vc->_trip.active)
                                                   return;
                                               vc->_followFirst = NO;
                                               vc->_scope = 0;
                                               if (vc->_trip.destination)
                                                   [vc->_trip clear];
                                               [vc ytBrowse];
                                               [vc ytShowCountry];
                                           }]];
    UIAction *settings = [UIAction actionWithTitle:hasTom ? @"管理 TomTom 密钥" : @"设置 TomTom 密钥"
                                             image:Symbol(@"key", 17)
                                        identifier:nil
                                           handler:^(UIAction *a) {
                                               [owner ytConfigure:YTTomTom keepLocal:YES];
                                           }];
    settings.subtitle = @"仅用于可选的 TomTom 图层";
    [items addObject:[UIMenu menuWithTitle:@"可选服务"
                                     image:Symbol(@"gearshape", 17)
                                identifier:nil
                                   options:0
                                  children:@[ settings ]]];
    return items;
}
- (void)ytInstallLayerMenu {
    __weak YTMapViewController *owner = self;
    UIDeferredMenuElement *dynamic =
        [UIDeferredMenuElement elementWithUncachedProvider:^(void (^done)(NSArray<UIMenuElement *> *)) {
            done([owner ytLayerChoices] ?: @[]);
        }];
    _layers.menu = [UIMenu menuWithChildren:@[ dynamic ]];
    _layers.showsMenuAsPrimaryAction = YES;
}
