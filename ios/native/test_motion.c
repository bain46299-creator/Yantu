#include <stdio.h>
#include <math.h>
#include <assert.h>
#include "SigningInfo.h"
#include "Motion.h"
#include "Ride.h"
#include "MapProbe.h"
#include <string.h>
#include "Coverage.h"
#include "ServiceAreas.h"
#include "Layers.h"
#include "Polyline.h"

static void animate(int hz, double out[60]) {
    double y = 61, speed = 810;
    for (int i = 0; i < hz; i++) {
        YSpring(&y, &speed, 363, 1. / hz, .82);
        assert(isfinite(y) && y > 60 && y < 375);
        if ((i + 1) % (hz / 60) == 0)
            out[(i + 1) / (hz / 60) - 1] = y;
    }
    assert(fabs(y - 363) < .01);
}

int main(void) {
    { double lat,lon;
    for(int i=0;i<5;i++) {
        assert(YTStreetSample(i,40.714,-74.006,&lat,&lon));
        double distance=hypot(lat-40.714,(lon+74.006)*.758)*111320;
        assert(i ? distance>35.8 && distance<36.2 : distance==0);
    }
    assert(!YTStreetSample(5,40.714,-74.006,&lat,&lon));
    assert(YTStreetSample(3,50.,179.9999,&lat,&lon) && lon<0 && lon>=-180.);
    assert(!YTStreetSample(1,90.,10.,&lat,&lon));
    assert(!YTStreetSample(0,NAN,10.,&lat,&lon));
    puts("Street search distances, retry limit and boundary checks passed");
    }
    char url[360];
    assert(YTBuildRideURL(url,sizeof(url),true,false,30.17,120.26,30.25,120.20));
    assert(!strcmp(url,"amapuri://openFeature?featureName=OnRideNavi&rideType=elebike&sourceApplication=Yantu&dev=1&lat=30.2500000&lon=120.2000000"));
    assert(YTBuildRideURL(url,sizeof(url),false,false,0,0,30.25,120.20));
    assert(strstr(url,"iosamap://path?") && strstr(url,"t=3&rideType=elebike") && !strstr(url,"slat="));
    assert(YTBuildRideURL(url,sizeof(url),false,true,30.17,120.26,30.25,120.20));
    assert(strstr(url,"&slat=30.1700000&slon=120.2600000"));
    assert(!YTBuildRideURL(url,sizeof(url),true,true,30.17,120.26,30.25,120.20));
    assert(!YTBuildRideURL(url,sizeof(url),true,false,0,0,NAN,120));
    assert(!YTBuildRideURL(url,12,false,false,0,0,30.25,120.20) && !url[0]);
    assert(YTBuildRideWebURL(url,sizeof(url),false,0,0,30.25,120.20));
    assert(!strcmp(url,"https://uri.amap.com/navigation?to=120.2000000,30.2500000&mode=ride&coordinate=wgs84&src=Yantu&callnative=1"));
    assert(YTBuildRideWebURL(url,sizeof(url),true,30.17,120.26,30.25,120.20));
    assert(!strcmp(url,"https://uri.amap.com/navigation?from=120.2600000,30.1700000&to=120.2000000,30.2500000&mode=ride&coordinate=wgs84&src=Yantu&callnative=1"));
    assert(!YTBuildRideWebURL(url,sizeof(url),true,NAN,120.26,30.25,120.20));
    assert(!YTBuildRideWebURL(url,20,false,0,0,30.25,120.20) && !url[0]);
    assert(YTBuildBaiduRideURL(url,sizeof(url),true,false,0,0,30.25,120.20));
    assert(!strcmp(url,"baidumap://map/ridenavi?destination=30.2500000,120.2000000&coord_type=wgs84&src=ios.yantu.localmap"));
    assert(YTBuildBaiduRideURL(url,sizeof(url),false,true,30.17,120.26,30.25,120.20));
    assert(strstr(url,"baidumap://map/direction?origin=30.1700000,120.2600000&destination=30.2500000,120.2000000&coord_type=wgs84&mode=riding"));
    assert(!YTBuildBaiduRideURL(url,sizeof(url),true,true,30.17,120.26,30.25,120.20));
    assert(YTRemotePreview(30.2,120.2,40.714,-74.006));
    assert(!YTRemotePreview(31.23,121.47,30.17,120.26));
    assert(!YTRemotePreview(0,179.98,0,-179.99));
    puts("E-bike navigation, custom origin, bounds and distant preview passed");
    // A fixture with one XML entitlement slot and every possible truncated prefix.
    uint8_t file[80] = {0xcf,0xfa,0xed,0xfe,[16]=1,[20]=16,[32]=0x1d,[36]=16,[40]=48,[44]=32,
                        [48]=0xfa,0xde,0x0c,0xc0,[55]=32,[59]=1,[63]=5,[67]=20,
                        [68]=0xfa,0xde,0x71,0x71,[75]=12,'<','p','/','>'};
    size_t length = 0;
    for (size_t n=0; n<sizeof(file); ++n)
        assert(!YTEntitlementXML(file,n,&length) && !length);
    assert(YTEntitlementXML(file,sizeof(file),&length)==file+76 && length==4);
    file[63] = 7;
    assert(!YTEntitlementXML(file,sizeof(file),&length) && !length);
    file[63] = 5;
    file[67] = 31;
    assert(!YTEntitlementXML(file,sizeof(file),&length) && !length);
    puts("Local signing metadata reader passed");
    assert(YTOSM!=YTTomTom && YTSatellite!=YTHybrid);
    int64_t lat=0,lon=0;
    const unsigned char path[]="urae|A_o`kC?dA";
    const unsigned char *it=path,*end=path+sizeof(path)-1;
    assert(YTNextPoint(&it,end,&lat,&lon));
    assert(lat>48850000 && lat<48870000 && lon>2290000 && lon<2300000);
    assert(YTNextPoint(&it,end,&lat,&lon) && it==end);
    assert(!YTNextPoint(&it,end,&lat,&lon));
    const unsigned char broken[]={126,126};
    it=broken;
    assert(!YTNextPoint(&it,broken+2,&lat,&lon));
    lat=91000000;
    it=path;
    assert(!YTNextPoint(&it,end,&lat,&lon));
    // Camera and search-region coverage, not availability of online place or route results.
    const double city[][2] = {{39.9042, 116.4074}, {31.2304, 121.4737}, {30.2741, 120.1551},
                              {23.1291, 113.2644}, {22.5431, 114.0579}, {30.5728, 104.0668},
                              {29.652, 91.172},    {43.8256, 87.6168},  {39.47, 75.99},
                              {52.97, 122.54},     {48.36, 134.30},     {18.25, 109.51},
                              {22.32, 114.17},     {22.20, 113.55},     {25.03, 121.56},
                              {30.59, 114.30},     {45.80, 126.53},     {36.06, 103.83}};
    for (unsigned i = 0; i < sizeof(city) / sizeof(city[0]); i++) {
        assert(city[i][0] > YTSouth && city[i][0] < YTNorth);
        assert(city[i][1] > YTWest && city[i][1] < YTEast);
    }
    for (size_t i=0;i<sizeof(city)/sizeof(city[0]);i++) {
        bool expected = i<12 || i>=15;
        if (YTMainland(city[i][0],city[i][1])!=expected) fprintf(stderr,"Bad index %zu\n",i);
        assert(YTUseLocal(YTAutomatic,city[i][0],city[i][1])==expected);
    }
    const double overseas[][2] = {{37.561,126.985},{35.18,129.07},{35.68,139.76},{48.86,2.35},
        {47.92,106.92},{21.03,105.85},{43.11,131.89},{28.61,77.21},{1.35,103.8},{3.14,101.69},
        {40.71,-74.0},{-33.87,151.21},{22.29,114.17},{25.03,121.56},{22.19,113.54}};
    for (size_t i=0;i<sizeof(overseas)/sizeof(overseas[0]);i++) {
        assert(!YTUseLocal(YTAutomatic,overseas[i][0],overseas[i][1]));
        assert(YTUseLocal(YTSystemOnly,overseas[i][0],overseas[i][1]));
        assert(YTKorea(overseas[i][0],overseas[i][1])==(i<2));
    }
    assert(YTUseLocal(YTAutomatic,30.17,120.26));
    assert(YTUseLocal(YTAutomatic,22.54,114.06));
    assert(YTUseLocal(YTAutomatic,22.27,113.57));
    assert(YTKorea(34.715521197443486,127.7721289043966));
    assert(!YTKorea(37.52193016358852,126.53554526403497));
    assert(YTKorea(34.804813974808496,126.64812007677808));
    assert(!YTUseLocal(YTWorldOnly,30.17,120.26));
    assert(YTLocalRoute(30.17,120.26,31.23,121.47));
    assert(!YTLocalRoute(37.56,126.98,35.18,129.07));
    assert(YTLocalRoute(30.17,120.26,37.56,126.98));
    assert(!YTMainland(NAN,120) && !YTMainland(30,INFINITY));
    puts("Automatic, manual and Korea street-view selection passed");
    puts("18 sample locations inside nationwide camera and search region");
    assert(!YFresh(INFINITY, 0) && !YFresh(NAN, 0) && !YFresh(2, NAN));
    double a[60], b[60], delta = 0;
    animate(60, a);
    animate(120, b);
    for (int i = 0; i < 60; i++)
        delta = fmax(delta, fabs(a[i] - b[i]));
    printf("60/120 Hz max difference at shared timestamps: %.3f pt\n", delta);
    assert(delta < 1.0);
    assert(YSnap(98, 1300, 61, 363, 615) == 363);
    assert(YSnap(333, -2000, 61, 363, 615) == 61);
    assert(YSnap(320, 1450, 61, 363, 615) == 615);
    assert(YResistance(600, 61, 615) == 600);
    assert(YResistance(-30, 61, 615) > 0 && YResistance(800, 61, 615) < 700);
    assert(YFresh(5, 0) && !YFresh(-1, 0) && !YFresh(2, 19) && !YFresh(2, -30));
    YMatch m = {0, 1e9, 1e9};
    YConsider(&m, 32, 4, 100, 0, 100, 0, 24);
    assert(m.along == 32 && m.gap == 4);
    YConsider(&m, 32, -1, 100, 0, 100, 500, 24);
    assert(m.along == 32);
    m = (YMatch){0, 1e9, 1e9};
    YConsider(&m, 5, -40, 0, -100, 100, 140, 160);
    assert(m.gap == 5 && m.along == 180);
    m = (YMatch){0, 1e9, 1e9};
    YConsider(&m, 110, 68, 100, 0, 100, 0, 95);
    assert(m.gap > 65 && m.along == 100);
    puts("Spring, velocity projection, stale/invalid fixes and segment matching passed");
}
