# 更新记录

## 1.1.0

2026-12-31

- 根据 1.1.0 安装包重建版本字段适配、应用内更新提示及回调处理。
- 修复更新检查回调 `AWEVersionUpdateNetworkModule -checkNewVersionResult` 的返回值签名，保留整数错误状态处理。
- 新增账号登录请求的严格路径匹配和线程局部作用域，覆盖 `IESAccountNetwork` 与 `TTAccountHTTPRequestSerializer` 的请求参数、URL 查询值和请求头转换，同时保留原回调、异常恢复和非登录请求行为。
- 修复账号升级面板 completion 回调，并拦截 `AWEUserContextManager -showUpgradeAPPMessage:` 备用提示。
- 在 iPadOS 18.1.1 真机、抖音 39.1.0（391014）上验证登录、冷启动和“关于抖音 → 版本更新”入口。
- 增加 Xcode 构建、Rootless 打包和离线回归测试。
