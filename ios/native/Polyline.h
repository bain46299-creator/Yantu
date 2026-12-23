#pragma once
#include <stdint.h>
#include <stddef.h>
// Valhalla returns polyline6. Reject truncated, out-of-range and oversized deltas.
static inline int YTDelta(const unsigned char **it, const unsigned char *end, int64_t *value) {
    uint64_t v = 0;
    for (unsigned shift = 0; shift <= 30 && *it < end; shift += 5) {
        unsigned c = *(*it)++;
        if (c < 63 || c > 126)
            return 0;
        c -= 63;
        v |= (uint64_t)(c & 31) << shift;
        if (!(c & 32)) {
            *value = (v & 1) ? -1 - (int64_t)(v >> 1) : (int64_t)(v >> 1);
            return 1;
        }
    }
    return 0;
}
static inline int YTNextPoint(const unsigned char **it, const unsigned char *end, int64_t *lat,
                              int64_t *lon) {
    int64_t dy, dx;
    if (!YTDelta(it, end, &dy) || !YTDelta(it, end, &dx))
        return 0;
    *lat += dy;
    *lon += dx;
    return *lat >= -90000000 && *lat <= 90000000 && *lon >= -180000000 && *lon <= 180000000;
}
