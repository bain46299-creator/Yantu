#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include <math.h>
typedef struct {
    int32_t x, y;
} YTVertex;
#include "ServiceAreas.inc"
// x is longitude. Rings are delimited by {0,0}. Never used to draw a boundary on a map.
static inline bool YTRingHit(const YTVertex *points, size_t count, double lat, double lon) {
    double x = lon * 1000000, y = lat * 1000000;
    bool inside = false;
    size_t start = 0;
    for (size_t i = 0; i < count; i++) {
        if (!points[i].x) {
            start = i + 1;
            continue;
        }
        YTVertex a = points[i];
        YTVertex b = i + 1 < count && points[i + 1].x ? points[i + 1] : points[start];
        if ((a.y > y) != (b.y > y) && x < a.x + (y - a.y) * (b.x - a.x) / (b.y - a.y))
            inside = !inside;
    }
    return inside;
}
static inline bool YTMainland(double lat, double lon) {
    return lat >= 15 && lat <= 54 && lon >= 73 && lon <= 135 &&
           YTRingHit(YTChinaEdges, sizeof(YTChinaEdges) / sizeof(YTVertex), lat, lon);
}
static inline bool YTKorea(double lat, double lon) {
    return lat >= 33 && lat <= 39 && lon >= 124 && lon <= 132 &&
           YTRingHit(YTKoreaEdges, sizeof(YTKoreaEdges) / sizeof(YTVertex), lat, lon);
}
typedef enum { YTAutomatic = 0, YTSystemOnly = 1, YTWorldOnly = 2 } YTMode;
static inline bool YTUseLocal(YTMode mode, double lat, double lon) {
    return mode == YTSystemOnly || (mode == YTAutomatic && YTMainland(lat, lon));
}
static inline bool YTLocalRoute(double a, double b, double c, double d) {
    // Keep cross-region requests on the system provider if either endpoint is in the mainland.
    return YTMainland(a, b) || YTMainland(c, d);
}
