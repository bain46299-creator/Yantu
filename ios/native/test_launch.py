"""Run the unsigned ARM64 code against deterministic substitutes for the Apple APIs.
This exercises this program's instructions and message dispatch only. It does not
provide UIKit, system dyld, networking, iOS code signing or a device runtime.
Requires lief and unicorn, with chained fixups enabled in the input Mach-O.
"""
import math
import re
import struct
import sys
from collections import defaultdict
from pathlib import Path
from zipfile import ZipFile
import plistlib
import lief
from unicorn import Uc, UC_ARCH_ARM64, UC_MODE_ARM, UC_HOOK_CODE
from unicorn.arm64_const import (UC_ARM64_REG_SP, UC_ARM64_REG_X0, UC_ARM64_REG_D0,
                                 UC_ARM64_REG_LR, UC_ARM64_REG_PC)

STUB = 0x20000000
STACK = 0x30000000
STOP = STUB + 0xf0000
CLASS_PREFIX = '_OBJC_CLASS_$_'


def encode(value):
    return struct.pack('<Q', value)


class Run:
    def __init__(self, binary, size, recovery, basic, reduce):
        self.center=(31.23,121.47)
        self.w, self.h = size
        self.recovery, self.basic, self.reduce = recovery, basic, reduce
        self.cpu = Uc(UC_ARCH_ARM64, UC_MODE_ARM)
        self.objects, self.stubs, self.props = {}, {}, defaultdict(dict)
        self.queue, self.calls, self.allocations = [], [], []
        self.root = self.window = self.delegate = self.region = None
        self.cpu.mem_map(STUB, 0x100000)
        self.cpu.mem_map(STACK, 0x100000)
        self.cpu.mem_map(0x40000000, 0x2000000)
        self.cpu.reg_write(UC_ARM64_REG_SP, STACK+0xff000)
        if hasattr(Run,'snapshot') and Run.snapshot[0] is binary:
            _,self.symbols,self.main,self.stubs,objects,segments=Run.snapshot
            self.objects=objects.copy()
            for start,content in segments:
                self.cpu.mem_map(start,len(content))
                self.cpu.mem_write(start,content)
            self.cpu.hook_add(UC_HOOK_CODE,self.handle,begin=STUB,end=STOP-1)
            return
        self.symbols = {s.name: s.value for s in binary.symbols if s.value}
        self.main = binary.entrypoint
        assert binary.has_dyld_chained_fixups
        for seg in binary.segments:
            if seg.name == '__PAGEZERO' or not seg.virtual_size:
                continue
            self.cpu.mem_map(seg.virtual_address, (seg.virtual_size+4095) & ~4095)
            self.cpu.mem_write(seg.virtual_address, bytes(seg.content))
        for r in binary.relocations:
            self.cpu.mem_write(r.address, encode(r.target))
        links = {}
        for b in binary.bindings:
            name = b.symbol.name
            if name not in links:
                address = STUB + 256*len(links)
                links[name] = address
                self.stubs[address] = name
                if name.startswith(CLASS_PREFIX):
                    self.objects[address] = '+' + name[len(CLASS_PREFIX):]
            self.cpu.mem_write(b.address, encode(links[name]+b.addend))
        for name, value in self.symbols.items():
            if name.startswith(CLASS_PREFIX):
                self.objects[value] = '+' + name[len(CLASS_PREFIX):]
        parts=[(seg.virtual_address,bytes(self.cpu.mem_read(seg.virtual_address,(seg.virtual_size+4095)&~4095))) for seg in binary.segments if seg.name!='__PAGEZERO' and seg.virtual_size]
        Run.snapshot=(binary,self.symbols,self.main,self.stubs,self.objects.copy(),parts)
        self.cpu.hook_add(UC_HOOK_CODE, self.handle, begin=STUB, end=STOP-1)

    def new(self, kind):
        obj = 0x40000000 + len(self.objects)*0x1000
        self.objects[obj] = kind
        self.allocations.append(kind)
        return obj

    def read(self, p):
        return struct.unpack('<Q', self.cpu.mem_read(p, 8))[0]

    def string(self, p):
        return bytes(self.cpu.mem_read(p, 128)).split(b'\0', 1)[0].decode()

    def floats(self, *values):
        for i, d in enumerate(values):
            self.cpu.reg_write(UC_ARM64_REG_D0+i, int.from_bytes(struct.pack('<d', d), 'little'))

    def f(self, i):
        return struct.unpack('<d', encode(self.cpu.reg_read(UC_ARM64_REG_D0+i)))[0]

    def execute(self, start, *args):
        for i, x in enumerate(args):
            self.cpu.reg_write(UC_ARM64_REG_X0+i, x)
        self.cpu.reg_write(UC_ARM64_REG_LR, STOP)
        try:
            self.cpu.emu_start(start, STOP, count=5000000)
            assert self.cpu.reg_read(UC_ARM64_REG_PC) == STOP, 'execution did not return'
        except Exception:
            print(hex(self.cpu.reg_read(UC_ARM64_REG_PC)), self.calls[-8:])
            raise

    def send(self, obj, selector, *args):
        name = self.objects[obj]
        method = self.symbols[f'-[{name} {selector}]']
        self.execute(method, obj, 0, *args)

    def objc(self, obj, sel, arg, extra, action):
        if not obj:
            self.floats(0, 0, 0, 0)
            return 0
        kind = self.objects.get(obj, 'constant')
        self.calls.append((kind, sel))
        m = ('+['+kind[1:] if kind.startswith('+') else '-['+kind) + ' ' + sel + ']'
        if m in self.symbols and not kind.lstrip('+').startswith('MLN'):
            self.cpu.reg_write(UC_ARM64_REG_PC, self.symbols[m])
            return None
        if sel=='selectedSegmentIndex' and kind=='BikeTab': return 4
        if sel=='state' and kind=='GestureInProgress':
            return 1
        if sel == 'credential' and self.props[obj].get('testCredential'):
            return self.props[obj]['testCredential']
        if sel == 'user' and kind == 'ASAuthorizationAppleIDCredential':
            return self.new('TestIdentifier')
        if sel == 'fullName':
            return 0
        if sel == 'length' and kind == 'TestIdentifier':
            return 8
        if sel == 'setPreferredConfiguration:':
            self.props[obj]['layer'] = self.objects[arg]
        if sel == 'removeFromSuperview':
            self.props[obj]['removed'] = True
        if sel == 'setRootViewController:':
            self.props[obj]['root'] = arg
        if sel == 'setAccessibilityLabel:':
            self.props[obj]['accessible'] = arg
        if sel == 'setTitle:forState:':
            self.props[obj]['title'] = arg
        if sel == 'addTarget:action:forControlEvents:':
            self.props[obj]['action'] = self.string(extra)
        if sel == 'setHidden:':
            self.props[obj]['hidden'] = bool(arg)
        if sel == 'initWithFrame:':
            self.props[obj]['frame'] = [self.f(i) for i in range(4)]
        if sel == 'class' or sel.startswith('init'):
            return obj
        if sel in ('setUserTrackingMode:animated:completionHandler:', 'setUserTrackingMode:animated:'):
            self.props[obj]['tracking']=arg
        if sel in ('setUserInteractionEnabled:', 'setScrollEnabled:', 'setZoomEnabled:', 'setPitchEnabled:'):
            self.props[obj][sel]=arg
        if sel == 'userTrackingMode':
            return self.props[obj].get('tracking',0)
        if sel in ('zoomLevel','pitch'):
            self.floats(16 if sel=='zoomLevel' else 0)
            return 0
        if sel in ('viewingDistance','centerCoordinateDistance','altitude','heading','direction'):
            self.floats(1400 if sel in ('viewingDistance','centerCoordinateDistance','altitude') else 0)
            return 0
        if sel == 'region':
            self.floats(*self.center,.02,.02)
            return 0
        if sel in ('coordinate','centerCoordinate'):
            self.floats(*self.center)
            return 0
        if sel == 'setSource:':
            self.source = arg
        if sel == 'setDestination:':
            self.destination = arg
        if sel == 'isKindOfClass:':
            return int(kind == self.objects.get(arg, '')[1:])
        if sel == 'setRootViewController:':
            self.root = arg
        if sel == 'makeKeyAndVisible':
            self.window = obj
        if sel == 'performSelector:withObject:afterDelay:':
            self.queue.append((self.f(0), obj, self.string(arg)))
        if sel == 'fileExistsAtPath:':
            return int(self.recovery)
        if sel in ('setVisibleCoordinateBounds:edgePadding:animated:completionHandler:','setRegion:animated:'):
            self.region = [self.f(i) for i in range(4)]
            assert self.region[2] > 0 and self.region[3] > 0
        if sel in ('bounds','frame') and 'frame' in self.props[obj]:
            x,y,w,h=self.props[obj]['frame']
            self.floats(x if sel=='frame' else 0,y if sel=='frame' else 0,w,h)
            return 0
        if sel in ('bounds','layoutFrame','frame'):
            self.floats(0, 0, self.w, self.h)
            return 0
        if sel == 'safeAreaInsets':
            self.floats(54, 0, 34, 0) if self.h > self.w else self.floats(0, 54, 21, 54)
            return 0
        if sel in ('layoutMargins','contentInset'):
            self.floats(8, 8, 8, 8)
            return 0
        if sel == 'setFrame:':
            frame = [self.f(i) for i in range(4)]
            self.props[obj]["frame"] = frame
            assert all(map(math.isfinite, frame)) and min(frame[2:]) >= 0, (kind, frame)
        if sel in ('addTarget:action:forControlEvents:',):
            assert '-[' + self.objects[arg]+' '+self.string(extra)+']' in self.symbols
        if sel=='length' and kind=='TestStyle': return 150
        if sel=='length' and kind=='constant':
            return 1
        if sel in ('count','length','boolForKey:', 'isEqualToString:', 'showsUserLocation',
                   'userTrackingMode', 'countByEnumeratingWithState:objects:count:',
                   'dataForKey:', 'authorizationStatus', 'presentedViewController'):
            return 0
        if sel == 'setText:':
            self.props[obj]['text'] = arg
        if sel == 'text':
            return self.props[obj].get('text',0)
        if sel.startswith(('add','set','remove','cancel','invalidate','start','resign')):
            return 0
        if sel == 'view':
            if 'view' not in self.props[obj]:
                self.props[obj]['view'] = self.new('UIView')
            return self.props[obj]['view']
        if sel in ('standardUserDefaults','defaultManager','buttonWithType:'):
            return self.new(kind.lstrip('+'))
        return self.new('SystemObject')

    def handle(self, cpu, pc, size, unused):
        func = self.stubs[pc]
        a, b, c, d, e = (cpu.reg_read(UC_ARM64_REG_X0+i) for i in range(5))
        out = 0
        if func == '_objc_msgSend':
            out = self.objc(a, self.string(b), c, d, e)
            if out is None:
                return
        elif func.startswith('_objc_msgSend$'):
            out = self.objc(a, func[14:], c, d, e)
            if out is None:
                return
        elif func == '_objc_msgSendSuper2':
            out = self.read(a)
        elif func == '_objc_opt_class':
            out = self.objc(a, 'class', 0, 0, 0)
        elif func == '_objc_opt_self':
            out = a
        elif func == '_objc_opt_isKindOfClass':
            out = self.objc(a, 'isKindOfClass:', b, 0, 0)
        elif func == '_objc_opt_respondsToSelector':
            out = 0
        elif func in ('_objc_alloc', '_objc_alloc_init', '_objc_allocWithZone', '_objc_opt_new'):
            out = self.new(self.objects[a].lstrip('+')) if a else 0
        elif func == '_SecItemCopyMatching':
            out = (-25300)&0xffffffff  # empty test keychain
        elif func in ('_SecItemDelete','_SecItemUpdate'):
            self.calls.append(('keychain-stub',func))
            out = 0
        elif func == '_NSStringFromClass':
            self.delegate = self.objects[a]
            out = a
        elif func == '_UIApplicationMain':
            assert self.delegate == '+YantuApplication' and d == self.symbols[CLASS_PREFIX+'YantuApplication']
            self.calls.append(('entry',func))
        elif func in ('_objc_storeStrong','_objc_initWeak','_objc_storeWeak'):
            cpu.mem_write(a, encode(b))
            out = b
        elif func == '_objc_setProperty_nonatomic_copy':
            cpu.mem_write(a+d, encode(c))
        elif func == '_objc_copyWeak':
            cpu.mem_write(a, encode(self.read(b)))
        elif func == '_objc_loadWeakRetained':
            out = self.read(a)
        elif re.match(r'_objc_(?:retain|release|autorelease|destroyWeak|unsafeClaim|claim)', func):
            out = a
        elif func.startswith('_CGRectGet'):
            self.floats(self.f({'MinX':0,'MinY':1,'Width':2,'Height':3}[func[10:]]))
        elif func == '_CLLocationCoordinate2DIsValid':
            out=int(abs(self.f(0))<=90 and abs(self.f(1))<=180)
        elif func == '_MKMapPointForCoordinate':
            lat, lon = self.f(0), self.f(1)
            self.floats((lon+180)/360*2**28, (1-math.asinh(math.tan(math.radians(lat)))/math.pi)/2*2**28)
        elif func in ('_UIAccessibilityIsReduceMotionEnabled','_UIAccessibilityIsReduceTransparencyEnabled'):
            out = int(self.reduce)
        else:
            raise RuntimeError('unhandled call '+func)
        cpu.reg_write(UC_ARM64_REG_X0, out)
        cpu.reg_write(UC_ARM64_REG_PC, cpu.reg_read(UC_ARM64_REG_LR))

    def latest(self, kind):
        return next(k for k in reversed(self.objects) if self.objects[k]==kind)

    def assert_layers(self):
        first=self.latest('MKMapView')
        assert self.allocations.count('MKMapView')==1
        self.props[first]['tracking']=2
        self.send(self.root,'ytObservePan:',self.new('GestureInProgress'))
        assert self.props[first]['tracking']==0
        self.send(self.root,'ytLocalSearchEnabled')
        assert self.cpu.reg_read(UC_ARM64_REG_X0)==1
        self.send(self.root,'ytBeginSearchForSlot:',0)
        field=self.latest('UITextField')
        self.props[field]['text']=self.new('TestIdentifier')
        self.send(self.root,'ytSearchNow')
        assert ('MKLocalSearch','startWithCompletionHandler:') in self.calls
        assert ('YTSearch','search:map:local:done:') not in self.calls
        self.send(self.root,'ytBrowse')
        assert ('MKLocalSearch','cancel') in self.calls
        for n in (2,3,0):
            self.send(self.root,'ytSetLocalLayer:',n)
            assert self.props[first]['setScrollEnabled:']==1 and not self.props[first].get('removed')
        self.send(self.root,'ytSetLocalLayer:',2)
        self.send(self.root,'ytLocalRendered:',first)
        self.send(self.root,'ytImageryTimeout:',first)
        assert self.props[first]['layer']=='MKImageryMapConfiguration'
        self.send(self.root,'ytSetLocalLayer:',3)
        self.send(self.root,'ytImageryTimeout:',first)
        assert self.props[first]['layer']=='MKStandardMapConfiguration'
        self.send(self.root,'ytDimension')
        assert ('MKMapView','setCamera:animated:') in self.calls
        self.center=(37.561,126.985)
        self.send(self.root,'ytEvaluateArea')
        assert self.props[first]['removed']
        main=self.latest('MLNMapView')
        self.send(self.root,'ytLocalSearchEnabled')
        assert self.cpu.reg_read(UC_ARM64_REG_X0)==0
        self.send(self.root,'ytStreet')
        assert 'MKLookAroundSceneRequest' not in self.allocations
        assert ('YTMapViewController','ytStreetOptions:message:') in self.calls
        assert ('YTMapViewController','presentViewController:animated:completion:') in self.calls
        self.center=(48.86,2.35)
        # No actual Apple, TomTom or MapLibre services run in this host test.
        for n, reason in ((2,4),(1,8),(3,256),(0,16),(2,32),(3,64),(0,128)):
            self.send(self.root,'ytApply:style:',n,self.new('TestStyle'))
            self.props[main]['tracking']=2
            self.send(self.root,'mapView:regionWillChangeWithReason:animated:',main,reason,0)
            assert self.props[main]['tracking']==0
            for sel in ('setScrollEnabled:','setZoomEnabled:','setUserInteractionEnabled:','setPitchEnabled:'):
                assert self.props[main][sel]==1
            assert self.allocations.count('MLNMapView')==1
        assert self.calls.count(('MLNMapView','setStyleJSON:'))>=4
        self.send(self.root,'ytDimension')
        assert ('MLNMapView','setCamera:animated:') in self.calls
        self.send(self.root,'ytStreet')
        req=self.latest('MKLookAroundSceneRequest')
        assert ('MKLookAroundSceneRequest','getSceneWithCompletionHandler:') in self.calls
        self.send(self.root,'ytStreetTimeout:',req)
        assert ('MKLookAroundSceneRequest','cancel') in self.calls
        assert self.calls.count(('YTMapViewController','ytStreetOptions:message:'))==2
        self.center=(30.17,120.26)
        self.send(self.root,'ytEvaluateArea')
        assert self.props[main]['removed'] and self.allocations.count('MKMapView')==2
        self.send(self.root,'ytSelectEngine:',1)
        self.center=(35.68,139.76)
        self.send(self.root,'ytEvaluateArea')
        assert self.allocations.count('MLNMapView')==1
        self.send(self.root,'ytSelectEngine:',0)
        assert self.allocations.count('MLNMapView')==2
        self.center=(31.23,121.47)
        self.send(self.root,'ytEvaluateArea')
        assert self.allocations.count('MKMapView')==3
        look_before=self.allocations.count('MKLookAroundSceneRequest')
        self.send(self.root,'ytStreet')
        assert self.allocations.count('MKLookAroundSceneRequest')==look_before
        assert self.calls.count(('YTMapViewController','ytStreetOptions:message:'))==3
        # Selecting overseas imagery without a TomTom key must never open a credential sheet.
        self.center=(40.714,-74.006)
        self.send(self.root,'ytEvaluateArea')
        prompts=self.calls.count(('YTMapViewController','presentViewController:animated:completion:'))
        self.send(self.root,'ytSwitch:',2)
        photo=self.latest('MKMapView')
        assert self.props[photo]['layer']=='MKImageryMapConfiguration'
        assert self.calls.count(('YTMapViewController','presentViewController:animated:completion:'))==prompts
        self.send(self.root,'ytImageryTimeout:',photo)
        assert self.props[photo]['removed']
        self.center=(31.23,121.47)
        self.send(self.root,'ytEvaluateArea')
        assert self.allocations.count('MKMapView')==5

    def assert_route_card(self):
        # Inspect actions and layout produced by the real compiled drawer, independent of GPS.
        session=self.latest('YTRouteSession')
        dest,origin=self.new('MKMapItem'),self.new('MKMapItem')
        self.send(session,'setDestination:',dest)
        self.send(session,'setWaiting:',1)
        self.floats(min(self.w-16,420))
        self.send(self.root,'ytDetail:')
        actions={data.get('action') for data in self.props.values()}
        assert {'ytOrigin','ytDestination','ytMode:','ytShare','ytUseMyLocation','ytCloseRoute'}<=actions
        assert 'ytRetry' not in actions
        self.send(session,'setWaiting:',0)
        self.send(session,'setPending:',self.new('YTDirections'))
        self.send(session,'setOrigin:',origin)
        self.floats(min(self.w-16,420))
        self.send(self.root,'ytDetail:')
        actions={data.get('action') for data in self.props.values()}
        assert 'ytReverse' in actions and 'ytRetry' not in actions
        self.send(session,'setPending:',0)
        self.floats(min(self.w-16,420))
        self.send(self.root,'ytDetail:')
        assert 'ytRetry' in {data.get('action') for data in self.props.values()}
        self.send(session,'setMode:',1<<20)
        self.floats(min(self.w-16,420))
        self.send(self.root,'ytDetail:')
        actions={data.get('action') for data in self.props.values()}
        assert 'ytBikePlan' in actions and 'ytBikeNavigate' not in actions
        self.send(session,'setOrigin:',0)
        self.floats(min(self.w-16,420))
        self.send(self.root,'ytDetail:')
        assert 'ytBikeNavigate' in {data.get('action') for data in self.props.values()}
        self.send(self.root,'ytModeIndex')
        assert self.cpu.reg_read(UC_ARM64_REG_X0)==4
        self.send(session,'setMode:',1)
        self.send(session,'setDestination:',0)

    def assert_account(self):
        assert not any(method=='performRequests' for _,method in self.calls)
        account=self.new('YTAccountSheet')
        self.send(account,'viewDidLoad')
        self.send(account,'viewDidLayoutSubviews')
        assert any(p.get('action')=='ytDiagnosis' for p in self.props.values())
        assert not any(method=='performRequests' for _,method in self.calls)
        self.send(account,'ytSignIn')
        self.send(account,'ytSignIn')
        controller=self.latest('ASAuthorizationController')
        assert self.calls.count(('ASAuthorizationController','performRequests'))==1
        self.send(account,'authorizationController:didCompleteWithError:',controller,self.new('NSError'))
        self.send(account,'ytSignIn')
        assert self.calls.count(('ASAuthorizationController','performRequests'))==2
        self.send(account,'authorizationController:didCompleteWithAuthorization:',self.latest('ASAuthorizationController'),self.new('ASAuthorization'))
        self.send(account,'ytSignIn')
        assert self.calls.count(('ASAuthorizationController','performRequests'))==3
        # This object never leaves the emulated process. The OS and real Apple login are not exercised.
        response=self.new('ASAuthorization')
        self.props[response]['testCredential']=self.new('ASAuthorizationAppleIDCredential')
        self.send(account,'authorizationController:didCompleteWithAuthorization:',self.latest('ASAuthorizationController'),response)
        assert ('keychain-stub','_SecItemUpdate') in self.calls
        self.send(account,'ytSignIn')
        assert self.calls.count(('ASAuthorizationController','performRequests'))==3
        self.send(account,'ytSignOut')
        self.send(account,'ytSignIn')
        pending=self.latest('ASAuthorizationController')
        self.send(account,'ytAuthTimeout:',pending)
        assert ('ASAuthorizationController','cancel') in self.calls
        self.send(account,'ytSignIn')
        assert self.calls.count(('ASAuthorizationController','performRequests'))==5
        assert ('keychain-stub','_SecItemDelete') in self.calls

    def check(self):
        self.execute(self.main, 1, 0)
        assert ('entry','_UIApplicationMain') in self.calls, self.calls[-12:]
        application = self.new('YantuApplication')
        self.send(application,'application:didFinishLaunchingWithOptions:', self.new('UIApplication'), 0)
        app = self.new('YantuScene')
        scene = self.new('UIWindowScene')
        self.send(app,'scene:willConnectToSession:options:',scene,0,0)
        assert self.root and self.window
        fallback = self.basic or self.recovery
        assert self.objects[self.root] == ('YTBasicController' if fallback else 'YTMapViewController')
        self.send(self.root,'viewDidLoad')
        self.send(self.root,'viewDidLayoutSubviews')
        self.send(self.root,'viewDidAppear:',0)
        for _, obj, selector in sorted(self.queue.copy()):
            self.send(obj, selector)
            self.send(self.root, 'viewDidLayoutSubviews')
        assert self.region and self.allocations.count('MLNMapView' if fallback else 'MKMapView') == 1
        assert not set(self.allocations) & {'CLLocationManager','AVSpeechSynthesizer','YTVoiceInput','YTDirections'}
        assert not any(sel in ('requestWhenInUseAuthorization','dataForKey:', 'startUpdatingLocation',
                               'startWithCompletionHandler:') for kind,sel in self.calls)
        if not fallback:
            assert ('YTMapViewController','ytLayoutSheet') in self.calls, self.calls[-12:]
            assert ('+UIGlassEffect','effectWithStyle:') in self.calls or self.reduce
            controls=[(self.objects[obj],data) for obj,data in self.props.items() if data.get('action')=='ytToggleSheet']
            assert len(controls)==1 and controls[0][0]=='UIControl'
            assert controls[0][1].get('accessible') and not controls[0][1].get('title')
            self.assert_layers()
            self.assert_route_card()
            self.assert_account()
            self.send(self.root, 'ytLocate')
            assert ('CLLocationManager','requestWhenInUseAuthorization') in self.calls, self.calls[-12:]
        self.send(app, 'sceneDidDisconnect:',scene)
        if not self.basic:
            # A fresh route session with no permission must allow manual route preview
            # without starting GPS or trying to guide from the synthetic origin.
            session = self.new('YTRouteSession')
            self.send(session, 'init')
            dest, origin = self.new('MKMapItem'), self.new('MKMapItem')
            self.calls.clear()
            self.send(session, 'preview:mode:', dest, 1)
            assert not any(sel in ('requestWhenInUseAuthorization','calculate:') for _,sel in self.calls)
            self.send(session,'setOrigin:', origin)
            self.send(session,'preview:mode:',dest,1)
            self.send(self.latest('YTDirections'),'source')
            assert self.cpu.reg_read(UC_ARM64_REG_X0)==origin
            self.send(self.latest('YTDirections'),'destination')
            assert self.cpu.reg_read(UC_ARM64_REG_X0)==dest
            assert ('YTDirections','calculate:') in self.calls
            assert ('MKDirections','calculateDirectionsWithCompletionHandler:') in self.calls
            assert ('MKDirectionsRequest','setRequestsAlternateRoutes:') in self.calls
            pending=self.latest('YTDirections')
            self.send(session,'preview:mode:',dest,1<<20)
            assert ('MKDirections','cancel') in self.calls
            self.send(session,'pending')
            assert self.cpu.reg_read(UC_ARM64_REG_X0)==0
            self.send(session,'ytTimeout:',pending)
            self.send(session,'calculate')
            assert self.calls.count(('YTDirections','calculate:'))==1
            assert not any(name.startswith('openURL:') for _,name in self.calls)
            self.send(session,'preview:mode:',dest,1)
            old=self.latest('YTDirections')
            self.send(session,'preview:mode:',dest,2)
            current=self.latest('YTDirections')
            assert old!=current
            self.send(session,'ytTimeout:',old)
            self.send(session,'pending')
            assert self.cpu.reg_read(UC_ARM64_REG_X0)==current
            self.send(session,'ytTimeout:',current)
            self.send(session,'pending')
            assert self.cpu.reg_read(UC_ARM64_REG_X0)==0
            self.send(session, 'setRoute:', self.new('YTPath'))
            self.send(session, 'start')
            assert not any(sel in ('startUpdatingLocation','requestWhenInUseAuthorization','setAllowsBackgroundLocationUpdates:') for _,sel in self.calls)
            self.send(session, 'clear')


def verify(path):
    with ZipFile(path) as z:
        plist = next(p for p in z.namelist() if p.endswith('.app/Info.plist'))
        name = plistlib.loads(z.read(plist))['CFBundleExecutable']
        container = lief.MachO.parse(z.read(plist.rsplit('/',1)[0]+'/'+name))
    basic = name == 'YantuBasic'
    binary=container.at(0)
    cases = 0
    for size in [(375,667), (393,852), (430,932), (852,393)]:
        for recovery in ([False] if basic else [False,True]):
            for reduce in [False,True]:
                Run(binary,size,recovery,basic,reduce).check()
                cases += 1
    print(name, cases, 'ARM64 control-flow cases passed with simulated services')


if __name__ == '__main__':
    for path in sys.argv[1:]:
        verify(Path(path))
