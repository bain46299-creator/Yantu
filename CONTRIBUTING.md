# 参与沿途地图

欢迎使用简体中文或英文提交问题和改动。报告问题时请附系统版本、应用版本、设备类型、复现步骤和期望行为。请先遮盖账号、精确位置、家庭和工作地址，以及所有签名材料和 API 密钥。安全问题请使用仓库启用的私密漏洞报告渠道。

## 本地检查

在仓库根目录运行以下检查。Android 测试替换了原生地图画面，界面或地图变更请另附静止状态真机验证结果。iOS 完整构建要求 Xcode，详见 [构建说明](ios/native/README.md)。

```sh
(cd android && ./gradlew testDebugUnitTest lintDebug assembleDebug)
(cd ios/native && python3 style.py && git diff --exit-code -- World.json)
cc -std=c11 -Wall -Werror ios/native/test_motion.c -lm -o ios/native/test_motion
ios/native/test_motion
```

地图样式由 `ios/native/style.py` 生成，服务区域由 `build_areas.py` 生成，修改后请同时提交生成文件。不要直接在应用里混合不同坐标系。电瓶车目的地不可用时应明确提示，不要以普通骑行代替。

GitHub Actions 会在推送和合并请求时进行 Android 自动化检查及跨平台 C 测试。推送或手动触发的测试构建可在 Actions 页面下载，保留七天。构建机的临时调试签名可能每次不同。
