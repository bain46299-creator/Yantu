#import "BikePanel.m"
// Controls are separate from their accessibility labels so no assistive copy can leak onto the map.
- (UIButton *)ytCircle:(double)x icon:(NSString *)icon label:(NSString *)label action:(SEL)action {
    UIButton *button = Button(_items, Box(x, 3, 44, 44), label, icon, 19, self, action);
    button.backgroundColor = [UIColor.secondarySystemGroupedBackgroundColor colorWithAlphaComponent:.68];
    button.tintColor = UIColor.labelColor;
    button.layer.borderWidth = .5;
    button.layer.borderColor = UIColor.separatorColor.CGColor;
    Round(button, 22);
    return button;
}
- (NSInteger)ytModeIndex {
    if (_trip.mode == YTElectricMode)
        return 4;
    return _trip.mode == MKDirectionsTransportTypeWalking   ? 1
           : _trip.mode == MKDirectionsTransportTypeCycling ? 3
                                                            : 0;
}
- (void)ytDetail:(double)w {
    UIButton *share = [self ytCircle:17
                                icon:@"square.and.arrow.up"
                               label:@"分享路线"
                              action:@selector(ytShare)];
    share.enabled = (_trip.destination != nil);
    UILabel *title = Label(_items, Box(69, 4, w - 138, 42),
                           _trip.mode == YTElectricMode ? @"电动自行车" : @"路线", 18, YES);
    title.textAlignment = NSTextAlignmentCenter;
    if (_trip.routes.count > 1 && _trip.route) {
        title.frame = Box(69, 2, w - 138, 25);
        UILabel *options =
            Label(_items, Box(69, 27, w - 138, 19),
                  [NSString stringWithFormat:@"%lu 条路线", (unsigned long)_trip.routes.count], 13, YES);
        options.textColor = UIColor.systemBlueColor;
        options.textAlignment = NSTextAlignmentCenter;
    }
    [self ytCircle:w - 61 icon:@"xmark" label:@"关闭" action:@selector(ytCloseRoute)];
    UISegmentedControl *modes =
        [[UISegmentedControl alloc] initWithItems:@[ @"驾车", @"步行", @"公交", @"骑行", @"电瓶车" ]];
    NSArray *names = @[ @"驾车", @"步行", @"公交", @"骑行" ];
    NSArray *icons = @[ @"car.fill", @"figure.walk", @"tram.fill", @"bicycle" ];
    // Keep the last tab readable even when a dedicated e-bike symbol is unavailable.
    for (NSInteger i = 0; i < 4; i++) {
        UIImage *image = Symbol(icons[i], 19);
        if (image) {
            image.accessibilityLabel = names[i];
            [modes setImage:image forSegmentAtIndex:i];
        }
    }
    [modes setTitle:@"电瓶车" forSegmentAtIndex:4];
    modes.frame = Box(16, 56, w - 32, 44);
    modes.selectedSegmentIndex = [self ytModeIndex];
    [modes addTarget:self action:@selector(ytMode:) forControlEvents:UIControlEventValueChanged];
    [_items addSubview:modes];

    UIView *stops = [[UIView alloc] initWithFrame:Box(16, 110, w - 32, 104)];
    stops.backgroundColor = UIColor.tertiarySystemFillColor;
    Round(stops, 21);
    [_items addSubview:stops];
    CGFloat width = stops.bounds.size.width;
    UIView *rule = [[UIView alloc] initWithFrame:Box(45, 52, width - 51, .5)];
    rule.backgroundColor = UIColor.separatorColor;
    [stops addSubview:rule];
    UIView *connector = [[UIView alloc] initWithFrame:Box(25, 34, 1.5, 34)];
    connector.backgroundColor = UIColor.tertiaryLabelColor;
    [stops addSubview:connector];
    NSString *origin =
        _trip.origin ? (_trip.origin.name ?: @"标记的位置")
                     : (_trip.authorized || _trip.mode == YTElectricMode ? @"我的位置" : @"选择出发地");
    NSString *destination = _trip.destination.name ?: @"标记的位置";
    for (NSInteger row = 0; row < 2; row++) {
        NSString *text = row ? destination : origin;
        CGFloat top = row * 52;
        UIButton *tap = Button(stops, Box(0, top, width - 51, 52), nil, nil, 0, self,
                               row ? @selector(ytDestination) : @selector(ytOrigin));
        tap.accessibilityLabel =
            [NSString stringWithFormat:@"%@，%@，轻点更改", row ? @"目的地" : @"出发地", text];
        UIImageView *pin = [[UIImageView alloc]
            initWithImage:Symbol(row ? @"mappin.circle.fill" : @"circle.inset.filled", row ? 24 : 19)];
        pin.frame = Box(12, top + 13, 27, 27);
        pin.tintColor = row ? UIColor.systemPinkColor : UIColor.systemBlueColor;
        pin.contentMode = UIViewContentModeScaleAspectFit;
        [stops addSubview:pin];
        BOOL missing = !row && !_trip.authorized && !_trip.origin && _trip.mode != YTElectricMode;
        UILabel *label = Label(stops, Box(46, top + 3, width - 98, 46), text, 16, !missing);
        label.isAccessibilityElement = NO;
    }
    Button(stops, Box(width - 51, 3, 46, 46), @"从我的位置出发", @"location.fill", 17, self,
           @selector(ytUseMyLocation));
    if (_trip.origin)
        Button(stops, Box(width - 51, 55, 46, 46), @"交换起点和终点", @"arrow.up.arrow.down", 16, self,
               @selector(ytReverse));
    else
        Button(stops, Box(width - 51, 55, 46, 46), @"更改目的地", @"chevron.right", 14, self,
               @selector(ytDestination))
            .tintColor = UIColor.tertiaryLabelColor;
    if (_trip.mode == YTElectricMode) {
        [self ytBikePanel:w];
        return;
    }
    double y = 224;
    if (_trip.arrived) {
        Label(_items, Box(21, y, w - 42, 44), @"已到达目的地", 19, YES).textAlignment =
            NSTextAlignmentCenter;
        y += 47;
    } else if (_trip.route) {
        NSString *duration = YTTravelTime(_trip.route.expectedTravelTime);
        NSString *distance = Distance(_trip.route.distance);
        Label(_items, Box(21, y + 3, w - 153, 30), duration, 21, YES);
        NSString *line = _trip.status
                             ?: (_trip.route.name.length
                                     ? [NSString stringWithFormat:@"%@ · %@", distance, _trip.route.name]
                                     : distance);
        Label(_items, Box(21, y + 33, w - 147, 22), line, 14, NO);
        UIButton *start = Button(_items, Box(w - 117, y + 5, 100, 48),
                                 _trip.origin ? @"从这里出发" : @"出发", nil, 0, self, @selector(ytGo));
        start.tintColor = UIColor.whiteColor;
        start.backgroundColor = UIColor.systemGreenColor;
        if (_trip.origin) {
            [start setTitle:@"我的位置" forState:UIControlStateNormal];
            start.accessibilityLabel = @"改从我的位置出发";
            start.backgroundColor = UIColor.systemBlueColor;
        }
        Round(start, 24);
        y += 61;
    } else {
        NSString *text = _trip.waiting && !_trip.authorized ? @"选择出发地以获取路线" : _trip.status;
        UILabel *line = Label(_items, Box(19, y, w - 38, 45), text, 15, NO);
        line.numberOfLines = 2;
        line.textAlignment = NSTextAlignmentCenter;
        line.tag = 701;
        y += 47;
        if (_trip.remotePreview) {
            Button(_items, Box(14, y, w / 2 - 14, 44), @"改选出发地", nil, 0, self, @selector(ytOrigin));
            Button(_items, Box(w / 2, y, w / 2 - 14, 44), @"仍要规划", nil, 0, self,
                   @selector(ytTryRemote));
            y += 46;
        } else if (!_trip.waiting && !_trip.pending) {
            Button(_items, Box(17, y, w - 34, 44), @"重试", nil, 0, self, @selector(ytRetry));
            y += 45;
        }
    }
    NSInteger index = 0;
    for (YTPath *route in _trip.routes) {
        if (route != _trip.route) {
            UIButton *b =
                Button(_items, Box(18, y, w - 36, 44),
                       [NSString stringWithFormat:@"备选 · %@ · %@", YTTravelTime(route.expectedTravelTime),
                                                  route.name ?: Distance(route.distance)],
                       nil, 0, self, @selector(ytAlternate:));
            b.tag = index;
            y += 46;
        }
        index++;
    }
    Button(_items, Box(17, y, w - 34, 44), @"在 Apple 地图打开", nil, 0, self, @selector(ytOpenMaps));
    y += 49;
    UILabel *address = Label(_items, Box(23, y, w - 46, 44), Address(_trip.destination), 14, NO);
    address.numberOfLines = 2;
    address.textAlignment = NSTextAlignmentCenter;
    y += 54;
    for (YTStep *step in _trip.route.steps) {
        if (!step.instructions.length)
            continue;
        Label(_items, Box(21, y, w - 42, 43), step.instructions, 15, NO).numberOfLines = 2;
        y += 48;
    }
    _body.contentSize = (CGSize){w, y + 16};
}
- (void)ytDestination {
    [self ytBeginSearchForSlot:5];
}
- (void)ytReverse {
    if (!_trip.origin || !_trip.destination || _trip.active)
        return;
    MKMapItem *newDestination = _trip.origin;
    _trip.origin = _trip.destination;
    [_trip preview:newDestination mode:_trip.mode];
}
- (void)ytUseMyLocation {
    if (!_trip.destination || _trip.active)
        return;
    _trip.origin = nil;
    [_trip preview:_trip.destination mode:_trip.mode];
    if (_trip.mode != YTElectricMode &&
        (!_trip.authorized || _trip.gps.accuracyAuthorization == CLAccuracyAuthorizationReducedAccuracy))
        [self ytAccuracy];
}
