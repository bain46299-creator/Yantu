"""Supplemental arm64 handoff checks. Intercepts URLs in memory. Does not launch any app."""
import struct
import sys
from pathlib import Path
from urllib.parse import urlsplit, parse_qs
import test_launch as base

class RideRun(base.Run):
    def handle(self,cpu,pc,size,unused):
        func=self.stubs[pc]
        if func=='_snprintf':
            dst,cap,fmt=[cpu.reg_read(base.UC_ARM64_REG_X0+i) for i in range(3)]
            pattern=bytes(cpu.mem_read(fmt,300)).split(b'\0',1)[0].decode('ascii')
            assert cap==360 and any(k in pattern for k in ('rideType=elebike','uri.amap.com/navigation','baidumap://'))
            count=pattern.count('%.7f')
            assert count in (2,4)
            args=struct.unpack('<'+'d'*count,cpu.mem_read(cpu.reg_read(base.UC_ARM64_REG_SP),8*count))
            data=(pattern%args).encode('ascii')
            assert len(data)<cap
            cpu.mem_write(dst,data+b'\0')
            cpu.reg_write(base.UC_ARM64_REG_X0,len(data))
            cpu.reg_write(base.UC_ARM64_REG_PC,cpu.reg_read(base.UC_ARM64_REG_LR))
            return
        if func=='_MKCoordinateRegionMakeWithDistance':
            self.floats(self.f(0),self.f(1),.015,.015)
            cpu.reg_write(base.UC_ARM64_REG_PC,cpu.reg_read(base.UC_ARM64_REG_LR))
            return
        super().handle(cpu,pc,size,unused)

    def objc(self,obj,sel,arg,extra,action):
        if obj and sel=='stringWithUTF8String:':
            data=bytes(self.cpu.mem_read(arg,360)).split(b'\0',1)[0].decode()
            ref=self.new('NSString')
            self.props[ref]['url']=data
            return ref
        if obj and sel=='URLWithString:' and 'url' in self.props[arg]:
            ref=self.new('NSURL')
            self.props[ref]['url']=self.props[arg]['url']
            return ref
        if obj and sel=='openURL:options:completionHandler:':
            self.links.append(self.props[arg]['url'])
            return 0
        return super().objc(obj,sel,arg,extra,action)

    def assert_route_card(self):
        self.links=[]
        super().assert_route_card()
        session=self.latest('YTRouteSession')
        dest=self.new('MKMapItem')
        self.send(session,'setDestination:',dest)
        self.send(self.root,'ytMode:',self.new('BikeTab'))
        self.send(session,'mode')
        assert self.cpu.reg_read(base.UC_ARM64_REG_X0)==1<<20
        assert not self.links
        self.send(self.root,'ytBikePlan')
        self.send(self.root,'ytBikeNavigate')
        self.send(self.root,'ytBikeWeb')
        self.send(session,'setOrigin:',self.new('MKMapItem'))
        self.send(self.root,'ytBikePlan')
        self.send(self.root,'ytBikeNavigate')
        self.send(self.root,'ytBikeWeb')
        assert len(self.links)==5
        for i,url in enumerate(self.links):
            parsed=urlsplit(url)
            params=parse_qs(parsed.query)
            if i in (2,4):
                assert parsed.scheme=='https' and parsed.netloc=='uri.amap.com' and parsed.path=='/navigation'
                assert params['mode']==['ride'] and params['coordinate']==['wgs84'] and params['callnative']==['1']
                assert ('from' in params)==(i==4)
                lon,lat=[float(x) for x in params['to'][0].split(',')]
                assert lat==self.center[0] and lon==self.center[1]
                continue
            assert params['dev']==['1'] and params['rideType']==['elebike']
            if i==1:
                assert parsed.scheme=='amapuri' and params['featureName']==['OnRideNavi']
                assert float(params['lat'][0])==self.center[0] and float(params['lon'][0])==self.center[1]
            else:
                assert parsed.scheme=='iosamap' and parsed.netloc=='path' and params['t']==['3']
                assert ('slat' in params)==(i==3) and ('slon' in params)==(i==3)
                assert float(params['dlat'][0])==self.center[0] and float(params['dlon'][0])==self.center[1]
        # Verify unavailable alert presents cleanly and cycling fallback switches to cycling mode.
        self.send(self.root,'ytBikeUnavailable')
        self.send(self.root,'ytBikeFallbackCycling')
        self.send(session,'mode')
        assert self.cpu.reg_read(base.UC_ARM64_REG_X0)==8
        self.send(self.root,'ytMode:',self.new('BikeTab'))
        self.center=(40.714,-74.006)
        self.send(self.root,'ytBikePlan')
        assert len(self.links)==5
        self.center=(31.23,121.47)
        self.send(session,'clear')
        print('Verified real tab dispatch, plan, navigation, web/cycling fallbacks, manual start and out-of-area guard')

if __name__=='__main__':
    base.Run=RideRun
    for arg in sys.argv[1:]:
        base.verify(Path(arg))
