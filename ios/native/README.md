# 沿途 2.5 · iPhone 融合地图

## 安装

下载 **Yantu-2.5-unsigned.ipa**，或先在「文件」里轻点 **Yantu25.zip** 解压，得到内容相同的 **Yantu25.ipa**，在 iPhone 的「文件」里分享给全能签。用你有权使用、未过期且与设备和应用标识匹配的签名材料签名安装。完整版最低系统为 iOS 26.0，包含 iOS 27 接口检查。默认 Bundle ID 是 `app.yantu.localmap`。覆盖安装时尽量保持原来的签名身份和应用标识，变更标识可能使旧的收藏和钥匙串记录不可见。

如需排查启动问题，YantuBasic-2.5-unsigned.ipa 适用于 iOS 16.4 及以上，默认标识 `app.yantu.localmap.basic`。它只提供 OSM 基础地图、搜索、选点和打开系统地图。**请用完整版测试电瓶车、融合地图、街景和登录。** 首屏启动中断后，完整版下次打开可能暂时进入简洁界面，可点「恢复完整版」。系统在应用执行前拒绝签名时，这项保护无法触发。

## 电瓶车导航

1. 安装支持电动自行车路线的 iOS 高德地图 App，建议使用最新版。高德文档标注电动车路线规划从 8.65.0 开始支持。此功能适用于中国大陆电动自行车，无需登录沿途，也无需 TomTom 密钥。
2. 在沿途选择目的地，点路线栏最右边的「电瓶车」。选择该项会取消尚未返回的其他路线，清除旧路线，不会自动打开高德。
3. 「在高德查看路线」会打开高德的电动自行车规划页。起点为「我的位置」时，也可点「出发」，由高德取得当前位置并启动电动自行车导航。未能打开直接导航链接时会尝试规划页。自选起点时只显示查看路线，以免错误地从当前位置出发。
4. 高德接收目的地坐标。使用自选起点时高德也会接收起点坐标。沿途不在链接中附带个人资料、地点名称或实时定位数据。没有兼容的高德 App 时会提示无法打开。请核对目的地及小区出入口，遵守当地通行规则。

沿途提供电瓶车模式的入口和起终点选择，专用算路、限行处理及语音导航由高德地图提供。沿途内部不生成电动车路线。分享电瓶车目的地时只分享地点，不将其标为普通自行车路线。

[高德 iOS 路线规划](https://lbs.amap.com/api/amap-mobile/guide/ios/route) · [高德 iOS 骑行导航](https://lbs.amap.com/api/amap-mobile/guide/ios/ride-navi)

## 自动切换地图

每次打开完整版默认开启「自动切换」。它按浏览区域和选中的地点判断。漫游时可以直接拖动地图测试，无需改手机地区或定位。点定位箭头恢复跟随，拖动或缩放可退出跟随。

| 场景 | 使用方式 |
| --- | --- |
| 中国大陆 | 使用 iOS 系统地图、系统地点搜索和路线服务。Apple 在中国大陆使用高德的制图服务，实际数据由系统决定。可点地图图标进入「地图外观」，选择标准图、卫星图、卫星与路名，或开启路况。国内系统图不需要 TomTom 密钥。 |
| 海外、香港、澳门和台湾 | 使用 MapLibre 和 OpenStreetMap，默认无需密钥。没有 TomTom 密钥时也可以选系统卫星图。仅在主动进入「地图图标 → 可选服务 → 设置 TomTom 密钥」时要求输入密钥。验证并保存后，可在「海外首选」切换 TomTom 与 OpenStreetMap。验证失败时保留原图，加载连续失败时尝试回到 OSM。 |
| 跨区域浏览 | 以地图中心、路线预览的目的地或导航中的定位为依据。区域计算在设备上完成。海岛、边境、新填海区域可能识别有偏差。可以在菜单临时固定系统地图，或从国内手动切到 OpenStreetMap、TomTom。选择「自动切换」恢复。 |
| 搜索小区 | 「自动」随当前图源选择搜索服务。「当前地图」限定视野。「全国」使用国内系统搜索，可加城市名。「全球」使用 Nominatim。结果缺少目标时，国内搜索结果末尾另有「在高德地图中搜索 ↗」，按下才会把关键词交给外部高德应用或网站。 |
| 路线 | 起终点至少一端在大陆时使用 MKDirections，其他由 Valhalla 提供。系统路线使用匹配的系统底图，关闭路线后可再次选用海外底图。系统若有备选路线，最多显示三条。跨境路线受服务能力限制。公交和「在 Apple 地图打开」会交给系统地图。 |
| 3D | 国内由系统地图提供倾斜视角和可用建筑，海外切换为 OSM 矢量建筑。点 3D、2D 或用双指上下滑动。实际建筑细节取决于地区和缩放级别。 |

TomTom 标准图需要 [Map Display API](https://developer.tomtom.com/map-display-api/documentation/raster/tile) 权限，TomTom 卫星图还需要 [卫星影像权限](https://developer.tomtom.com/map-display-api/documentation/raster/satellite-tile)。本包不含密钥。密钥保存在本机钥匙串，可在「可选服务 → 管理 TomTom 密钥」移除。请求 TomTom 的 HTTPS 网址包含密钥，请勿分享网络日志。

系统卫星图十秒仍没有收到完整渲染回调，或报告加载失败时，会尝试恢复标准地图。低速网络也可能触发。海外临时使用系统卫星图时，选「标准」可回到之前的图源。网络完全不可用时无法保证标准图能显示。

从当前位置选中约 4,000 公里以外的地点时，应用会先显示目的地并提供「改选出发地」和「仍要规划」。例如从杭州查看纽约街景无需先请求跨洲路线。自选起点时可直接尝试规划。普通路线请求超时约 14 秒。

## 街景与环视

放大至街道后点望远镜。浏览时取地图中心，路线详情页优先使用目的地，手动移动地图后改查当前中心。韩国地点直接提供「Kakao 地图 · 路景」、Google 街景和 Apple 环视选项。其他地区先尝试 Apple 环视。若原点无影像，最多再试附近四个方向各约 36 米的位置。网络或服务错误会直接提供其他选项。用户手动移动地图会取消过时的街景请求。若仍在广域视图，请先放大地图或点选地点。

Apple 环视可在应用内交互。Kakao、Google 会在对应应用或浏览器中打开，用户选择后才交出目标坐标。各家覆盖和网络可用性不同，不能保证每条街都有全景。Apple 公布的环视名单在本次核对时没有首尔。

[明洞站附近的 Kakao 路景](https://map.kakao.com/link/roadview/37.5609900,126.9863300) · [Apple 环视覆盖范围](https://www.apple.com/ios/feature-availability/#maps-look-around) · [Kakao 链接说明](https://apis.map.kakao.com/web/guide/) · [Google Maps URLs](https://developers.google.com/maps/documentation/urls/get-started)

## Apple 登录

点头像，系统登录按钮正下方是 **Apple 登录诊断**。这里显示实际 Bundle ID、最近一次登录错误和两项权限检查。最近的错误域和编号保留在本机，成功登录后清除。新版修复了恢复既有登录状态时可能一直等待，以及临时查询错误导致本机记录被清除的问题。地图使用不依赖登录。

| 诊断结果 | 需要核对的项目 |
| --- | --- |
| 描述文件缺少权限、已过期或标识不匹配 | 开发者需要为明确 App ID 启用 Sign in with Apple，生成匹配的有效描述文件，保持应用标识一致。 |
| 描述文件有权限，安装包签名 XML 缺少权限 | 重签工具需在最终签名中保留 `com.apple.developer.applesignin`，值为包含 `Default` 的数组。若工具不能保留，应改用支持此能力的签名流程。 |
| 无法读取其中一项 | 结果未知，可能是签名采用了其他编码。可以用下方命令在 Mac 上检查已签的程序。 |
| 两项均有，系统仍然提示「注册未完成」 | 核对开发者后台的登录配置、设备的 Apple 账户及双重认证、网络与 Apple 服务状态。系统回调码有助于进一步定位。 |

```sh
codesign -d --entitlements :- Payload/Yantu.app
```

诊断只读取本机可见声明，不能验证 Apple 服务器的配置，也不能授予能力。AppleSignIn.entitlements 是单项配置示例，不能直接覆盖整个应用的签名权限。请保管好账号、验证码、私钥、证书与描述文件。

登录使用 AuthenticationServices，不请求姓名和邮箱。系统授权成功后，用户标识和显示名存入本机钥匙串。沿途不保存 Apple 密码、授权码和令牌。退出会删除本机身份，收藏及历史仍留在本机。当前没有云端同步或导入 Apple 地图个人资料的功能。

[Apple 登录配置](https://developer.apple.com/help/account/capabilities/configure-sign-in-with-apple/) · [权限说明](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.applesignin)

## 隐私与数据

底图请求包含可见区域。搜索由系统或 Nominatim 处理，选择「当前地图」会提供可见范围。一般模式下设置目的地且起点已知时，会自动请求路线，极远目标会先询问。起终点坐标由系统或公共 Valhalla 服务处理，偏航重算会使用更新的起点。若从当前位置出发，起点可能是精准位置。请优先用公开地标试用，避免向公共服务提交私人地址。

[Apple 地图与隐私](https://www.apple.com/legal/privacy/data/en/apple-maps/) · [高德搜索链接](https://lbs.amap.com/api/uri-api/guide/search/search) · [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright) · [OpenFreeMap](https://openfreemap.org/) · [OpenMapTiles](https://openmaptiles.org/) · [Nominatim](https://operations.osmfoundation.org/policies/nominatim/) · [Valhalla](https://valhalla1.openstreetmap.de/) · © TomTom

区域选择依据 [Natural Earth](https://www.naturalearthdata.com/) 公共领域 1:10m v5.1.1 数据，仅用于计算服务选择。应用不绘制该数据的边界。MapLibre Native 许可证随包提供。此版本供个人低频联网测试。未完成实地导航与车机验证，请以实际路况、交通规则和标志为准，勿在行车时操作。公开发布前需核实当地地图合规要求及各服务许可、配额和隐私安排。

## 从源码构建

解压后进入 ios/native，在装有 Xcode 26 或更新 SDK 的 Mac 上执行。可通过 YANTU_BUNDLE_ID 设置匹配开发者配置的标识。下载脚本校验 MapLibre 7.1.0 官方静态包摘要，也可将 YANTU_ML 指向已解压的 MapLibre.xcframework/ios-arm64 目录。区域数据随附，通常不需要运行 build_areas.py。

```sh
python3 fetch_maplibre.py
python3 style.py
python3 package.py
python3 verify.py
python3 -m pip install lief unicorn
python3 test_launch.py ../build/native/Yantu-2.5-unsigned.ipa
python3 test_bike.py ../build/native/Yantu-2.5-unsigned.ipa
```

简洁版在打包和验证命令后加 `--basic`。车载目标加 `--carplay`，须另行得到 Apple 导航类 CarPlay 权限并正确签名。常规 IPA 未启用车载场景。自动切换适用于完整版手机视图，独立车载目标保留海外地图渲染方式。测试细节见 TESTS.md。
