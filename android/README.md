# 沿途地图 Android

原生 Android Views 和 MapLibre Native。界面使用系统字体、半透明圆角面板、触摸反馈和可中断的阻尼弹簧。系统关闭动画时会直接切换面板位置。Android 使用自己的材质实现。

## 试用

1. 允许应用使用网络。首次打开会展示上海，只有点定位按钮才请求前台定位。未授权时可直接用地图或搜索框选点。
2. 双指缩放或旋转。用 3D 键切换倾角，点右上角指针恢复朝北。3D 建筑取决于当地数据和缩放级别。
3. 输入地名并在键盘上提交，或输入「纬度,经度」。点地图兴趣点或长按任意位置也可以选点。起点默认为「我的位置」，点起点可以手动修改。面板顶部可以拖动或点按。
4. 驾车、步行和骑行可点「在沿途预览路线」。从当前位置出发且接口返回有效转向数据时，步行和自行车有前台文字引导。离开应用时停止定位。引导只显示当前路线的提示，不支持后台、语音播报、实时路况或自动绕行。定位不可靠或偏离路线时请核对道路并重新规划。
5. 中国大陆电瓶车使用高德的电动自行车专用参数。需要已安装支持此功能的高德地图。以当前位置出发可直接唤起导航，自选起点时只打开规划页。覆盖以高德为准。公交依赖外部地图服务。
6. 头像入口可查看收藏、清除记录、打开定位设置和隐私说明。未移植 Apple 账号、CarPlay、TomTom 图层或应用内卫星和街景。

## 构建与测试

- Android 8.0+，最低 API 26，目标 API 35。项目使用 Java 17 语法，Android Gradle Plugin 8.9.1 和 Gradle Wrapper 8.11.1。
- 安装 Android SDK Platform 35、Platform Tools 和 Build Tools 35.0.0。用 Android Studio 配置 SDK 或设置 ANDROID_HOME。在此目录运行 `./gradlew testDebugUnitTest lintDebug assembleDebug`。
- Gradle 会复制 `../ios/native/World.json`、`ServiceAreas.inc` 和第三方许可。不要只下载 android 子目录。
- 调试 APK 只用于试装。正式发布需要自己的发布签名，升级包需保持相同应用标识和签名。不要提交凭证。
- TravelTest 验证地区选择、出行模式、定位与路线数据。ActivityTest 通过 Robolectric 在 API 35 运行真实面板和 Intent 代码，替换原生 GLES 地图视图，不发起实际导航。真机请另测首次启动、权限拒绝、地图手势、旋转、弱网、定位质量、外部应用跳转和设备兼容性。

[高德 Android 路径规划](https://lbs.amap.com/api/amap-mobile/guide/android/route) · [骑行导航](https://lbs.amap.com/api/amap-mobile/guide/android/ride-navi) · [Google Maps URLs](https://developers.google.com/maps/documentation/urls/get-started)
