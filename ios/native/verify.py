"""Check the unsigned archive, the launch configuration and device Mach-O plus host calculations."""
import hashlib
import os
import plistlib
import struct
import subprocess
from zipfile import ZipFile
from package import HERE, settings, variant

def check(target):
    name, build, app, archive = settings(target)
    basic = target == 'basic'
    car = target == 'carplay'
    prefix = 'Payload/' + name + '.app/'
    with ZipFile(archive) as f:
        assert f.testzip() is None
        assert {prefix+x for x in
            [name, 'Info.plist', 'AppIcon60x60@2x.png', 'AppIcon60x60@3x.png','Mapbox.bundle/Assets.car','World.json','MapLibre-LICENSE.txt']} <= set(f.namelist())
        assert all(n.startswith(prefix) and '..' not in n for n in f.namelist())
        import json
        style=json.loads(f.read(prefix+'World.json'))
        assert style['sources']['osm']['url']=='https://tiles.openfreemap.org/planet'
        assert any(l['type']=='fill-extrusion' for l in style['layers'])
        info = plistlib.loads(f.read(prefix+'Info.plist'))
        assert info['CFBundleExecutable'] == name and info['CFBundleVersion'] == '25'
        assert info['MinimumOSVersion'] == ('16.4' if basic else '26.0')
        assert info['CADisableMinimumFrameDurationOnPhone']
        for key in ('NSLocationWhenInUseUsageDescription','NSSpeechRecognitionUsageDescription',
                    'NSMicrophoneUsageDescription','NSLocationTemporaryUsageDescriptionDictionary'):
            assert bool(info.get(key)) == (not basic)
        assert ('location' in info.get('UIBackgroundModes',[])) == (not basic)
        if not basic:
            assert {'iosamap', 'amapuri', 'baidumap'} <= set(info.get('LSApplicationQueriesSchemes', []))
        manifest = info['UIApplicationSceneManifest']
        assert manifest['UIApplicationSupportsMultipleScenes'] == car
        scenes = manifest['UISceneConfigurations']
        assert scenes['UIWindowSceneSessionRoleApplication'][0]['UISceneDelegateClassName'] == 'YantuScene'
        assert len(scenes) == (2 if car else 1)
        if car:
            assert scenes['CPTemplateApplicationSceneSessionRoleApplication'][0]['UISceneDelegateClassName'] == 'YantuCar'
            assert plistlib.loads((HERE/'CarPlay.entitlements').read_bytes())['com.apple.developer.carplay-maps']
        assert f.getinfo(prefix+name).external_attr>>16 & 0o111
        code = f.read(prefix+name)
        assert code == (app/name).read_bytes()
        for scale in (2,3):
            icon = f.read(prefix+f'AppIcon60x60@{scale}x.png')
            assert struct.unpack_from('>II',icon,16) == (60*scale,60*scale)
    magic,cpu,_,kind,count,size,flags,_ = struct.unpack_from('<8I',code)
    assert (magic,cpu,kind)==(0xfeedfacf,0x100000c,2)
    assert flags & 0x200000 and flags & 0x80
    pos = 32
    libs, commands = set(), set()
    for _ in range(count):
        cmd, length = struct.unpack_from('<II',code,pos)
        assert length >= 8 and length%8 == 0 and pos+length <= len(code)
        commands.add(cmd)
        if cmd == 0x32:
            platform,minimum,sdk = struct.unpack_from('<III',code,pos+8)
            assert platform == 2 and minimum == (0x100400 if basic else 0x1a0000)
            assert sdk >= 0x1a0000
        if cmd == 0x80000028:
            entry = struct.unpack_from('<Q',code,pos+8)[0]
            assert 32+size <= entry < len(code) and entry%4 == 0
        if cmd in (0xc,0x80000018):
            index = struct.unpack_from('<I',code,pos+8)[0]
            path = code[pos+index:pos+length].split(b'\0',1)[0].decode()
            assert path.startswith(('/System/Library/Frameworks/', '/usr/lib/')), path
            libs.add(path.split('/')[-1])
        pos += length
    assert pos == 32+size
    assert {0x32,0x80000028,0x80000034} <= commands and 0x1d not in commands
    assert {'UIKit','Foundation','MapKit','libSystem.B.dylib'} <= libs
    assert ('CarPlay' in libs) == car
    assert ('Speech' in libs) == ('AVFAudio' in libs) == (not basic)
    for marker in ('YantuApplication','YantuScene','YTBasicController','MLNMapView','YTSearch',
                   'nominatim.openstreetmap.org','setVisibleCoordinateBounds:edgePadding:animated:completionHandler:', 'openInMapsWithLaunchOptions:'):
        assert marker.encode() in code, marker
    for marker in ('AMapFoundationKit',):
        assert ('_OBJC_CLASS_$_'+marker).encode() not in code,marker
    for marker in ('_OBJC_CLASS_$_MKMapView','_OBJC_CLASS_$_MKLocalSearch','_OBJC_CLASS_$_MKDirections',
                   'ytBikePlan','ytBikeNavigate','ytBikeWeb','ytBikeFallbackCycling','rideType=elebike',
                   'amapuri://openFeature','iosamap://path','uri.amap.com/navigation',
                   'ytProbeStreet','ytImageryTimeout:','ytRestoreBase','ytAmapSearch','uri.amap.com/search','ytEvaluateArea','ytStreetOptions:message:','map.kakao.com/link/roadview','map_action=pano',
                   'YTDirections','YTMapViewController','MKLookAroundSceneRequest','MKLookAroundViewController',
                   'valhalla1.openstreetmap.de','api.tomtom.com','YTAccountSheet','ASAuthorizationAppleIDButton',
                   'ytAuthTimeout:', 'ytDiagnosis','ytReverse','ytDimension','ytTimeout:'):
        assert (marker.encode() in code)==(not basic),marker
    for marker in ('YantuCar','CPMapTemplate','startNavigationSessionForTrip:', 'CPManeuver'):
        assert (marker.encode() in code) == car
    assert ('AuthenticationServices' in libs)==(not basic)
    assert '展开或收起面板'.encode('utf-16-le') not in code
    rights = plistlib.loads((HERE/'AppleSignIn.entitlements').read_bytes())
    assert rights == {'com.apple.developer.applesignin':['Default']}
    exe = build / 'test_motion'
    subprocess.run([os.environ.get('CC','cc'), '-std=c11','-Wall','-Werror',
                    str(HERE/'test_motion.c'),'-lm','-o',str(exe)],check=True)
    subprocess.run([str(exe)],check=True)
    print(name, 'IPA/ARM64/scene/interfaces OK', hashlib.sha256(archive.read_bytes()).hexdigest())

if __name__ == '__main__':
    check(variant())
