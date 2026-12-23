#pragma once
#include <stdbool.h>
#include <math.h>
// Search one small block around the selected coordinate only when the provider
// has no scene at the original coordinate. Never turn network errors into retries.
static inline bool YTStreetSample(int attempt, double latitude, double longitude, double *lat,
                                  double *lon) {
    if (attempt < 0 || attempt > 4 || !isfinite(latitude) || !isfinite(longitude) || fabs(latitude) > 90 ||
        fabs(longitude) > 180)
        return false;
    *lat = latitude;
    *lon = longitude;
    if (!attempt)
        return true;
    if (fabs(latitude) > 85)
        return false;
    const double delta = 36. / 111320.;
    if (attempt == 1 || attempt == 2)
        *lat += attempt == 1 ? delta : -delta;
    else {
        *lon += (attempt == 3 ? delta : -delta) / cos(latitude * 0.017453292519943295);
        if (*lon > 180.)
            *lon -= 360.;
        if (*lon < -180.)
            *lon += 360.;
    }
    return true;
}
