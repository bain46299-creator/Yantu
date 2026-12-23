#pragma once
// These bounds are a camera and search hint only. Panning and zooming remain unrestricted.
static const double YTNorth = 54.5, YTSouth = 3.0, YTWest = 72.0, YTEast = 136.0;

#ifdef __OBJC__
static BOOL YTValidPlace(MKMapItem *place) {
    if (![place isKindOfClass:[MKMapItem class]])
        return NO;
    CLLocationCoordinate2D c;
#if YANTU_BASIC
    if (!place.placemark)
        return NO;
    c = place.placemark.coordinate;
#else
    if (!place.location)
        return NO;
    c = place.location.coordinate;
#endif
    return c.latitude >= -90 && c.latitude <= 90 && c.longitude >= -180 && c.longitude <= 180;
}
#endif
