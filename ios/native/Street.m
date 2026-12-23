// Only open a third party after an explicit tap. Never hand off the device location
// when the user asked for the map center or the selected POI.
- (void)ytOpenPanorama:(CLLocationCoordinate2D)point korean:(BOOL)korean {
    if (!CLLocationCoordinate2DIsValid(point) || _detached)
        return;
    NSString *pair = [NSString stringWithFormat:@"%.7f,%.7f", point.latitude, point.longitude];
    NSString *url = korean ? [@"https://map.kakao.com/link/roadview/" stringByAppendingString:pair]
                           : [@"https://www.google.com/maps/@?api=1&map_action=pano&viewpoint="
                                 stringByAppendingString:pair];
    __weak YTMapViewController *owner = self;
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:url]
        options:@{}
        completionHandler:^(BOOL success) {
            if (!success)
                [owner ytNotice:@"无法打开街景链接，请检查浏览器" transient:YES];
        }];
}
- (void)ytStreetOptions:(CLLocationCoordinate2D)point message:(NSString *)reason {
    if (_detached || self.presentedViewController || !self.view.window)
        return;
    BOOL korea = YTKorea(point.latitude, point.longitude);
    NSString *body = [reason stringByAppendingString:@"\n打开外部地图将分享此处坐标。"];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"查看街景"
                                                                   message:body
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak YTMapViewController *owner = self;
    if (korea) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Kakao 地图 · 路景"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *a) {
                                                    [owner ytOpenPanorama:point korean:YES];
                                                }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Google 地图 · 街景"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
                                                [owner ytOpenPanorama:point korean:NO];
                                            }]];
    [sheet addAction:[UIAlertAction actionWithTitle:korea ? @"尝试 Apple 环视" : @"重试 Apple 环视"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
                                                [owner ytRequestStreet:point];
                                            }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = _look;
    sheet.popoverPresentationController.sourceRect = _look.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}
