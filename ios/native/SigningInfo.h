#pragma once
#include <stdint.h>
#include <stddef.h>

// Read only the public XML entitlement slot of this app's thin arm64 executable.
// A missing or DER-only slot is inconclusive. No signature or trust validation.
static uint32_t YTLittle32(const uint8_t *v) {
    return (uint32_t)v[0] | (uint32_t)v[1] << 8 | (uint32_t)v[2] << 16 | (uint32_t)v[3] << 24;
}
static uint32_t YTBig32(const uint8_t *v) {
    return (uint32_t)v[3] | (uint32_t)v[2] << 8 | (uint32_t)v[1] << 16 | (uint32_t)v[0] << 24;
}
static const uint8_t *YTEntitlementXML(const uint8_t *file, size_t size, size_t *length) {
    *length = 0;
    if (!file || size < 32 || YTLittle32(file) != 0xfeedfacf)
        return NULL;
    size_t limit = YTLittle32(file + 20), count = YTLittle32(file + 16);
    if (limit > size - 32 || count > limit / 8)
        return NULL;
    const uint8_t *cmd = file + 32;
    for (size_t n = 0; n < count && limit >= 8; ++n) {
        size_t len = YTLittle32(cmd + 4);
        if (len < 8 || len > limit)
            return NULL;
        if (YTLittle32(cmd) == 0x1d && len >= 16) {
            size_t offset = YTLittle32(cmd + 8), bytes = YTLittle32(cmd + 12);
            if (offset > size || bytes > size - offset || bytes < 12)
                return NULL;
            const uint8_t *blob = file + offset;
            size_t end = YTBig32(blob + 4), slots = YTBig32(blob + 8);
            if (YTBig32(blob) != 0xfade0cc0 || end < 12 || end > bytes || slots > (end - 12) / 8)
                return NULL;
            for (size_t i = 0; i < slots; ++i) {
                const uint8_t *slot = blob + 12 + i * 8;
                if (YTBig32(slot) != 5)
                    continue;
                size_t off = YTBig32(slot + 4);
                if (off > end - 8 || YTBig32(blob + off) != 0xfade7171)
                    return NULL;
                size_t lengthWithHeader = YTBig32(blob + off + 4);
                if (lengthWithHeader <= 8 || lengthWithHeader > end - off || lengthWithHeader > 1048576)
                    return NULL;
                *length = lengthWithHeader - 8;
                return blob + off + 8;
            }
            return NULL;
        }
        cmd += len;
        limit -= len;
    }
    return NULL;
}
