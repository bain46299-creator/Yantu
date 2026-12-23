// This controller has no dependencies on saved places, recording, location permissions or route state.
@interface YTBasicController : UIViewController <UISearchBarDelegate, MLNMapViewDelegate>
@property (nonatomic, copy) void (^retry)(void);
@end
@implementation YTBasicController {
    MLNMapView *_map;
    UISearchBar *_search;
    UILabel *_status;
    UIButton *_nation, *_open, *_resume;
    YTSearch *_task;
    MKMapItem *_item;
    MLNPointAnnotation *_pin;
    BOOL _shown;
}
- (UIButton *)ytButton:(NSString *)title action:(SEL)selector {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];
    return b;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    _map = YTMap(self.view.bounds);
    _map.delegate = self;
    [self.view addSubview:_map];
    _search = [[UISearchBar alloc] initWithFrame:CGRectZero];
    _search.searchBarStyle = UISearchBarStyleMinimal;
    _search.placeholder = @"全球搜索地点或地址";
    _search.delegate = self;
    [self.view addSubview:_search];
    _status = [[UILabel alloc] init];
    _status.textColor = UIColor.secondaryLabelColor;
    _status.textAlignment = NSTextAlignmentCenter;
    _status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    _status.text = self.retry ? @"上次启动中断，已切换到简洁地图" : @"长按地图选择目的地";
    [self.view addSubview:_status];
    _nation = [self ytButton:@"全国" action:@selector(ytAll)];
    _open = [self ytButton:@"用 Apple 地图导航" action:@selector(ytOpen)];
    _open.enabled = NO;
    if (self.retry)
        _resume = [self ytButton:@"恢复完整版" action:@selector(ytResume)];
    [_map addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                                             action:@selector(ytMark:)]];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect f = self.view.safeAreaLayoutGuide.layoutFrame;
    CGFloat x = CGRectGetMinX(f), y = CGRectGetMinY(f), w = CGRectGetWidth(f), h = CGRectGetHeight(f);
    _search.frame = CGRectMake(x + 3, y, MAX(0, w - 62), 52);
    _nation.frame = CGRectMake(x + w - 59, y, 54, 52);
    _map.frame = CGRectMake(x, y + 52, w, MAX(0, h - 122));
    _status.frame = CGRectMake(x + 10, y + h - 68, MAX(0, w - 20), 24);
    _open.frame = CGRectMake(x, y + h - 44, _resume ? w * .61 : w, 44);
    _resume.frame = CGRectMake(x + w * .61, y + h - 44, w * .39, 44);
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!_shown) {
        _shown = YES;
        YTOverview(_map, NO);
    }
}
- (void)ytResume {
    [_task cancel];
    _task = nil;
    if (_retry)
        _retry();
}
- (void)ytAll {
    [_search resignFirstResponder];
    [_task cancel];
    _task = nil;
    _search.text = @"";
    _status.text = @"长按地图选择目的地";
    if (_pin)
        [_map removeAnnotation:_pin];
    _pin = nil;
    _item = nil;
    _open.enabled = NO;
    YTOverview(_map, YES);
}
- (void)ytShow:(MKMapItem *)item {
    if (!YTValidPlace(item))
        return;
    if (_pin)
        [_map removeAnnotation:_pin];
    _item = item;
    _pin = [[MLNPointAnnotation alloc] init];
#if YANTU_BASIC
    _pin.coordinate = item.placemark.coordinate;
#else
    _pin.coordinate = item.location.coordinate;
#endif
    _pin.title = item.name ?: @"地图标记";
    _status.text = _pin.title;
    _open.enabled = YES;
    [_map addAnnotation:_pin];
    [_map setCenterCoordinate:_pin.coordinate
                    zoomLevel:15
                     animated:!UIAccessibilityIsReduceMotionEnabled()];
}
- (void)ytOpen {
    [_item openInMapsWithLaunchOptions:@{
        MKLaunchOptionsDirectionsModeKey : MKLaunchOptionsDirectionsModeDriving
    }];
}
- (void)ytMark:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan)
        return;
    [_search resignFirstResponder];
    [_task cancel];
    _task = nil;
    CLLocationCoordinate2D c = [_map convertPoint:[gesture locationInView:_map] toCoordinateFromView:_map];
    if (!isfinite(c.latitude) || !isfinite(c.longitude))
        return;
    while (c.longitude > 180.)
        c.longitude -= 360.;
    while (c.longitude < -180.)
        c.longitude += 360.;
    if (!(fabs(c.latitude) <= 90 && fabs(c.longitude) <= 180))
        return;
    MKMapItem *place;
#if YANTU_BASIC
    place = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:c]];
#else
    place = [[MKMapItem alloc] initWithLocation:[[CLLocation alloc] initWithLatitude:c.latitude
                                                                           longitude:c.longitude]
                                        address:nil];
#endif
    place.name = @"标记的位置";
    [self ytShow:place];
}
- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)text {
    [_task cancel];
    _task = nil;
    _open.enabled = (_item != nil);
    _status.text = @"输入城市与地名后轻点搜索";
}
- (void)searchBarSearchButtonClicked:(UISearchBar *)bar {
    [bar resignFirstResponder];
    if (!bar.text.length)
        return;
    [_task cancel];
    _status.text = @"正在搜索…";
    _task = [[YTSearch alloc] init];
    __weak YTSearch *current = _task;
    __weak YTBasicController *owner = self;
    [_task search:bar.text
              map:_map
            local:NO
             done:^(NSArray *items, NSString *problem) {
                 YTBasicController *vc = owner;
                 if (!vc || !current || current != vc->_task)
                     return;
                 vc->_task = nil;
                 if (problem) {
                     vc->_status.text = problem;
                     return;
                 }
                 if (!items.count) {
                     vc->_status.text = @"未找到地点，请检查网络或补充城市名";
                     return;
                 }
                 if (items.count == 1) {
                     [vc ytShow:items.firstObject];
                     return;
                 }
                 vc->_status.text = @"请选择目的地";
                 UIAlertController *menu =
                     [UIAlertController alertControllerWithTitle:@"搜索结果"
                                                         message:nil
                                                  preferredStyle:UIAlertControllerStyleActionSheet];
                 for (MKMapItem *item in items) {
                     NSString *address;
#if YANTU_BASIC
                     address = item.placemark.locality;
#else
                address = item.address.shortAddress;
#endif
                     NSString *name = item.name ?: @"地图标记";
                     NSString *title =
                         address.length ? [NSString stringWithFormat:@"%@ · %@", name, address] : name;
                     [menu addAction:[UIAlertAction actionWithTitle:title
                                                              style:UIAlertActionStyleDefault
                                                            handler:^(UIAlertAction *a) {
                                                                [owner ytShow:item];
                                                            }]];
                 }
                 [menu addAction:[UIAlertAction actionWithTitle:@"取消"
                                                          style:UIAlertActionStyleCancel
                                                        handler:nil]];
                 menu.popoverPresentationController.sourceView = vc->_search;
                 menu.popoverPresentationController.sourceRect = vc->_search.bounds;
                 if (vc.view.window && !vc.presentedViewController)
                     [vc presentViewController:menu animated:YES completion:nil];
             }];
}
- (void)mapViewDidFailLoadingMap:(MLNMapView *)mapView withError:(NSError *)error {
    if (error.code != NSURLErrorCancelled)
        _status.text = @"底图加载失败，请检查网络后移动地图重试";
}
@end
