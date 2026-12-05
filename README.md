<h1 align="center">
  <br>
  <img src="docs/images/icon-512.png" alt="Islet" width="150">
  <br>
  Islet · 小岛
  <br>
</h1>

<p align="center">
  <strong>让你的 MacBook 刘海变成一座效率小岛</strong>
</p>

<p align="center">
  <a href="#下载与安装">下载与安装</a> ·
  <a href="#功能">功能</a> ·
  <a href="docs/BUILDING.md">从源码构建</a> ·
  <a href="#开源声明">开源声明</a>
</p>

---

**Islet（小岛）** 是一款面向中文用户的 macOS 刘海效率工具：把原本「无聊」的刘海变成音乐控制中心、歌词滚动屏、天气面板、番茄钟与待办清单。悬停即展开，离开即收起，安静地待在屏幕顶部中央。

> [!NOTE]
> Islet 基于开源项目 [boring.notch](https://github.com/TheBoredTeam/boring.notch)（GPL-3.0）二次开发，
> 面向国内用户做了全量简体中文本地化与功能扩展。**不上架 App Store、不收费、完全开源**，
> 通过 GitHub Releases 分发 DMG 安装包。

## 系统要求

- macOS **14 Sonoma** 及以上
- Apple Silicon 或 Intel Mac
- 无刘海屏的 Mac 同样可用（自动在屏幕顶部绘制仿真刘海）

## 下载与安装

### 方式一：GitHub Releases（主渠道）

从 [Releases 最新版本](https://github.com/996Code/lslet/releases/latest) 下载 `Islet.dmg`，
打开后将 **Islet** 拖入「应用程序」文件夹。

国内访问 GitHub 不稳定时，可使用 [Gitee 镜像仓库](https://gitee.com/) 的 Releases 页下载（同步发布）。

### 方式二：从源码构建

见 [构建指南](docs/BUILDING.md)。

### 首次打开（重要）

Islet 无 Apple 开发者证书签名，首次打开会被 macOS Gatekeeper 拦截，**这是预期行为**，放行一次即可：

1. 双击打开 App，出现安全警告，点「好」
2. 打开 **系统设置 → 隐私与安全性**
3. 滚动到底部，点 **「仍要打开」**，确认

终端党可以一步到位：

```bash
xattr -dr com.apple.quarantine "/Applications/Islet.app"
```

## 功能

### 源自 boring.notch 的基础能力

- 🎵 **音乐控制**：控制 Apple Music / Spotify / 网易云音乐 / QQ 音乐等一切上报「正在播放」的客户端，带可视化频谱
- 📆 **日历与提醒事项**：刘海内一览今日日程
- 📚 **文件置物架（Shelf）**：临时存放文件，支持 AirDrop 快速分享
- 🎚️ **系统 HUD 替换**：音量 / 亮度 / 键盘背光的浮动提示
- 🔋 **充电指示**：连接电源时的动效与百分比
- 📷 **镜子**：快速照一下自己
- ⌨️ **可自定义手势与快捷键**

### Islet 新增（路线图）

- [x] **M1 · 全量简体中文**：设置、菜单、引导、通知全部中文（en/zh-Hans 双语，可扩展更多语言）
- [ ] **M2 · 桌面歌词**：网易云公开接口匹配歌词，卡拉 OK 逐字 / 逐行滚动，支持偏移校准；Apple Music / 本地歌词兜底
- [ ] **M3 · 效率三件套**：天气（Open-Meteo 免费无 key，可选和风天气）、番茄钟（25/5 循环 + 统计）、待办清单、喝水/久坐/入睡提醒
- [ ] **M4 · 无刘海 Mac 支持**：外接显示器上绘制仿真刘海，Sparkle 自动更新

## 从源码构建

见 **[docs/BUILDING.md](docs/BUILDING.md)**（环境要求、Xcode/命令行构建、DMG 打包、CI 说明）。

## 开源声明

- Islet 基于 [TheBoredTeam/boring.notch](https://github.com/TheBoredTeam/boring.notch) 二次开发，感谢上游团队的出色工作
- 本项目沿用 **GPL-3.0** 开源协议，见 [LICENSE](LICENSE)；第三方依赖许可见 [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES)
- 上游致谢：[MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter)、[NotchDrop](https://github.com/Lakr233/NotchDrop)

## 路线图与里程碑

| 里程碑 | 内容 | 状态 |
|---|---|---|
| M0 | 构建跑通 + CI + 文档 | ✅ |
| M1 | 简体中文本地化 + 品牌改名 | ✅ |
| M2 | 歌词模块 | 🚧 |
| M3 | 天气 + 番茄钟 + Todo + 健康提醒 | 📅 |
| M4 | 模拟刘海 + 发布打磨 | 📅 |

## 参与贡献

欢迎 Issue 与 PR。提交信息使用 conventional commits 格式（`feat:` / `fix:` / `docs:` 等）。
