<p align="center"><img src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" width="84" alt="沿途图标"></p>

# 沿途地图 · Yantu

**[下载 iPhone 版 IPA](https://github.com/bain46299-creator/Yantu/releases/latest/download/Yantu-2.5-unsigned.ipa)**　·　**[下载安卓版 APK](https://github.com/bain46299-creator/Yantu/releases/latest/download/Yantu-Android-2.5-debug.apk)**

[iPhone 简洁版 IPA · iOS 16.4+](https://github.com/bain46299-creator/Yantu/releases/latest/download/YantuBasic-2.5-unsigned.ipa)　·　[全部安装包与更新说明](https://github.com/bain46299-creator/Yantu/releases/latest)

- **iPhone**　iOS 26 及以上。用 Safari 下载后，在「文件」里将 IPA 导入全能签，用自己的有效证书和描述文件签名安装。GitHub 自动提供的 Source code 压缩包只包含项目源码。
- **Android**　Android 8.0 及以上。下载 APK 后从文件管理器打开并按系统提示安装。此版本使用调试签名，仅供测试。

一款中文原生地图应用。轻点地图上的地点，或在任意位置长按落点，选择驾车、步行、公交、骑行或电瓶车。可以手动选起点，无需注册账号。

| 2.5 功能 | iPhone | Android 测试版 |
| --- | --- | --- |
| 运行环境 | iOS 26 及以上，arm64 | Android 8.0 及以上，OpenGL ES 3.0 |
| 地图 | 大陆使用系统地图，海外使用 MapLibre。可配置 TomTom | MapLibre、OpenFreeMap 与 OpenStreetMap，支持 3D 建筑 |
| 搜索 | 系统地点搜索、Nominatim 和高德外部搜索 | Nominatim、经纬度、系统语音输入、高德外部搜索 |
| 规划 | MapKit、Valhalla 与外部应用 | 驾车、步行、骑行可预览。大陆路线交给高德，海外可打开 Google 地图 |
| 引导 | 手机导航，另有需授权的 CarPlay 目标 | 步行和自行车可使用前台文字引导。车载、公交和电瓶车请使用相应外部应用 |
| 电瓶车 | 中国大陆，需高德地图 | 中国大陆，需高德地图 |
| 街景与卫星 | Apple 环视、外部街景、系统卫星图与可选 TomTom | 打开 Google 地图查看，取决于网络和当地覆盖 |

## 从源码构建

- **Android**　用 Android Studio 打开 [android](android)，保持仓库目录结构。也可以使用 JDK 17 或 21、Android SDK 35 和 Build Tools 35.0.0，在 android 目录运行以下命令。Windows 使用 gradlew.bat。

```sh
cd android
./gradlew testDebugUnitTest lintDebug assembleDebug
```

生成的测试包位于 `android/app/build/outputs/apk/debug/app-debug.apk`。Gradle 会使用本地调试签名。详见 [Android 使用与测试](android/README.md)。

- **iPhone**　安装 Xcode 26 或更新版本和 Python 3，在仓库根目录执行以下命令。生成未签名的 IPA。签名、Apple 登录和 CarPlay 需要匹配的开发者配置，详见 [iOS 构建指南](ios/native/README.md)。

```sh
cd ios/native
python3 fetch_maplibre.py
python3 style.py
python3 package.py
python3 verify.py
```

## 服务与数据

标准底图无需填写 API 密钥。首次构建需要联网下载依赖。Android 构建会从 iOS 源码目录复制地图样式、服务区域数据和 MapLibre 许可。该区域数据仅用于选择服务。

本仓库用于开发、低频测试和技术交流。公共地理编码与算路服务有限流、覆盖和可用性限制。部署前请按服务政策配置有使用权限的端点，并确认目标地区的地图、导航、隐私及分发要求。请在安全静止时设置路线，遵守现场标志和当地法规。

[数据来源与隐私](docs/PRIVACY.md) · [贡献指南](CONTRIBUTING.md) · [iOS 测试](ios/native/TESTS.md) · [ISC 许可](LICENSE)

原创代码遵循 ISC。依赖、地图数据、品牌和在线服务各自适用原有许可与条款。项目与 Apple、高德、Google 及 TomTom 没有官方隶属关系。
