# FakeVersion

[![构建与测试](https://github.com/suixincrazy/FakeVersion/actions/workflows/build.yml/badge.svg)](https://github.com/suixincrazy/FakeVersion/actions/workflows/build.yml)

FakeVersion 是抖音 iOS Rootless 插件。本项目根据 `FakeVersion-1.1.0.deb` 重建 Objective-C 源码，原始安装包不随仓库分发。

## 功能

- 在指定信息流和版本检查请求中，把与宿主原值匹配的版本字段转换为 `41.7.0`（构建号 `417015`）。
- 处理应用内更新提示、更新徽标和相关回调。默认启用，无设置页面。
- 只加载到 `com.ss.iphone.ugc.Aweme`。设备需要 iOS 15.0 或更高版本和支持 MobileSubstrate 兼容注入的 Rootless 环境。当前未在真机上验证。

## 下载与安装

在 [Actions](https://github.com/suixincrazy/FakeVersion/actions/workflows/build.yml) 中打开成功的构建，下载 `fakeversion-rootless`，解压后用设备上的包管理器安装 `.deb`，再重启抖音。已安装旧版时沿用同一个包标识 `com.conolo.fakeversion`。

## 从源码构建

需要 macOS、Xcode（含 iPhoneOS SDK）和 Python 3.9 或更高版本。

```bash
python3 tools/test.py
python3 tools/build.py
python3 tools/package.py
python3 tools/verify.py dist/fakeversion_1.1.0_iphoneos-arm64.deb
```

`build/FakeVersion.dylib` 含 `arm64` 和 `arm64e`，由 Xcode 构建并签名。安装包位于 `dist/`。

源码在 [`src/`](src/)，测试在 [`tests/`](tests/)。有关样本、函数地址和已知差异，见 [还原记录](docs/2026-12-29_reverse-fakeversion-report.md)。
