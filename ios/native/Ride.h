#pragma once
#include <stdio.h>
#include <stdbool.h>
#include <math.h>

// This choice is an external handoff. Never pass it to MKDirections or Valhalla.
#define YTElectricMode (1UL << 20)
static inline bool YTPointInRange(double lat, double lon) {
    return isfinite(lat) && isfinite(lon) && fabs(lat) <= 90. && fabs(lon) <= 180.;
}
// https://lbs.amap.com/api/amap-mobile/guide/ios/route
// https://lbs.amap.com/api/amap-mobile/guide/ios/ride-navi
// The app stores unshifted coordinates. Ask Amap to perform its own coordinate conversion.
// Never send names, account information, or the user's live coordinates to the URL.
static inline bool YTBuildRideURL(char *out, size_t cap, bool navigate, bool customOrigin, double fromLat,
                                  double fromLon, double toLat, double toLon) {
    if (!out || !cap)
        return false;
    out[0] = 0;
    if (!YTPointInRange(toLat, toLon) || (customOrigin && (!YTPointInRange(fromLat, fromLon) || navigate)))
        return false;
    int n;
    if (navigate)
        n = snprintf(out, cap,
                     "amapuri://"
                     "openFeature?featureName=OnRideNavi&rideType=elebike&sourceApplication=Yantu&dev=1&"
                     "lat=%.7f&lon=%.7f",
                     toLat, toLon);
    else if (customOrigin)
        n = snprintf(out, cap,
                     "iosamap://"
                     "path?sourceApplication=Yantu&t=3&rideType=elebike&dev=1&dlat=%.7f&dlon=%.7f&slat=%."
                     "7f&slon=%.7f",
                     toLat, toLon, fromLat, fromLon);
    else
        n = snprintf(
            out, cap,
            "iosamap://path?sourceApplication=Yantu&t=3&rideType=elebike&dev=1&dlat=%.7f&dlon=%.7f", toLat,
            toLon);
    if (n <= 0 || (size_t)n >= cap) {
        out[0] = 0;
        return false;
    }
    return true;
}

// Universal/web fallback when the Amap app scheme cannot be opened on the device.
static inline bool YTBuildRideWebURL(char *out, size_t cap, bool customOrigin, double fromLat,
                                     double fromLon, double toLat, double toLon) {
    if (!out || !cap)
        return false;
    out[0] = 0;
    if (!YTPointInRange(toLat, toLon) || (customOrigin && !YTPointInRange(fromLat, fromLon)))
        return false;
    int n;
    if (customOrigin)
        n = snprintf(out, cap,
                     "https://uri.amap.com/navigation?from=%.7f,%.7f&to=%.7f,%.7f&mode=ride&"
                     "coordinate=wgs84&src=Yantu&callnative=1",
                     fromLon, fromLat, toLon, toLat);
    else
        n = snprintf(out, cap,
                     "https://uri.amap.com/navigation?to=%.7f,%.7f&mode=ride&"
                     "coordinate=wgs84&src=Yantu&callnative=1",
                     toLon, toLat);
    if (n <= 0 || (size_t)n >= cap) {
        out[0] = 0;
        return false;
    }
    return true;
}

// Baidu Maps riding handoff fallback when Baidu Maps is installed on the device.
static inline bool YTBuildBaiduRideURL(char *out, size_t cap, bool navigate, bool customOrigin,
                                       double fromLat, double fromLon, double toLat, double toLon) {
    if (!out || !cap)
        return false;
    out[0] = 0;
    if (!YTPointInRange(toLat, toLon) || (customOrigin && (!YTPointInRange(fromLat, fromLon) || navigate)))
        return false;
    int n;
    if (navigate)
        n = snprintf(out, cap,
                     "baidumap://map/ridenavi?destination=%.7f,%.7f&coord_type=wgs84&"
                     "src=ios.yantu.localmap",
                     toLat, toLon);
    else if (customOrigin)
        n = snprintf(out, cap,
                     "baidumap://map/direction?origin=%.7f,%.7f&destination=%.7f,%.7f&"
                     "coord_type=wgs84&mode=riding&src=ios.yantu.localmap",
                     fromLat, fromLon, toLat, toLon);
    else
        n = snprintf(out, cap,
                     "baidumap://map/direction?destination=%.7f,%.7f&coord_type=wgs84&"
                     "mode=riding&src=ios.yantu.localmap",
                     toLat, toLon);
    if (n <= 0 || (size_t)n >= cap) {
        out[0] = 0;
        return false;
    }
    return true;
}

// Avoid a meaningless intercontinental directions request when browsing from the mainland.
// This only suppresses automatic requests. A manual request remains possible.
static inline bool YTRemotePreview(double lat1, double lon1, double lat2, double lon2) {
    if (!YTPointInRange(lat1, lon1) || !YTPointInRange(lat2, lon2))
        return false;
    const double rad = 0.017453292519943295;
    double s = sin((lat2 - lat1) * rad / 2), t = sin((lon2 - lon1) * rad / 2);
    double a = s * s + cos(lat1 * rad) * cos(lat2 * rad) * t * t;
    return a > 0.093; // about 4,000 km great-circle distance
}
