// Included in the phone controller.
- (BOOL)ytBikeArea {
    if (!_trip.destination)
        return NO;
    CLLocationCoordinate2D end = _trip.destination.location.coordinate;
    if (!YTMainland(end.latitude, end.longitude))
        return NO;
    if (_trip.origin || _trip.usable) {
        CLLocationCoordinate2D start =
            _trip.origin ? _trip.origin.location.coordinate : _trip.fix.coordinate;
        if (!YTMainland(start.latitude, start.longitude))
            return NO;
    }
    return YES;
}
- (void)ytBikeFallbackCycling {
    if (_detached || _trip.active || !_trip.destination)
        return;
    _body.contentOffset = CGPointZero;
    [_trip preview:_trip.destination mode:MKDirectionsTransportTypeCycling];
    [self ytNotice:@"已切换为沿途骑行路线，请注意电动车限行路段" transient:YES];
}
- (void)ytBikeWeb {
    if (_detached || _trip.active || !_trip.destination)
        return;
    CLLocationCoordinate2D a = {0, 0}, b = _trip.destination.location.coordinate;
    if (_trip.origin)
        a = _trip.origin.location.coordinate;
    char buffer[360];
    if (!YTBuildRideWebURL(buffer, sizeof(buffer), _trip.origin != nil, a.latitude, a.longitude, b.latitude,
                           b.longitude)) {
        [self ytNotice:@"请重新选择起点和目的地" transient:YES];
        return;
    }
    NSURL *url = [NSURL URLWithString:[NSString stringWithUTF8String:buffer]];
    if (!url)
        return;
    __weak YTMapViewController *owner = self;
    [UIApplication.sharedApplication openURL:url
                                     options:@{}
                           completionHandler:^(BOOL opened) {
                               if (!opened)
                                   [owner ytNotice:@"无法打开高德网页版，可改用沿途骑行路线" transient:YES];
                           }];
}
- (void)ytBikeBaidu:(BOOL)start {
    if (_detached || _trip.active || !_trip.destination)
        return;
    CLLocationCoordinate2D a = {0, 0}, b = _trip.destination.location.coordinate;
    if (_trip.origin)
        a = _trip.origin.location.coordinate;
    char buffer[360];
    if (!YTBuildBaiduRideURL(buffer, sizeof(buffer), start && !_trip.origin, _trip.origin != nil, a.latitude,
                             a.longitude, b.latitude, b.longitude)) {
        [self ytNotice:@"请重新选择起点和目的地" transient:YES];
        return;
    }
    NSURL *url = [NSURL URLWithString:[NSString stringWithUTF8String:buffer]];
    if (!url)
        return;
    __weak YTMapViewController *owner = self;
    [UIApplication.sharedApplication openURL:url
                                     options:@{}
                           completionHandler:^(BOOL opened) {
                               if (!opened)
                                   [owner ytNotice:@"未能打开百度地图，可改用沿途骑行路线" transient:YES];
                           }];
}
- (void)ytBikeUnavailable {
    if (self.presentedViewController || _detached || !self.view.window)
        return;
    UIAlertController *message = [UIAlertController
        alertControllerWithTitle:@"未能打开高德地图"
                         message:@"本机未安装高德地图，或当前版本不支持直接打开电动自行车模式。"
                                 @"你可以改用以下方式继续："
                  preferredStyle:UIAlertControllerStyleAlert];
    __weak YTMapViewController *owner = self;
    [message addAction:[UIAlertAction actionWithTitle:@"在高德网页版查看"
                                                style:UIAlertActionStyleDefault
                                              handler:^(UIAlertAction *a) {
                                                  [owner ytBikeWeb];
                                              }]];
    NSURL *baidu = [NSURL URLWithString:@"baidumap://"];
    if (baidu && [UIApplication.sharedApplication canOpenURL:baidu]) {
        [message addAction:[UIAlertAction actionWithTitle:@"在百度地图查看骑行路线"
                                                    style:UIAlertActionStyleDefault
                                                  handler:^(UIAlertAction *a) {
                                                      [owner ytBikeBaidu:NO];
                                                  }]];
    }
    [message addAction:[UIAlertAction actionWithTitle:@"用沿途骑行路线替代"
                                                style:UIAlertActionStyleDefault
                                              handler:^(UIAlertAction *a) {
                                                  [owner ytBikeFallbackCycling];
                                              }]];
    [message addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:message animated:YES completion:nil];
}
- (void)ytOpenElectric:(BOOL)start {
    if (_detached || _trip.active || _trip.mode != YTElectricMode || !_trip.destination)
        return;
    if (![self ytBikeArea]) {
        [self ytNotice:@"当前仅支持中国大陆的电动自行车路线" transient:YES];
        return;
    }
    CLLocationCoordinate2D a = {0, 0}, b = _trip.destination.location.coordinate;
    if (_trip.origin)
        a = _trip.origin.location.coordinate;
    char buffer[360];
    if (!YTBuildRideURL(buffer, sizeof(buffer), start, _trip.origin != nil, a.latitude, a.longitude,
                        b.latitude, b.longitude)) {
        [self ytNotice:@"请重新选择起点和目的地" transient:YES];
        return;
    }
    NSURL *url = [NSURL URLWithString:[NSString stringWithUTF8String:buffer]];
    if (!url)
        return;
    __weak YTMapViewController *owner = self;
    MKMapItem *destination = _trip.destination;
    [UIApplication.sharedApplication openURL:url
        options:@{}
        completionHandler:^(BOOL opened) {
            YTMapViewController *vc = owner;
            if (opened || !vc || vc->_detached || vc->_trip.destination != destination ||
                vc->_trip.mode != YTElectricMode)
                return;
            if (start && !vc->_trip.origin)
                [vc ytOpenElectric:NO];
            else
                [vc ytBikeUnavailable];
        }];
}
- (void)ytBikePlan {
    [self ytOpenElectric:NO];
}
- (void)ytBikeNavigate {
    [self ytOpenElectric:YES];
}
- (void)ytBikePanel:(double)w {
    BOOL supported = [self ytBikeArea];
    _bikeAreaSupported = supported;
    double y = 223;
    if (supported) {
        BOOL custom = _trip.origin != nil;
        UIButton *plan = Button(_items, Box(16, y, custom ? w - 32 : w - 146, 48), @"在高德查看路线", nil,
                                0, self, @selector(ytBikePlan));
        plan.backgroundColor = UIColor.systemBlueColor;
        plan.tintColor = UIColor.whiteColor;
        plan.titleLabel.adjustsFontSizeToFitWidth = YES;
        Round(plan, 24);
        if (!custom) {
            UIButton *start =
                Button(_items, Box(w - 120, y, 104, 48), @"出发", nil, 0, self, @selector(ytBikeNavigate));
            start.accessibilityLabel = @"打开高德电动自行车导航";
            start.tintColor = UIColor.whiteColor;
            start.backgroundColor = UIColor.systemGreenColor;
            Round(start, 24);
        }
        y += 56;
        UIButton *fallback = Button(_items, Box(16, y, w - 32, 42), @"在沿途用骑行路线预览", nil, 0, self,
                                    @selector(ytBikeFallbackCycling));
        fallback.backgroundColor = [UIColor.systemBlueColor colorWithAlphaComponent:.11];
        fallback.tintColor = UIColor.systemBlueColor;
        Round(fallback, 21);
        y += 48;
    }
    NSString *note =
        supported ? (_trip.origin ? @"高德地图将接收起终点，并规划电动自行车路线。"
                                  : @"由高德地图规划电动自行车路线；未安装高德也可切换沿途骑行路线。")
                  : @"电动自行车路线目前仅支持中国大陆。请更改起终点或选择其他方式。";
    UILabel *info = Label(_items, Box(21, y, w - 42, 44), note, 13, NO);
    info.numberOfLines = 3;
    info.textAlignment = NSTextAlignmentCenter;
    y += 48;
    UILabel *address = Label(_items, Box(22, y, w - 44, 44), Address(_trip.destination), 14, NO);
    address.numberOfLines = 2;
    address.textAlignment = NSTextAlignmentCenter;
    _body.contentSize = (CGSize){w, y + 58};
}
