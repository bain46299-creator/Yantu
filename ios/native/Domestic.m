// MapKit supplies authorized local content in mainland China, including the system's
// Amap integration where available. Keep coordinates in the native API's datum.
@protocol YTLocalEvents <NSObject>
- (void)ytLocalChanged:(MKMapView *)map;
- (void)ytLocalFailed:(MKMapView *)map;
- (void)ytLocalRendered:(MKMapView *)map;
- (void)ytLocalSelected:(MKMapView *)map annotation:(id<MKAnnotation>)annotation;
@end
// Separating the delegates avoids collisions between similarly named MapLibre and MapKit methods.
@interface YTLocalDelegate : NSObject <MKMapViewDelegate>
@property(nonatomic, weak) id<YTLocalEvents> target;
@end
@implementation YTLocalDelegate
- (void)mapView:(MKMapView *)map regionDidChangeAnimated:(BOOL)animated {
    [_target ytLocalChanged:map];
}
- (void)mapView:(MKMapView *)map didSelectAnnotation:(id<MKAnnotation>)annotation {
    [_target ytLocalSelected:map annotation:annotation];
}
- (void)mapViewDidFinishRenderingMap:(MKMapView *)map fullyRendered:(BOOL)complete {
    if (complete)
        [_target ytLocalRendered:map];
}
- (void)mapViewDidFailLoadingMap:(MKMapView *)map withError:(NSError *)error {
    if (error.code != NSURLErrorCancelled)
        [_target ytLocalFailed:map];
}
- (MKOverlayRenderer *)mapView:(MKMapView *)map rendererForOverlay:(id<MKOverlay>)overlay {
    if (![overlay isKindOfClass:MKPolyline.class])
        return [[MKOverlayRenderer alloc] initWithOverlay:overlay];
    MKPolylineRenderer *r = [[MKPolylineRenderer alloc] initWithPolyline:(MKPolyline *)overlay];
    r.strokeColor = UIColor.systemBlueColor;
    r.lineWidth = 7.5;
    return r;
}
@end

static MKCoordinateRegion YTChinaRegion(void) {
    return MKCoordinateRegionMake((CLLocationCoordinate2D){(YTNorth + YTSouth) / 2, (YTWest + YTEast) / 2},
                                  MKCoordinateSpanMake(YTNorth - YTSouth, YTEast - YTWest));
}
static MKPointAnnotation *YTSystemPin(MKMapItem *item) {
    MKPointAnnotation *pin = [[MKPointAnnotation alloc] init];
    pin.coordinate = item.location.coordinate;
    pin.title = item.name;
    return pin;
}
