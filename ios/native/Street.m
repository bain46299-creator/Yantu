// Only open a third party after an explicit tap. Never hand off the device location
// when the user asked for the map center or the selected POI.
- (void)ytOpenMainlandStreet:(CLLocationCoordinate2D)point baidu:(BOOL)baidu {
    if (!CLLocationCoordinate2DIsValid(point) || _detached)
        return;
    NSString *web =
        baidu ? [NSString stringWithFormat:@"https://api.map.baidu.com/marker?location=%.7f,%.7f&"
                                           @"title=%%E6%%9F%%A5%%E7%%9C%%8B%%E8%%A1%%97%%E6%%99%%AF&"
                                           @"content=%%E9%%80%%89%%E5%%AE%%9A%%E4%%BD%%8D%%E7%%BD%%AE&"
                                           @"output=html&coord_type=wgs84&src=webapp.yantu.localmap",
                                           point.latitude, point.longitude]
              : [NSString stringWithFormat:@"https://uri.amap.com/marker?position=%.7f,%.7f&"
                                           @"coordinate=wgs84&src=Yantu&callnative=1",
                                           point.longitude, point.latitude];
    NSURL *webURL = [NSURL URLWithString:web];
    if (!webURL)
        return;
    __weak YTMapViewController *owner = self;
    if (baidu) {
        NSString *app = [NSString
            stringWithFormat:@"baidumap://map/marker?location=%.7f,%.7f&"
                             @"title=%%E6%%9F%%A5%%E7%%9C%%8B%%E8%%A1%%97%%E6%%99%%AF&"
                             @"content=%%E9%%80%%89%%E5%%AE%%9A%%E4%%BD%%8D%%E7%%BD%%AE&"
                             @"coord_type=wgs84&src=ios.yantu.localmap",
                             point.latitude, point.longitude];
        NSURL *appURL = [NSURL URLWithString:app];
        if (appURL && [UIApplication.sharedApplication canOpenURL:appURL]) {
            [UIApplication.sharedApplication openURL:appURL
                options:@{}
                completionHandler:^(BOOL success) {
                    if (!success) {
                        [UIApplication.sharedApplication
                                      openURL:webURL
                                      options:@{}
                            completionHandler:^(BOOL ok) {
                                if (!ok)
                                    [owner ytNotice:@"无法打开街景链接，请检查浏览器" transient:YES];
                            }];
                    }
                }];
            return;
        }
    }
    [UIApplication.sharedApplication openURL:webURL
                                     options:@{}
                           completionHandler:^(BOOL success) {
                               if (!success)
                                   [owner ytNotice:@"无法打开街景链接，请检查浏览器" transient:YES];
                           }];
}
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
    BOOL mainland = YTMainland(point.latitude, point.longitude);
    NSString *body = [reason stringByAppendingString:@"\n打开外部地图将分享此处坐标。"];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"查看街景"
                                                                   message:body
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak YTMapViewController *owner = self;
    if (mainland) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"百度地图 · 全景与位置"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *a) {
                                                    [owner ytOpenMainlandStreet:point baidu:YES];
                                                }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"高德地图 · 查看位置"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *a) {
                                                    [owner ytOpenMainlandStreet:point baidu:NO];
                                                }]];
    }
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
    [sheet addAction:[UIAlertAction actionWithTitle:(korea || mainland) ? @"尝试 Apple 环视" : @"重试 Apple 环视"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
                                                [owner ytRequestStreet:point];
                                            }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = _look;
    sheet.popoverPresentationController.sourceRect = _look.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}
