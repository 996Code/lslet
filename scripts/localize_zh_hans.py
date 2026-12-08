#!/usr/bin/env python3
"""Islet 本地化脚本：审校 zh-Hans 翻译 + 补齐缺失 key。

用法：python3 scripts/localize_zh_hans.py
"""
import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CATALOG = ROOT / "boringNotch" / "Localizable.xcstrings"
COLLATE = ROOT / "scripts" / "collate.swift"

# --- 已存在的 236 个 key 的 zh-Hans 审校结果（未翻译的补上译文） ---
TRANSLATIONS = {
    "NetEase Cloud Music": "网易云音乐",
    "QQ Music": "QQ 音乐",
    # —— 通用 / 品牌 ——
    "Boring Notch": "Islet",
    "boring.notch": "Islet",
    "Made with 🫶🏻 by not so boring not.people": "Islet 基于 TheBoredTeam 的 boring.notch 二次开发",
    "https://github.com/pear-devs/pear-desktop": "https://github.com/pear-devs/pear-desktop",
    "View on GitHub: pear-devs/pear-desktop": "在 GitHub 上查看：pear-devs/pear-desktop",

    # —— 主导航 / 面板 ——
    "About": "关于",
    "Advanced": "高级",
    "General": "通用",
    "Appearance": "外观",
    "Media": "媒体",
    "Calendar": "日历",
    "Calendars": "日历",
    "Reminders": "提醒事项",
    "HUD": "HUD",
    "HUDs": "HUD",
    "Battery": "电池",
    "Shelf": "置物架",
    "Shortcuts": "快捷键",
    "Extensions": "扩展",
    "System": "系统",
    "System features": "系统功能",
    "Additional features": "更多功能",
    "Settings": "设置",
    "Welcome": "欢迎",
    "What's New": "更新内容",
    "Getting started": "开始使用",

    # —— 设置项 ——
    "Accent color": "强调色",
    "Allow Access": "允许访问",
    "Always show tabs": "始终显示标签页",
    "Always show full event titles": "始终显示完整日程标题",
    "App icon": "应用图标",
    "Auto-scroll to next event": "自动滚动到下一个日程",
    "Automatically check for updates": "自动检查更新",
    "Automatically download updates": "自动下载更新",
    "Automatically switch displays": "自动切换显示器",
    "Circle": "圆形",
    "Square": "方形",
    "Closed Notch": "收起时的刘海",
    "Color Presets": "颜色预设",
    "Colored spectrogram": "彩色频谱",
    "Copy items on drag": "拖动时复制项目",
    "Corner radius scaling": "圆角缩放",
    "Custom": "自定义",
    "Custom height": "自定义高度",
    "Custom music live activity animation": "自定义音乐实时动画",
    "Custom notch size - %.0f": "自定义刘海尺寸 - %.0f",
    "Custom vizualizers (Lottie)": "自定义可视化器（Lottie）",
    "Customize in Settings": "在设置中自定义",
    "Default": "默认",
    "Description": "描述",
    "Disable": "禁用",
    "Disabled": "已禁用",
    "Download": "下载",
    "Downloads": "下载",
    "Drop files here": "拖放文件到此处",
    "Edit layout": "编辑布局",
    "Enable blur effect behind album art": "启用专辑封面模糊效果",
    "Enable boring mirror": "启用镜子",
    "Enable colored spectrograms": "启用彩色频谱",
    "Enable gestures": "启用手势",
    "Enable glowing effect": "启用发光效果",
    "Enable haptic feedback": "启用触感反馈",
    "Enable shelf": "启用置物架",
    "Enable window shadow": "启用窗口阴影",
    "Extend hover area": "扩展悬停区域",
    "Expanded drag detection area": "扩大拖拽检测区域",
    "Full screen behavior": "全屏行为",
    "Gesture control": "手势控制",
    "Gesture sensitivity": "手势灵敏度",
    "Hide for all apps": "对所有应用隐藏",
    "Hide for media app only": "仅对媒体应用隐藏",
    "Hide from screen recording": "在屏幕录制时隐藏",
    "Hide title bar": "隐藏标题栏",
    "Hierarchical": "分层",
    "High": "高",
    "Low": "低",
    "Medium": "中",
    "Hover delay": "悬停延迟",
    "In progress": "进行中",
    "Inline": "内嵌",
    "Layout Preview": "布局预览",
    "Lottie JSON URL": "Lottie JSON 地址",
    "Match menu bar height": "匹配菜单栏高度",
    "Match menubar height": "匹配菜单栏高度",
    "Match real notch height": "匹配真实刘海高度",
    "Media controls": "媒体控制",
    "Media inactivity timeout": "媒体非活动超时",
    "Media playback live activity": "媒体播放实时活动",
    "Media Source": "媒体来源",
    "Music Source": "音乐源",
    "Never hide": "永不隐藏",
    "Notch behavior": "刘海行为",
    "Notch height on non-notch displays": "无刘海屏幕上的刘海高度",
    "Notch height on notch displays": "有刘海屏幕上的刘海高度",
    "Notch sizing": "刘海尺寸",
    "Open Calendar Settings": "打开日历设置",
    "Open Notch": "展开刘海",
    "Open notch on hover": "悬停时展开刘海",
    "Open Reminder Settings": "打开提醒事项设置",
    "Open shelf by default if items are present": "有内容时默认展开置物架",
    "Option key behaviour": "Option 键行为",
    "Pick a Color": "选择颜色",
    "Choose any color": "选择任意颜色",
    "Choose between your system accent color or customize it with your own selection.":
        "可以选择跟随系统强调色，也可以用自定义颜色。",
    "Preferred display": "首选显示器",
    "Progress bar style": "进度条样式",
    "Quick Share": "快速分享",
    "Quick Share Service": "快速分享服务",
    "Release name": "版本名称",
    "Remember last tab": "记住上一个标签页",
    "Remove from shelf after dragging": "拖动后从置物架移除",
    "Replace system HUD": "替换系统 HUD",
    "Request Accessibility": "请求辅助功能权限",
    "Reset to Defaults": "恢复默认设置",
    "Restart": "重启",
    "Running": "运行中",
    "Sneak Peek Style": "Sneak Peek 样式",
    "Software updates": "软件更新",
    "Speed": "速度",
    "Slider color": "滑块颜色",
    "System features": "系统功能",
    "Tint progress bar with accent color": "用强调色着色进度条",
    "Using System Accent": "使用系统强调色",
    "Use your macOS system accent color": "使用你的 macOS 系统强调色",
    "Your macOS system accent color": "你的 macOS 系统强调色",
    "Window Appearance": "窗口外观",
    "Window Behavior": "窗口行为",

    # —— 音乐 / 播放 ——
    "Change media with horizontal gestures": "用水平手势切换媒体",
    "Choose a Music Source": "选择音乐来源",
    "Choose which service to use when sharing files from the shelf. Click the shelf button to select files, or drag files onto it to share immediately.":
        "选择从置物架分享文件时使用的服务。点击置物架按钮选择文件，或直接拖入文件即可立即分享。",
    "Clear slot": "清空槽位",
    "Customize which controls appear in the music player. Volume expands when active.":
        "自定义音乐播放器中显示的控件。音量控件激活时会展开。",
    "Drag a control onto a slot": "把控件拖到槽位上",
    "Drag items in the preview to reorder or drop from the palette":
        "在预览中拖动项目可重新排序，或从面板中拖出",
    "Files dropped on the shelf will be shared via this service":
        "拖到置物架上的文件将通过此服务分享",
    "Currently selected: %@": "当前选择：%@",
    "Show cool face animation while inactive": "空闲时显示酷炫表情动画",
    "Show HUD in open notch": "在展开的刘海中显示 HUD",
    "Show lyrics below artist name": "在歌手名下方显示歌词",
    "Show menu bar icon": "显示菜单栏图标",
    "Show music live activity": "显示音乐实时活动",
    "Show notch on lock screen": "在锁屏时显示刘海",
    "Show percentage": "显示百分比",
    "Show settings icon in notch": "在刘海中显示设置图标",
    "Show sneak peek on playback changes": "播放变化时显示 Sneak Peek",
    "Muted": "已静音",
    "Unmuted": "已取消静音",
    "muted": "已静音",
    "unmuted": "已取消静音",
    "Sneak Peek shows the media title and artist under the notch for a few seconds.":
        "Sneak Peek 会在刘海下方短暂显示媒体标题和歌手。",
    "'Now Playing' was the only option on previous versions and works with all media apps.":
        "「当前播放」是旧版本中的唯一选项，兼容所有媒体应用。",
    "Select the music source you want to use. You can change this later in the app settings.":
        "选择你要使用的音乐来源。稍后可在应用设置中更改。",
    "YouTube Music requires this third-party app to be installed: ":
        "YouTube 音乐需要先安装此第三方应用：",

    # —— 日历 / 提醒 ——
    "All-day": "全天",
    "Auto-scroll to next event": "自动滚动到下一个日程",
    "Hide all-day events": "隐藏全天日程",
    "Hide completed reminders": "隐藏已完成的提醒",
    "Mark as complete": "标记为已完成",
    "Mark as incomplete": "标记为未完成",
    "No events": "没有日程",
    "No events today": "今天没有日程",
    "Not Now": "暂不",
    "Calendar access is denied. Please enable it in System Settings.":
        "日历访问被拒绝。请在系统设置中开启。",
    "Reminder access is denied. Please enable it in System Settings.":
        "提醒事项访问被拒绝。请在系统设置中开启。",
    "Access Denied": "访问被拒绝",
    "Accessibility access is required to replace the system HUD.":
        "替换系统 HUD 需要辅助功能权限。",
    "Replaces the standard macOS volume, display brightness, and keyboard brightness HUDs with a custom design.":
        "用自定义设计替换 macOS 原生的音量、显示器亮度和键盘背光 HUD。",

    # —— 电池 ——
    "Battery Information": "电池信息",
    "Battery Settings": "电池设置",
    "Battery Status": "电池状态",
    "Charging": "充电中",
    "Charging on Hold: Desktop Mode": "暂停充电：桌面模式",
    "Low Power Mode": "低电量模式",
    "Plugged In": "已接通电源",
    "Show battery indicator": "显示电量指示",
    "Show battery percentage": "显示电量百分比",
    "Show power status icons": "显示电源状态图标",
    "Show power status notifications": "显示电源状态通知",
    "Stopped": "已停止",

    # —— 引导 / 提示 ——
    "Get started": "开始使用",
    "Got it!": "知道了！",
    "Continue": "继续",
    "Finish": "完成",
    "Cancel": "取消",
    "Add": "添加",
    "Add manually": "手动添加",
    "Add new visualizer": "添加新的可视化器",
    "Coming soon": "即将推出",
    "More": "更多",
    "Name": "名称",
    "selected": "已选择",
    "Selected animation": "选中的动画",
    "No custom animation available": "没有可用的自定义动画",
    "No custom visualizer": "没有自定义可视化器",
    "No extension installed": "未安装扩展",
    "Installed extensions": "已安装扩展",
    "Enjoy your free time!": "享受你的闲暇时光！",
    "You're All Set!": "一切就绪！",
    "You can now enjoy the app. If you want to tweak things further, you can always visit the settings.":
        "现在可以开始使用啦。如果还想微调，随时可以前往设置。",
    "Unlock advanced features and improve your experience. Upgrade now for more customizations!":
        "解锁高级功能并提升体验。立即升级以获得更多自定义选项！",
    "Enhance your experience with HUDs": "用 HUD 提升你的体验",
    "Easily copy, store, and manage your most-used content. Upgrade now for advanced features like multi-item storage and quick access!":
        "轻松复制、存储和管理常用内容。升级后即可使用多项存储、快速访问等高级功能！",
    "Boost your productivity with Clipboard Manager": "用剪贴板管理器提升效率",
    "Upgrade to Pro": "升级到 Pro",
    "Support Us": "支持我们",
    "Uninstall": "卸载",
    "Quit": "退出",
    "Quit app": "退出应用",
    "Check for Updates…": "检查更新…",
    "Version": "版本",
    "Version info": "版本信息",
    "GitHub": "GitHub",
    "TODO": "待办",

    # —— 格式串 ——
    "": "",
    " – %lld": " – %lld",
    "(%@)": "（%@）",
    "%.0f seconds": "%.0f 秒",
    "%.1fs": "%.1f 秒",
    "%@": "%@",
    "%d%%": "%d%%",
    "%lld": "%lld",
    "%lld%%": "%lld%%",
    "• Bug fixes": "• 修复问题",
    "• Improved performance": "• 提升性能",
    "• New feature 1": "• 新功能",
    "Max Capacity: %lld%%": "最大容量：%lld%%",
    "Time to Full Charge: %lld min": "充满所需时间：%lld 分钟",
    "Mic %@": "麦克风 %@",
}

# --- 新增 key：源语言(en) -> 简体中文 ---
NEW_KEYS = {
    "Islet": "Islet",
    "All day": "全天",
    "Device": "设备",
    "Memory": "内存",
    "Disk": "磁盘",
    "Show device info card in the dashboard": "在看板中显示设备信息卡",
    "Network": "网速",
    "Hide the island in fullscreen apps": "前台应用全屏时隐藏小岛",
    "Island notifications": "岛上通知",
    "Break finished. Back to work.": "休息结束，回到工作吧。",
    "Keep the notch expanded": "保持小岛展开",
    "Focusing": "专注中",
    "On break": "休息中",
    "Pomodoro and health reminders briefly expand on the island.": "番茄钟与健康提醒触发时会在小岛上短暂展开显示。",
    "Local IP": "本机 IP",
    "Traffic": "今日流量",
    "Warm": "偏热",
    "Hot": "热警告",
    "Overheated": "过热",
    "Network": "网速",
    "Hide the island in fullscreen apps": "前台应用全屏时隐藏小岛",
    "Island notifications": "岛上通知",
    "Pomodoro and health reminders briefly expand on the island.": "番茄钟与健康提醒触发时会在小岛上短暂展开显示。",
    "Local IP": "本机 IP",
    "Traffic": "今日流量",
    "Warm": "偏热",
    "Hot": "热警告",
    "Overheated": "过热",
    "CPU, memory, GPU and disk usage sampled every 2 seconds. Temperatures are read from SMC and may be unavailable on some Macs.": "每 2 秒采样一次 CPU、内存、GPU 与磁盘占用。温度读取自 SMC，部分机型可能不可用。",
    "Enable quick launch": "启用快捷启动",
    "Panel size": "面板尺寸",
    "Pinned apps show as a tab in the notch header; click one to launch it.": "钉住的应用会作为标签页显示在刘海头部；点击即可启动。",
    "The expanded panel hugs its content; the width cap limits how far it can grow when every card is enabled.": "展开面板紧贴内容；宽度上限限制所有卡片都开启时的最大展开宽度。",
    "Every %lld minutes": "每 %lld 分钟",
    "Custom notch size - %.0f": "自定义刘海尺寸 - %.0f",
    "To-do list": "待办列表",
    "尚未添加应用": "尚未添加应用",
    "移除": "移除",
    "添加应用…": "添加应用…",
    "接口地址（OpenAI 兼容）": "接口地址（OpenAI 兼容）",
    "模型（如 deepseek-chat）": "模型（如 deepseek-chat）",
    "Quick launch card": "快捷启动卡",
    "Quick launch": "快捷启动",
    "Quick note card": "速记卡",
    "Quick note": "速记",
    "Clipboard history card": "剪贴板历史卡",
    "Clipboard history": "剪贴板历史",
    "AI chat card": "AI 对话卡",
    "AI chat": "AI 对话",
    "Pin frequently used apps; their icons show in the notch header, next to the tabs.": "钉住常用应用，图标显示在刘海头部的标签页旁边。",
    "Jot a line in the notch; it autosaves locally.": "在刘海里随手记一句话，自动保存到本地。",
    "Keeps the last 8 text items on this Mac only. The card appears once something is copied.": "仅在本机保留最近 8 条复制的文本；有复制内容后卡片才会出现。",
    "Works with any OpenAI-compatible endpoint (DeepSeek, Qwen, etc.). The key stays on this Mac.": "兼容任意 OpenAI 接口（DeepSeek、通义等）；API Key 仅保存在本机。",
    "Pin apps in Settings → Efficiency panel": "在 设置 → 效率面板 里钉住常用应用",
    "Open the music app": "打开音乐应用",
    "Efficiency panel": "效率面板",
    "Launch at login": "登录时启动",
    "Music": "音乐",
    "Compact widget bar in the closed notch": "收起态显示组件条",
    "Arrangement": "排版",
    "Clock": "时钟",
    "Widget bar": "组件条",
    "Focusing": "专注中",
    "On break": "休息中",
    "The bar only appears while it has content to show (playing music, weather data, a running pomodoro or pending to-dos); otherwise the notch keeps the classic pill look.":
        "组件条只在有内容时出现（播放音乐、天气数据、番茄钟计时中、有待办）；空闲时保持经典小药丸形态。",
    "Hover to expand": "悬停展开",
    "Compact widget bar": "收起态组件条",
    "Expanded width": "展开宽度",
    "Expanded height": "展开高度",
    "Card style": "卡片风格",
    "Dashboard panel": "效率面板",
    "Plain": "纯色",
    "Liquid Glass": "液态玻璃",
    "Danmaku": "弹幕",
    "The size applies when any efficiency module (weather, pomodoro, to-do) is enabled. Height needs 240 or more to fit the two-row card layout.":
        "尺寸在任一效率模块（天气、番茄钟、待办）开启后生效；高度需要 240 以上才能容纳两行卡片。",
    "NetEase Cloud Music": "网易云音乐",
    "QQ Music": "QQ 音乐",
    "Reads the system Now Playing session for Chinese music apps; lyrics are fetched automatically.":
        "读取系统「正在播放」会话，支持国内音乐 App，歌词自动获取。",
    "Islet is derived from boring.notch by TheBoredTeam (GPL-3.0)":
        "Islet 基于 TheBoredTeam 的 boring.notch 二次开发（GPL-3.0）",
    "Restart Islet": "重启 Islet",
    "Both": "两者",
    "Edit": "编辑",
    "Percentage": "百分比",
    "Progress bar": "进度条",
    "Player tinting": "播放器着色",
    "Download indicators": "下载指示器",
    "Download indicator style": "下载指示器样式",
    "Download icon style": "下载图标样式",
    "Only app icon": "仅应用图标",
    "Only download icon": "仅下载图标",
    "Show download progress": "显示下载进度",
    "Enable Safari Downloads": "启用 Safari 下载",
    "Exclude apps": "排除应用",
    "No excluded apps": "未排除任何应用",
    "Launch at login": "登录时启动",
    "PRO": "PRO",
    "Welcome window": "欢迎窗口",
    "Checkout": "前往下载",
    "Islet Settings": "Islet 设置",
    "Onboarding": "引导",
    "Beta": "测试版",
    "Loading lyrics…": "正在加载歌词…",
    "No lyrics found": "未找到歌词",

    # —— 引导页权限说明 ——
    "Enable Camera Access": "开启摄像头访问",
    "Islet includes a mirror feature that lets you quickly check your appearance using your camera, right from the notch. Camera access is required only to show this live preview. You can turn the mirror feature on or off at any time in the app.":
        "Islet 内置镜子功能，可以直接用摄像头在刘海里快速查看自己的状态。只有显示实时预览时才需要摄像头权限，你随时可以在应用内开启或关闭镜子。",
    "Your camera is never used without your consent, and nothing is recorded or stored.":
        "未经你的同意绝不会使用摄像头，也不会录制或保存任何画面。",
    "Enable Calendar Access": "开启日历访问",
    "Islet can show all your upcoming events in one place. Access to your calendar is needed to display your schedule.":
        "Islet 可以把所有即将到来的日程集中展示在一处，需要日历访问权限才能显示你的日程。",
    "Your calendar data is only used to show your events and is never shared.":
        "你的日历数据仅用于展示日程，绝不会被分享。",
    "Enable Reminders Access": "开启提醒事项访问",
    "Islet can show your scheduled reminders alongside your calendar events. Access to Reminders is needed to display your reminders.":
        "Islet 可以把提醒事项与日历日程一起展示，需要提醒事项访问权限才能显示提醒。",
    "Your reminders data is only used to show your reminders and is never shared.":
        "你的提醒事项数据仅用于展示提醒，绝不会被分享。",
    "Enable Accessibility Access": "开启辅助功能访问",
    "Accessibility access is required to replace system notifications with the Islet HUD. This allows the app to intercept media and brightness events to display custom HUD overlays.":
        "要用 Islet HUD 替换系统通知，需要辅助功能权限。该权限让应用可以捕获媒体与亮度事件并显示自定义的 HUD 浮层。",
    "Accessibility access is used only to improve media and brightness notifications. No data is collected or shared.":
        "辅助功能权限仅用于改进媒体与亮度提示，不会收集或分享任何数据。",

    # —— 枚举显示名 ——
    "Now Playing": "当前播放",
    "Apple Music": "Apple Music",
    "Spotify": "Spotify",
    "YouTube Music": "YouTube Music",
    "Open System Settings": "打开系统设置",
    "Show HUD": "显示 HUD",
    "No Action": "无操作",
    "Works with most media apps, including browsers, to detect what's playing. Note: This may be removed in a future macOS version.":
        "兼容大多数媒体应用（包括浏览器），用于识别当前播放内容。注意：未来的 macOS 版本可能会移除该能力。",
    "Connects directly to the Spotify app.": "直接连接 Spotify 应用。",
    "Connects directly to the Apple Music app.": "直接连接 Apple Music 应用。",
    "Requires a third-party client with API plugin enabled.": "需要启用 API 插件的第三方客户端。",

    # —— 歌词模块 ——
    "Lyrics": "歌词",
    "Display mode": "显示方式",
    "Single line": "单行",
    "Scrolling": "滚动",
    "Karaoke": "卡拉OK",
    "Lyrics offset": "歌词偏移",
    "Reset offset": "重置偏移",
    "Timing": "时间轴",
    "Sources": "歌词来源",
    "Advanced": "高级",
    "Interface addresses": "接口地址",
    "Interface address": "接口地址",
    "NetEase search": "网易云搜索",
    "NetEase lyrics": "网易云歌词",
    "LRCLIB": "LRCLIB",
    "Status": "状态",
    "Current track": "当前歌曲",
    "Matched source": "匹配来源",
    "Refetch lyrics": "重新获取歌词",
    "NetEase Cloud Music": "网易云音乐",
    "Local music files": "本地音乐文件",
    "When enabled, Islet fetches lyrics for the currently playing track and scrolls them along with playback progress.":
        "开启后，Islet 会为当前播放的歌曲获取歌词，并跟随播放进度滚动。",
    "Adjust the offset if the lyrics appear ahead of or behind the music. Positive values delay the lyrics.":
        "如果歌词比音乐快或慢，可以在这里调整偏移。正值表示歌词延后显示。",
    "Sources are tried in order and the first one that returns lyrics wins. Failing sources are skipped silently.":
        "歌词来源按顺序尝试，第一个成功的即被采用；失败的来源会被静默跳过。",
    "Change these endpoints to use a mirror or a different provider.":
        "修改这些地址可以切换到镜像站或其他服务。",

    # —— 天气模块 ——
    "Weather": "天气",
    "Show weather in the notch": "在刘海中显示天气",
    "City": "城市",
    "Current location": "当前位置",
    "Location": "位置",
    "Use QWeather": "使用和风天气",
    "QWeather API key": "和风天气 API Key",
    "Forecast days": "预报天数",
    "Refresh": "刷新",
    "Refresh interval": "刷新间隔",
    "Refresh now": "立即刷新",
    "Current temperature": "当前温度",
    "Source": "数据来源",
    "Loading weather…": "正在加载天气…",
    "Weather unavailable": "暂无天气数据",
    "Feels like %@°": "体感 %@°",

    # —— 番茄钟 ——
    "Pomodoro": "番茄钟",
    "Show pomodoro timer in the notch": "在刘海中显示番茄钟",
    "Focus duration": "专注时长",
    "Short break": "短休息",
    "Long break": "长休息",
    "Long break after": "长休息间隔",
    "Durations": "时长",
    "Behaviour": "行为",
    "Start breaks automatically": "自动开始休息",
    "Play a sound when a phase ends": "阶段结束时播放提示音",
    "Statistics": "统计",
    "Completed today": "今日完成",
    "Reset today's count": "重置今日统计",
    "Idle": "空闲",
    "Focus": "专注",
    "Today": "今天",
    "Start": "开始",
    "Pause": "暂停",
    "Skip": "跳过",
    "Stop": "停止",
    "Reset": "重置",
    "Focus session finished. Time for a break.": "专注结束，休息一下吧。",
    "Short break finished. Back to work.": "短休息结束，回到工作。",
    "Long break finished. Back to work.": "长休息结束，回到工作。",

    # —— 待办清单 ——
    "To-do": "待办",
    "Enable to-do list": "启用待办清单",
    "Show the next item in the notch": "在刘海中显示下一条待办",
    "Items": "条目",
    "Clear completed": "清除已完成",
    "Nothing to do. Add your first item above.": "暂无待办，在上方添加第一条吧。",
    "To-do items are stored locally on this Mac and never leave your device.":
        "待办事项仅保存在本机，不会上传。",
    "%@ pending": "%@ 项未完成",

    # —— 健康提醒 ——
    "Health reminders": "健康提醒",
    "Water reminder": "喝水提醒",
    "Stretch reminder": "久坐提醒",
    "Bedtime reminder": "入睡提醒",
    "Bedtime": "入睡时间",
    "Reminder time": "提醒时间",
    "Notifications": "通知",
    "Send a test notification": "发送测试通知",
    "Time to drink water": "该喝水了",
    "Take a sip of water and stretch a little.": "喝口水，顺便活动一下。",
    "Time to stand up": "该站起来活动了",
    "You've been sitting for a while. Move around for a minute.": "坐了挺久了，起来走动一分钟吧。",
    "Time to wind down": "该准备休息了",
    "Consider going to bed soon. Good night!": "早点休息，晚安。",
    "Health reminder": "健康提醒",
    "This is what the reminder looks like.": "这就是提醒的样子。",
    "Reminders are delivered as local notifications; you can verify them in System Settings → Notifications → Islet.":
        "提醒以本地通知发送，可在「系统设置 → 通知 → Islet」中查看。",
    "Reminds you to move around after sitting for a while.":
        "久坐一段时间后提醒你起身活动。",
    "Sends a gentle reminder at the set time every day.": "每天在设定时间发送一条温和的提醒。",

    # —— M3 补充说明 ——
    "Drink water": "喝水",
    "Stand up": "久坐起身",
    "Play a sound": "播放提示音",
    "15 minutes": "15 分钟",
    "30 minutes": "30 分钟",
    "1 hour": "1 小时",
    "3 hours": "3 小时",
    "Uses Open-Meteo by default, which is free and needs no API key. Add a QWeather key for more accurate data in China.":
        "默认使用 Open-Meteo，完全免费且无需 API Key。填写和风天气 Key 可获得更精准的国内数据。",
    "The forecast is cached locally; the app only contacts the weather service when the cache expires.":
        "天气预报会缓存在本地，只有缓存过期时才会访问天气服务。",
    "Point this at a mirror if the default endpoint is unreachable.":
        "默认地址无法访问时，可以把它指向镜像站。",
    "The timer keeps running while Islet is in the background, and the countdown follows the system clock so it never drifts.":
        "Islet 在后台时计时依然继续，倒计时以系统时钟为准，不会累积误差。",
    "Items are stored locally on this Mac and never leave your device.":
        "待办事项仅保存在本机，不会上传。",
    "No items yet. Add them from the notch panel.": "还没有条目，可以在刘海面板中添加。",
    "Feels like %lld°": "体感 %lld°",
    "1": "1",
    "3": "3",
    "5": "5",
    "7": "7",
    "—": "—",
}

# 这些 key 在 zh-Hans 下应保持与英文一致（品牌名 / URL / 技术术语）
KEEP_AS_IS = {
    "https://github.com/pear-devs/pear-desktop",
    "View on GitHub: pear-devs/pear-desktop",
    "GitHub",
}


def collated_keys(keys: list[str]) -> list[str]:
    """按 Xcode 使用的 ICU 排序规则排列 key（localizedStandardCompare）。"""
    try:
        result = subprocess.run(
            ["swift", str(COLLATE)],
            input=json.dumps(keys).encode("utf-8"),
            capture_output=True,
        )
        if result.returncode == 0:
            return json.loads(result.stdout.decode("utf-8"))
    except Exception:
        pass
    # 回退到不区分大小写的排序，保证脚本在无 Swift 环境下仍可运行
    return sorted(keys, key=lambda k: (k.lower(), k))


def write_catalog(catalog: dict) -> None:
    """按 Xcode 的 xcstrings 序列化风格写回文件（键名冒号前带空格、无尾换行）。"""
    text = json.dumps(catalog, ensure_ascii=False, indent=2)
    # 只改写行首的对象键分隔符，避免误伤字符串值里的 ": "
    text = re.sub(r'(?m)^(\s*)("(?:[^"\\]|\\.)*"):', r'\1\2 :', text)
    CATALOG.write_text(text, encoding="utf-8")


def main() -> int:
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    strings = catalog["strings"]

    # 1) 审校/补齐已有 key 的 zh-Hans
    applied = 0
    for key, entry in strings.items():
        zh = TRANSLATIONS.get(key)
        if zh is None:
            continue
        locs = entry.setdefault("localizations", {})
        unit = locs.setdefault("zh-Hans", {}).setdefault("stringUnit", {})
        if unit.get("value") != zh:
            unit["value"] = zh
            applied += 1
        unit["state"] = "translated"

    # 2) 新增缺失 key
    added = 0
    for key, zh in NEW_KEYS.items():
        if key in strings:
            entry = strings[key]
        else:
            entry = {"localizations": {}}
            strings[key] = entry
            added += 1
        unit = entry.setdefault("localizations", {}).setdefault("zh-Hans", {}).setdefault("stringUnit", {})
        unit["value"] = zh
        unit["state"] = "translated"

    # 3) 删除已被 Islet 取代的上游品牌 key（代码里已不再引用）
    for obsolete in ("Boring Notch", "boring.notch", "Restart Boring Notch"):
        strings.pop(obsolete, None)

    # 4) 排序 + 写回（保持与 Xcode 一致的 ICU 排序，避免无谓 diff）
    ordered_keys = collated_keys(list(strings.keys()))
    catalog["strings"] = {key: strings[key] for key in ordered_keys}
    write_catalog(catalog)

    total = len(catalog["strings"])
    untranslated = [
        k
        for k, v in catalog["strings"].items()
        if v.get("localizations", {}).get("zh-Hans", {}).get("stringUnit", {}).get("value")
        in (None, "")
        and k != ""
    ]
    print(f"zh-Hans 已更新 {applied} 条，新增 {added} 条，总计 {total} 个 key")
    if untranslated:
        print("仍缺中文翻译：")
        for k in untranslated:
            print("  -", repr(k))
        return 1
    print("全部 key 均已完成简体中文翻译")
    return 0


if __name__ == "__main__":
    sys.exit(main())
