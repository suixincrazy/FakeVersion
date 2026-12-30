# FakeVersion

[![构建与测试](https://github.com/suixincrazy/FakeVersion/actions/workflows/build.yml/badge.svg)](https://github.com/suixincrazy/FakeVersion/actions/workflows/build.yml)

[下载 1.1.0](https://github.com/suixincrazy/FakeVersion/releases/tag/v1.1.0)

抖音 iOS 插件，根据 `FakeVersion-1.1.0.deb` 重建 Objective-C 源码，并修复旧版抖音在更新检查、登录和账号升级提示上的兼容问题。原始安装包和应用二进制不随仓库分发。

## 1.1.0

- 在指定信息流、版本检查和账号登录请求中，把与宿主原值匹配的版本字段转换为 `41.7.0`（构建号 `417015`），并保持原请求参数、请求头、回调与异常路径。
- 修复 `AWEVersionUpdateNetworkModule -checkNewVersionResult` 的整数返回值签名，避免更新检查漏处理。
- 补齐账号升级面板的 completion 回调，并拦截 `AWEUserContextManager -showUpgradeAPPMessage:` 的备用升级提示。
- 在 iPadOS 18.1.1 真机、抖音 39.1.0（构建号 `391014`）上复测：密码登录及设备端滑块验证后进入已登录推荐页，冷启动保持登录；打开“关于抖音 → 版本更新”入口后观察窗口内未再出现升级提示。完整记录见 [真机验证](docs/2026-12-31_ipados-validation.md)。
- macOS 上的离线回归、`arm64 + arm64e` 双架构构建、Rootless 安装包载荷校验与 GitHub Actions 构建均通过。

## 下载与安装

| 附件 | 用途 |
| --- | --- |
| `fakeversion_1.1.0_iphoneos-arm64.deb` | Rootless 包，安装到 `/var/jb/Library/MobileSubstrate/DynamicLibraries` |
| `FakeVersion.dylib` | `arm64 + arm64e` 通用动态库，可用于支持动态库注入的签名安装流程 |
| `SHA256SUMS` | 上述两个产物的 SHA-256 校验值 |

从 [Releases](https://github.com/suixincrazy/FakeVersion/releases/tag/v1.1.0) 下载。Rootless 环境可在重启抖音后加载 `.deb`；使用签名注入工具时，将 `FakeVersion.dylib` 注入你自有应用副本的 `Frameworks` 目录，再由工具按设备证书签名和安装。已安装旧版时沿用同一个包标识 `com.conolo.fakeversion`。

本次真机验证使用独立动态库注入已签名的抖音副本，未在 iPad 上安装 `.deb` 本身；`.deb` 的包身份、权限、注入过滤和双架构已由 CI 离线校验。

## 从源码构建

需要 macOS、Xcode（含 iPhoneOS SDK）和 Python 3.9 或更高版本。

```bash
python3 tools/test.py
python3 tools/build.py
python3 tools/package.py
python3 tools/verify.py dist/fakeversion_1.1.0_iphoneos-arm64.deb
```

`build/FakeVersion.dylib` 含 `arm64` 和 `arm64e`，由 Xcode 构建并签名。安装包位于 `dist/`。GitHub Actions 会在同一个 `fakeversion-rootless` 产物中同时上传 `.deb`、`FakeVersion.dylib` 和 `SHA256SUMS`。

源码在 [`src/`](src/)，测试在 [`tests/`](tests/)。有关样本、函数地址和已知差异，见 [还原记录](docs/2026-12-29_reverse-fakeversion-report.md)。
