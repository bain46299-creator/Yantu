#pragma once
typedef enum { YTOSM = 0, YTTomTom = 1, YTSatellite = 2, YTHybrid = 3 } YTLayer;
#ifdef __OBJC__
static NSDictionary *YTKeyQuery(void) {
    return @{
        (__bridge id)kSecClass : (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService : NSBundle.mainBundle.bundleIdentifier,
        (__bridge id)kSecAttrAccount : @"tomtom.map.display"
    };
}
static NSString *YTKey(void) {
    NSMutableDictionary *query = YTKeyQuery().mutableCopy;
    query[(__bridge id)kSecReturnData] = @YES;
    CFTypeRef result = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &result) != errSecSuccess)
        return nil;
    NSData *data = CFBridgingRelease(result);
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}
static BOOL YTSetKey(NSString *value) {
    NSDictionary *key = YTKeyQuery();
    if (!value.length) {
        OSStatus rc = SecItemDelete((__bridge CFDictionaryRef)key);
        return rc == errSecSuccess || rc == errSecItemNotFound;
    }
    NSDictionary *attrs = @{
        (__bridge id)kSecValueData : [value dataUsingEncoding:NSUTF8StringEncoding],
        (__bridge id)kSecAttrAccessible : (__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    };
    OSStatus rc = SecItemUpdate((__bridge CFDictionaryRef)key, (__bridge CFDictionaryRef)attrs);
    if (rc != errSecItemNotFound)
        return rc == errSecSuccess;
    NSMutableDictionary *add = key.mutableCopy;
    [add addEntriesFromDictionary:attrs];
    return SecItemAdd((__bridge CFDictionaryRef)add, NULL) == errSecSuccess;
}
static NSString *YTTile(YTLayer layer, NSString *key) {
    NSString *part = layer == YTTomTom ? @"basic/main/{z}/{x}/{y}.png" : @"sat/main/{z}/{x}/{y}.jpg";
    return [NSString stringWithFormat:@"https://api.tomtom.com/map/1/tile/%@?key=%@", part, key];
}
static NSString *YTTomStyle(YTLayer layer, NSString *key) {
    NSData *data = [YTStyle() dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableDictionary *style = [NSJSONSerialization JSONObjectWithData:data
                                                                 options:NSJSONReadingMutableContainers
                                                                   error:NULL];
    if (!style)
        return nil;
    NSMutableDictionary *sources = style[@"sources"];
    sources[@"tomtom"] = @{
        @"type" : @"raster",
        @"tiles" : @[ YTTile(layer, key) ],
        @"tileSize" : @256,
        @"maxzoom" : @19,
        @"attribution" : @"© TomTom"
    };
    NSMutableArray *layers = [NSMutableArray
        arrayWithObject:@{@"id" : @"tomtom-raster", @"type" : @"raster", @"source" : @"tomtom"}];
    if (layer == YTHybrid) {
        for (NSMutableDictionary *entry in style[@"layers"]) {
            if (![entry[@"type"] isEqual:@"symbol"])
                continue;
            entry[@"paint"][@"text-color"] = @"#ffffff";
            entry[@"paint"][@"text-halo-color"] = @"#313739";
            [layers addObject:entry];
        }
    } else
        [sources removeObjectForKey:@"osm"];
    style[@"layers"] = layers;
    NSData *json = [NSJSONSerialization dataWithJSONObject:style options:0 error:NULL];
    return [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
}
#endif
