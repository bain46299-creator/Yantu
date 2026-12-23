"""Build native iPhone IPAs from an iPhoneOS SDK without handling signing material."""
import argparse
import os
import plistlib
import re
import shutil
import subprocess
import sys
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

HERE = Path(__file__).resolve().parent


ML=Path(os.environ.get('YANTU_ML',HERE.parent/'build'/'MapLibre.xcframework'/'ios-arm64')).resolve()
LIB=ML/'MapLibre.framework'/'MapLibre'

def variant():
    parser = argparse.ArgumentParser()
    options = parser.add_mutually_exclusive_group()
    options.add_argument('--basic', action='store_true')
    options.add_argument('--carplay', action='store_true')
    args = parser.parse_args()
    return 'basic' if args.basic else 'carplay' if args.carplay else 'native'


def settings(target):
    name = {'native': 'Yantu', 'basic': 'YantuBasic', 'carplay': 'YantuCarPlay'}[target]
    folder = HERE.parent / 'build' / target
    app = folder / 'Payload' / (name + '.app')
    return name, folder, app, folder / (name + '-2.5-unsigned.ipa')


def properties(name, target):
    basic = target == 'basic'
    car = target == 'carplay'
    identifier = 'app.yantu.localmap' + ('.basic' if basic else '')
    scenes = {'UIWindowSceneSessionRoleApplication': [
        dict(UISceneConfigurationName='Phone', UISceneClassName='UIWindowScene',
             UISceneDelegateClassName='YantuScene')]}
    if car:
        scenes['CPTemplateApplicationSceneSessionRoleApplication'] = [
            dict(UISceneConfigurationName='Car', UISceneClassName='CPTemplateApplicationScene',
                 UISceneDelegateClassName='YantuCar')]
    info = dict(
        CFBundleDevelopmentRegion='zh_CN', CFBundleDisplayName='沿途简洁版' if basic else '沿途',
        CFBundleExecutable=name, CFBundleIdentifier=os.environ.get('YANTU_BUNDLE_ID', identifier),
        CFBundleName=name, CFBundleInfoDictionaryVersion='6.0', CFBundlePackageType='APPL',
        CFBundleShortVersionString='2.5.0', CFBundleVersion='25',
        CFBundleSupportedPlatforms=['iPhoneOS'], MinimumOSVersion='16.4' if basic else '26.0',
        UIDeviceFamily=[1], LSRequiresIPhoneOS=True, UIRequiredDeviceCapabilities=['arm64'],
        UILaunchScreen={}, CFBundleIconFiles=['AppIcon60x60'],
        CFBundleIcons={'CFBundlePrimaryIcon': {'CFBundleIconFiles': ['AppIcon60x60']}},
        UISupportedInterfaceOrientations=['UIInterfaceOrientation'+s for s in
                                            ['Portrait','LandscapeLeft','LandscapeRight']],
        CADisableMinimumFrameDurationOnPhone=True,
        UIApplicationSceneManifest=dict(UIApplicationSupportsMultipleScenes=car,
                                        UISceneConfigurations=scenes))
    if not basic:
        info.update(
            LSApplicationQueriesSchemes=['iosamap', 'amapuri', 'baidumap'],
            UIBackgroundModes=['location', 'audio'],
            NSLocationWhenInUseUsageDescription='在地图显示位置。选择目的地后，起终点坐标将用于系统地图规划大陆路线或 Valhalla 规划海外路线。导航时锁屏后仍会更新位置。',
            NSLocationTemporaryUsageDescriptionDictionary={'Route': '精确位置用于识别所处道路和到转弯处的距离。'},
            NSMicrophoneUsageDescription='轻点麦克风后录入要搜索的地点名称。',
            NSSpeechRecognitionUsageDescription='在本机将语音转换为地点关键词，供地图搜索。')
    return info


def run(*args):
    subprocess.run([str(x) for x in args], cwd=HERE, check=True)


def compile_native(target, out, minimum, build):
    frameworks = ['UIKit', 'MapKit', 'Foundation', 'CoreFoundation', 'CoreGraphics']
    frameworks.extend('Metal MetalKit QuartzCore CoreLocation CoreImage CoreText ImageIO SystemConfiguration MobileCoreServices WebKit Security'.split())
    if not LIB.exists():
        sys.exit('Run python3 fetch_maplibre.py or point YANTU_ML at the static ios-arm64 folder')
    if target != 'basic':
        frameworks += ['AVFAudio', 'Speech', 'AuthenticationServices']
    if target == 'carplay':
        frameworks.append('CarPlay')
    libs = [x for framework in frameworks for x in ('-framework', framework)]
    libs.extend(['-lc++','-lz','-lsqlite3'])
    flags = ['-iframework', ML, '-fobjc-arc', '-fblocks', '-fvisibility=hidden', '-Os', '-Wall', '-Werror',
             '-DYANTU_BASIC=' + str(int(target == 'basic')),
             '-DYANTU_CARPLAY=' + str(int(target == 'carplay'))]
    if sys.platform == 'darwin':
        run('xcrun', '--sdk', 'iphoneos', 'clang', '-arch', 'arm64',
            '-miphoneos-version-min='+minimum, *flags, 'App.m', LIB, '-ObjC', *libs,
            '-Wl,-no_adhoc_codesign,-dead_strip,-headerpad,0x1000', '-o', out)
    else:
        sdk = Path(os.environ.get('SDKROOT', '')).resolve()
        if not (sdk/'System/Library/Frameworks/UIKit.framework/Headers/UIKit.h').is_file():
            sys.exit('Set SDKROOT to an iPhoneOS SDK with headers and linker interfaces.')
        match = re.fullmatch(r'iPhoneOS([0-9]+\.[0-9]+)\.sdk', sdk.name)
        version = os.environ.get('IPHONEOS_SDK_VERSION', match.group(1) if match else '')
        if not version:
            sys.exit('Set IPHONEOS_SDK_VERSION for an unversioned SDK directory.')
        obj = build / 'App.o'
        run('clang', '-target', 'arm64-apple-ios'+minimum, '-isysroot', sdk,
            '-iframework', sdk/'System/Library/SubFrameworks', *flags, '-c', 'App.m', '-o', obj)
        run('ld64.lld', '-arch', 'arm64', '-platform_version', 'ios', minimum, version,
            '-syslibroot', sdk, '-L'+str(sdk/'usr/lib'), '-F'+str(sdk/'System/Library/Frameworks'),
            '-pie', '-dead_strip', '-no_adhoc_codesign', '-headerpad', '0x1000',
            '-ObjC','-S','-o', out, obj, LIB, *libs, '-lobjc', '-lSystem')
    out.chmod(0o755)


def main():
    target = variant()
    name, build, app, ipa = settings(target)
    info = properties(name, target)
    if app.parent.exists():
        shutil.rmtree(app.parent)
    app.mkdir(parents=True)
    ipa.unlink(missing_ok=True)
    compile_native(target, app/name, info['MinimumOSVersion'], build)
    (app/'Info.plist').write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
    for scale in (2, 3):
        icon = HERE.parent / f'AppIcon60x60@{scale}x.png'
        shutil.copyfile(icon, app/icon.name)
    shutil.copytree(LIB.parent/'Mapbox.bundle',app/'Mapbox.bundle')
    for file in ['World.json','MapLibre-LICENSE.txt']:
        shutil.copyfile(HERE/file,app/file)
    with ZipFile(ipa, 'w') as archive:
        for file in sorted(app.rglob("*")):
            if not file.is_file(): continue
            zi = ZipInfo(file.relative_to(build).as_posix(), (2026, 1, 1, 0, 0, 0))
            zi.create_system = 3
            zi.external_attr = (0o100755 if file.name == name else 0o100644) << 16
            archive.writestr(zi, file.read_bytes(), compress_type=ZIP_DEFLATED, compresslevel=9)
    print('Unsigned iPhone build:', ipa)


if __name__ == '__main__':
    main()
