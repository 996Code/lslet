# Islet 构建指南

本文档介绍如何从源码构建 Islet（小岛）并打出可分发的 DMG。

## 环境要求

| 依赖 | 要求 | 说明 |
|---|---|---|
| macOS | **15.6+**（推荐 26+） | 运行要求 macOS 14+，从源码构建要求 15.6+ |
| Xcode | **26+** | 含 SwiftUI / SDK 26；App Store 或 developer.apple.com 下载 |
| 命令行工具 | `xcode-select` 指向完整版 Xcode | `sudo xcode-select -s /Applications/Xcode.app` |
| 网络 | 能访问 GitHub（SPM 依赖） | 需要时可配置代理：`export https_proxy=...` |

## 从源码构建

### 方式一：Xcode 图形界面（推荐日常开发）

```bash
git clone https://github.com/<你的用户名>/islet.git
cd islet
open boringNotch.xcodeproj
```

Xcode 打开后：

1. 等待 SPM 依赖自动解析完成（Sparkle、Defaults 等 10 个包）
2. 选择 `boringNotch` scheme，直接 `Cmd + R` 运行

> 工程使用 **ad-hoc 签名**（`CODE_SIGN_IDENTITY = "-"`），无需任何 Apple 开发者账号即可构建运行。

### 方式二：命令行（CI 同款流程）

```bash
# 解析依赖
xcodebuild -resolvePackageDependencies -project boringNotch.xcodeproj

# 构建 Release 版本
xcodebuild build \
  -project boringNotch.xcodeproj \
  -scheme boringNotch \
  -configuration Release \
  -destination "generic/platform=macOS" \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=""

# 产物位置
ls "build/Build/Products/Release/Islet.app"
```

### 打 DMG 安装包

DMG 打包复用 `Configuration/dmg/` 下的 dmgbuild 脚本（与上游一致）：

```bash
python3 -m venv /tmp/dmg-venv
source /tmp/dmg-venv/bin/activate
pip install --require-hashes -r Configuration/dmg/requirements.txt
chmod +x Configuration/dmg/create_dmg.sh
./Configuration/dmg/create_dmg.sh \
  "build/Build/Products/Release/Islet.app" \
  "Release/Islet.dmg" \
  "Islet"
```

## GitHub Actions 自动构建

仓库自带 CI（`.github/workflows/build.yml`）：

- **push 到 `main`**：自动构建，产出 DMG 构建产物（Artifacts）
- **打 tag（`v*`）**：构建并自动创建 GitHub Release，上传 `Islet.dmg`
- **无需任何 secrets**：使用 ad-hoc 签名，公开仓库 macOS runner 免费

发布流程：

```bash
git tag v0.1.0
git push origin v0.1.0
# CI 完成后自动出现带 DMG 的 Release
```

> 提示：GitHub Actions 在国内访问不稳定时，可在仓库 Settings → Actions 开启后直接使用，
> 或同步到 Gitee 镜像仓库后从 Gitee Releases 下载产物。

## 首次运行与 Gatekeeper 放行

Islet 不上架 App Store、无 Apple 开发者证书签名，首次打开会被 Gatekeeper 拦截。**这是预期行为**，只需放行一次：

### 方法一：系统设置（推荐）

1. 将 `Islet.app` 放入「应用程序」文件夹后，双击打开，出现安全警告，点「好」关闭弹窗
2. 打开 **系统设置 → 隐私与安全性**
3. 滚动到底部，在「已阻止使用」提示旁点 **「仍要打开」**
4. 再次确认「打开」即可

### 方法二：终端命令（始终有效）

```bash
xattr -dr com.apple.quarantine "/Applications/Islet.app"
```

> macOS 15/26 上「系统设置」方法对部分用户可能失效，终端命令是可靠兜底。

## 常见问题

**Q：构建时报 `xcodebuild: error: tool 'xcodebuild' requires Xcode`**
当前 developer directory 指向 Command Line Tools。执行：
```bash
sudo xcode-select -s /Applications/Xcode.app
```

**Q：SPM 依赖解析超时/失败**
国内网络问题。给 git 配置代理后重试：
```bash
git config --global http.https://github.com.proxy http://127.0.0.1:7897
```

**Q：运行后看不到刘海窗口**
先确认设置里窗口未被禁用；外接无刘海显示器时，Islet 会在屏幕顶部中央绘制仿真刘海（M4 功能，若该版本未包含则请换带刘海的 MacBook 验证）。

**Q：改了 Bundle ID 后设置丢失**
设置按 Bundle ID（`com.islet.app`）存储，从 boring.notch 迁移过来不会继承旧设置，需重新配置一次。
