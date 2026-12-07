<h1 align="center">
  <br>
  <img src="docs/images/app-icon.png" alt="Islet · 小岛" width="180">
  <br>
  Islet · 小岛
  <br>
</h1>

<p align="center">
  <strong>让你的 MacBook 刘海变成一座效率小岛</strong><br>
  音乐歌词 · 天气 · 番茄钟 · 快捷启动——全在屏幕顶部那一条里
</p>

<p align="center">
  <a href="#安装">安装</a> ·
  <a href="#功能">功能</a> ·
  <a href="#截图">截图</a> ·
  <a href="#从源码构建">构建</a> ·
  <a href="#开源声明">开源声明</a>
</p>

---

**Islet（小岛）** 是一款面向中文用户的 macOS 刘海效率工具。悬停刘海即展开成一张效率卡片看板，
离开自动收起，安静地嵌回屏幕顶部。

> [!NOTE]
> Islet 基于开源项目 [boring.notch](https://github.com/TheBoredTeam/boring.notch)（GPL-3.0）二次开发，
> 面向国内用户做了全量简体中文本地化与功能重构。**不上架 App Store、不收费、完全开源**，
> 通过 GitHub Releases 分发 DMG 安装包。

## 功能

### 🎵 音乐 + 歌词

- 迷你播放器：封面、歌名、进度实时走动、上一首/播放/下一首
- 支持**网易云、QQ音乐、Apple Music、Spotify** 等一切上报「正在播放」的客户端
- 歌词自动匹配：网易云 `yrc` 逐字时间轴优先 → Apple Music → 本地 ID3/LRC → LRCLIB 国际曲库
- 三种展示：单行 / 逐行滚动 / 卡拉OK 逐字，另有收起态**弹幕**模式
- 歌词偏移校准（±0.1s 步进）

### 🌤️ 效率卡片

- **天气**：Open-Meteo 免费无 Key（可选和风天气），实时温度 + 三天预报
- **番茄钟**：25/5 循环可调，本地通知提醒，今日完成数统计
- **日历**：日程与提醒事项一览

### 🚀 快捷启动

- 钉住常用应用，刘海头部点开网格一键启动

### 🧩 基础能力（源自 boring.notch）

- 📚 文件置物架（Shelf）：临时存放文件、AirDrop 分享
- 🎚️ 系统 HUD 替换：音量 / 亮度 / 背光
- 🔋 充电动效与电量显示
- 📷 前置摄像头镜子
- 🔒 图钉锁定展开
- ⌨️ 手势与快捷键

## 截图

### 展开态 · 卡片看板

![展开态](docs/images/notch-expanded.png)

### 收起态 · 音乐药丸

![收起态](docs/images/notch-closed.png)

### 设置 · 效率面板

![设置](docs/images/settings-efficiency.png)

## 安装

### 方式一：GitHub Releases（推荐）

从 [Releases 最新版本](https://github.com/996Code/lslet/releases/latest) 下载 `Islet.dmg`，
打开后将 **Islet** 拖入「应用程序」文件夹。

### 首次打开（重要）

Islet 无 Apple 开发者证书签名，首次打开会被 Gatekeeper 拦截，**这是预期行为**：

1. 双击打开 App，出现安全警告，点「好」
2. 打开 **系统设置 → 隐私与安全性**
3. 滚动到底部，点 **「仍要打开」**，确认

终端党可以一步到位：

```bash
xattr -dr com.apple.quarantine "/Applications/Islet.app"
```

### 使用小贴士

- 各组件默认关闭，在 **设置 → 效率面板** 里逐个开启
- 开启「快捷启动」后，头部多出一个井字格标签，里面是钉住的应用网格
- 歌词相关（来源顺序 / 显示模式 / 偏移校准）在 **设置 → 媒体**
- 想让刘海一直展开？点一下头部右侧的**图钉**

## 权限说明

Islet 遵循「用到才申请」：启动时不会有权限弹窗轰炸。

| 权限 | 用途 | 申请时机 |
|---|---|---|
| 定位 | 天气自动定位 | 开启天气且未选城市时使用；非沙盒应用由系统静默授权，无弹窗 |
| 通知 | 番茄钟阶段结束提醒 | 首次开始计时 / 首次打开健康提醒开关时 |
| 通知 | 喝水 / 久坐提醒 | 同上 |
| 日历 | 日历卡展示日程 | 首次打开日历或进入日历设置页时 |
| 提醒事项 | 日历卡同步显示提醒事项 | 与日历一同申请 |
| 相机 | 镜子功能（默认关闭） | 首次开启镜子并打开预览时 |
| 辅助功能 | 音量 / 亮度 HUD 替换 | 引导页或进入通用设置时 |
| 自动化 | 控制音乐 App（播放/暂停等） | 首次点按播放控制时 |

位置信息仅用于向天气服务查询经纬度，**不存储、不上传**。

## 系统要求

- macOS **14 Sonoma** 及以上
- Apple Silicon 或 Intel Mac

## 从源码构建

```bash
git clone https://github.com/996Code/lslet.git
cd lslet
python3 scripts/build_local.py          # 一键构建
python3 scripts/build_local.py --dmg    # 构建并打包 DMG
```

详见 **[docs/BUILDING.md](docs/BUILDING.md)**（环境要求、Xcode/命令行构建、CI 说明）。

## 开源声明

- Islet 基于 [TheBoredTeam/boring.notch](https://github.com/TheBoredTeam/boring.notch) 二次开发，感谢上游团队的出色工作
- 本项目沿用 **GPL-3.0** 开源协议，见 [LICENSE](LICENSE)
- 上游致谢：[MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter)、[NotchDrop](https://github.com/Lakr233/NotchDrop)
- 桌宠角色素材：[KuroCat](https://github.com/qianyiai/kurocat)（MIT）——收起态刘海旁的看板娘

## 参与贡献

欢迎 Issue 与 PR。提交信息使用 conventional commits 格式（`feat:` / `fix:` / `docs:` 等）。
