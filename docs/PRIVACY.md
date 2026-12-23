# 服务、许可与隐私

本项目未设置开发者自有位置收集服务器。向第三方发起的联网请求仍会向相应服务披露 IP 地址和请求内容。第三方的留存与处理遵循其自身政策。

- 地图请求包含视野范围、图块和字形。Android 和 iOS 海外底图使用 [OpenFreeMap](https://openfreemap.org/)、[OpenMapTiles](https://openmaptiles.org/) 与 [© OpenStreetMap 贡献者](https://www.openstreetmap.org/copyright)。OSM 数据采用 [ODbL](https://opendatacommons.org/licenses/odbl/1-0/)。应用内保留署名。地图样式是本项目编写的 OpenMapTiles 兼容样式。
- 手动搜索可能向 [Nominatim](https://operations.osmfoundation.org/policies/nominatim/) 提交查询。Android 不随输入逐字请求，采用单进程限速和内存缓存。公共实例不适合大规模用户服务。应用内路线预览可能将起终点发送给 [Valhalla](https://valhalla1.openstreetmap.de/)。面向更多用户前应替换服务端点并核对使用政策。
- Android 的定位权限由用户主动触发，可在系统设置中撤销。仅前台更新位置。最近查看和收藏保存在本机，可在应用内删除，也可清除应用存储。地图 SDK 可能在本机缓存数据。系统语音输入由已安装的语音服务处理。
- 选择外部搜索、街景、卫星图或路线时，相关关键词、坐标、出行方式可能交给高德、Google、Kakao 或系统地图。当前位置作为出发地时，Android 的外部导航链接省略当前位置，由对方应用自行定位。分享地点会把选定的名称和坐标提供给所选接收应用。
- iOS 的系统地图、精确定位、导航期间位置更新、Apple 登录、可选 TomTom 密钥和车载权限见 [iOS 说明](../ios/native/README.md)。[Apple 地图与隐私](https://www.apple.com/legal/privacy/data/en/apple-maps/)。
- 离线服务选择使用 [Natural Earth](https://www.naturalearthdata.com/) 1:10m v5.1.1 的公共领域数据。仅用于应用内选择服务，无法精确区分所有边缘位置。
- MapLibre Native 使用 [BSD-2-Clause](../ios/native/MapLibre-LICENSE.txt)。Gradle Wrapper 保留 [许可](licenses/Gradle-LICENSE.txt) 和 [声明](licenses/Gradle-NOTICE.txt)。其他 Gradle 依赖按各自许可证使用。Android 界面交互参考 [apple-design](https://github.com/emilkowalski/skills/tree/main/skills/apple-design) 的可中断手势与弹簧原则。
