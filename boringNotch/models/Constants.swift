//
//  Constants.swift
//  boringNotch
//
//  Created by Richard Kunkli on 2024. 10. 17..
//

import SwiftUI
import Defaults

let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.islet.app"
let spacing: CGFloat = 16

enum CalendarSelectionState: Codable, Defaults.Serializable {
    case all
    case selected(Set<String>)
}

enum HideNotchOption: String, Defaults.Serializable {
    case always
    case nowPlayingOnly
    case never
}

// Define notification names at file scope
extension Notification.Name {
    static let mediaControllerChanged = Notification.Name("mediaControllerChanged")
}

// Media controller types for selection in settings
enum MediaControllerType: String, CaseIterable, Identifiable, Defaults.Serializable {
    case nowPlaying = "Now Playing"
    case appleMusic = "Apple Music"
    case spotify = "Spotify"
    case youtubeMusic = "YouTube Music"
    case neteaseMusic = "NetEase Cloud Music"
    case qqMusic = "QQ Music"

    var id: String { self.rawValue }

    /// Localized name shown in the settings picker and the onboarding list.
    var displayName: LocalizedStringKey {
        switch self {
        case .nowPlaying: return "Now Playing"
        case .appleMusic: return "Apple Music"
        case .spotify: return "Spotify"
        case .youtubeMusic: return "YouTube Music"
        case .neteaseMusic: return "NetEase Cloud Music"
        case .qqMusic: return "QQ Music"
        }
    }
}

// Sneak peek styles for selection in settings
enum SneakPeekStyle: String, CaseIterable, Identifiable, Defaults.Serializable {
    case standard = "Default"
    case inline = "Inline"

    var id: String { self.rawValue }

    var displayName: LocalizedStringKey {
        switch self {
        case .standard: return "Default"
        case .inline: return "Inline"
        }
    }
}

// Action to perform when Option (⌥) is held while pressing media keys
enum OptionKeyAction: String, CaseIterable, Identifiable, Defaults.Serializable {
    case openSettings = "Open System Settings"
    case showHUD = "Show HUD"
    case none = "No Action"

    var id: String { self.rawValue }

    var displayName: LocalizedStringKey {
        switch self {
        case .openSettings: return "Open System Settings"
        case .showHUD: return "Show HUD"
        case .none: return "No Action"
        }
    }
}

// 刘海内歌词的展示方式
enum LyricsDisplayMode: String, CaseIterable, Identifiable, Defaults.Serializable {
    /// 单行：只显示当前一行（与上游行为一致）
    case singleLine = "Single line"
    /// 滚动：显示当前行及前后若干行，逐行滚动
    case scrolling = "Scrolling"
    /// 卡拉OK：当前行逐字高亮
    case karaoke = "Karaoke"
    /// 弹幕：左下角显示当前句 + 下一句（对标 Nook X 流光歌词）
    case danmaku = "Danmaku"

    var id: String { self.rawValue }

    var displayName: LocalizedStringKey {
        switch self {
        case .singleLine: return "Single line"
        case .scrolling: return "Scrolling"
        case .karaoke: return "Karaoke"
        case .danmaku: return "Danmaku"
        }
    }
}

/// 效率卡片背景风格（对标 Nook X 主题模式）。
enum CardStyle: String, CaseIterable, Identifiable, Defaults.Serializable {
    /// 纯黑微亮底 + 细描边
    case plain = "Plain"
    /// 专辑主色渐变
    case gradient = "Gradient"
    /// 液态玻璃材质
    case liquidGlass = "Liquid Glass"

    var id: String { self.rawValue }

    var displayName: LocalizedStringKey {
        switch self {
        case .plain: return "Plain"
        case .gradient: return "Gradient"
        case .liquidGlass: return "Liquid Glass"
        }
    }
}

extension Defaults.Keys {
    // MARK: General
    static let menubarIcon = Key<Bool>("menubarIcon", default: false)
    static let showOnAllDisplays = Key<Bool>("showOnAllDisplays", default: false)
    static let automaticallySwitchDisplay = Key<Bool>("automaticallySwitchDisplay", default: true)
    
    // MARK: Behavior
    static let minimumHoverDuration = Key<TimeInterval>("minimumHoverDuration", default: 0.3)
    static let enableHaptics = Key<Bool>("enableHaptics", default: true)
    static let openNotchOnHover = Key<Bool>("openNotchOnHover", default: true)
    static let extendHoverArea = Key<Bool>("extendHoverArea", default: false)
    static let notchHeightMode = Key<WindowHeightMode>(
        "notchHeightMode",
        default: WindowHeightMode.matchRealNotchSize
    )
    static let nonNotchHeightMode = Key<WindowHeightMode>(
        "nonNotchHeightMode",
        default: WindowHeightMode.matchMenuBar
    )
    static let nonNotchHeight = Key<CGFloat>("nonNotchHeight", default: 32)
    static let notchHeight = Key<CGFloat>("notchHeight", default: 32)

    // MARK: 效率面板（对标 Nook X：宽度/高度参数可调）
    /// 展开态宽度（卡片看板布局的画布宽度）
    /// 展开态高度（卡片看板需要两行内容，比基座的 190 更高）
    /// 卡片背景风格
    static let cardStyle = Key<CardStyle>("cardStyle", default: .plain)
    /// 锁定展开：开启后鼠标移出、通知结束都不自动收起
    static let keepNotchExpanded = Key<Bool>("keepNotchExpanded", default: false)
    /// 是否在刘海头部显示锁定展开按钮
    static let showKeepNotchExpandedToggle = Key<Bool>("showKeepNotchExpandedToggle", default: true)
    /// 收起态宽组件条（对标 Nook X 的标志性形态）。默认开启。
    /// 时钟/音乐/网速常驻，天气与番茄钟自动跟随各自模块开关——不再逐块设编排开关
    static let compactWidgetBar = Key<Bool>("compactWidgetBar", default: true)
    /// 空闲表情：音乐槽的眨眼替身，有独立开关（此前无任何开关可关）
    static let widgetBarShowIdleFace = Key<Bool>("widgetBarShowIdleFace", default: true)

    // MARK: 快捷启动（对标 Nook X 组件）
    static let enableQuickLaunch = Key<Bool>("enableQuickLaunch", default: true)
    /// 钉住的应用（bundle ID，顺序即显示顺序）
    // 默认钉住本机系统应用（2026-12-15 以用户本机配置烘焙），新装开箱即有快捷启动
    static let quickLaunchApps = Key<[String]>("quickLaunchApps", default: [
        "com.apple.calculator", "com.apple.TextEdit", "com.apple.Notes",
        "com.apple.freeform", "com.apple.Photos", "com.apple.chess",
        "com.apple.stocks", "com.apple.weather", "com.apple.Dictionary",
        "com.apple.exposelauncher", "com.oray.sunlogin.macclient",
        "com.apple.Stickies", "com.apple.findmy", "com.apple.Magnifier",
    ])
    //static let openLastTabByDefault = Key<Bool>("openLastTabByDefault", default: false)
    static let showOnLockScreen = Key<Bool>("showOnLockScreen", default: false)
    static let hideFromScreenRecording = Key<Bool>("hideFromScreenRecording", default: false)
    
    // MARK: Appearance
    //static let alwaysShowTabs = Key<Bool>("alwaysShowTabs", default: true)
    static let settingsIconInNotch = Key<Bool>("settingsIconInNotch", default: true)
    static let lightingEffect = Key<Bool>("lightingEffect", default: true)
    static let enableShadow = Key<Bool>("enableShadow", default: true)
    static let cornerRadiusScaling = Key<Bool>("cornerRadiusScaling", default: true)

    static let showCalendar = Key<Bool>("showCalendar", default: true)
    static let hideCompletedReminders = Key<Bool>("hideCompletedReminders", default: true)
    static let sliderColor = Key<SliderColorEnum>(
        "sliderUseAlbumArtColor",
        default: SliderColorEnum.white
    )
    static let playerColorTinting = Key<Bool>("playerColorTinting", default: true)
    static let useMusicVisualizer = Key<Bool>("useMusicVisualizer", default: true)
    
    // MARK: Gestures
    static let enableGestures = Key<Bool>("enableGestures", default: true)
    static let closeGestureEnabled = Key<Bool>("closeGestureEnabled", default: true)
    static let gestureSensitivity = Key<CGFloat>("gestureSensitivity", default: 200.0)
    
    // MARK: Media playback
    static let coloredSpectrogram = Key<Bool>("coloredSpectrogram", default: true)
    static let enableSneakPeek = Key<Bool>("enableSneakPeek", default: false)
    static let sneakPeekStyles = Key<SneakPeekStyle>("sneakPeekStyles", default: .standard)
    static let waitInterval = Key<Double>("waitInterval", default: 3)
    /// 「显示音乐」总闸：展开音乐卡 + 收起实时活动 + 组件条音乐槽。
    /// 历史上由 coordinator 的 @AppStorage 写同名键，这里注册同一键名共用存储
    static let musicLiveActivityEnabled = Key<Bool>("musicLiveActivityEnabled", default: false)
    static let enableLyrics = Key<Bool>("enableLyrics", default: false)
    static let musicControlSlots = Key<[MusicControlButton]>(
        "musicControlSlots",
        default: MusicControlButton.defaultLayout
    )
    static let musicControlSlotLimit = Key<Int>(
        "musicControlSlotLimit",
        default: MusicControlButton.defaultLayout.count
    )

    // MARK: Lyrics
    /// 歌词偏移校准（秒）。正值表示歌词延后显示。
    static let lyricsOffset = Key<Double>("lyricsOffset", default: 0)
    /// 网易云音乐搜索接口地址（可换源）
    static let lyricsNetEaseSearchEndpoint = Key<String>(
        "lyricsNetEaseSearchEndpoint",
        default: "https://music.163.com/api/search/get/web"
    )
    /// 网易云音乐歌词接口地址（可换源）
    static let lyricsNetEaseLyricEndpoint = Key<String>(
        "lyricsNetEaseLyricEndpoint",
        default: "https://music.163.com/api/song/lyric"
    )
    /// LRCLIB 兜底接口地址（可换源）
    static let lyricsLRCLibEndpoint = Key<String>(
        "lyricsLRCLibEndpoint",
        default: "https://lrclib.net/api/get"
    )
    static let lyricsUseNetEase = Key<Bool>("lyricsUseNetEase", default: true)
    static let lyricsUseAppleMusic = Key<Bool>("lyricsUseAppleMusic", default: true)
    static let lyricsUseLocalFiles = Key<Bool>("lyricsUseLocalFiles", default: true)
    static let lyricsUseLRCLib = Key<Bool>("lyricsUseLRCLib", default: true)
    /// 刘海内歌词显示模式
    static let lyricsDisplayMode = Key<LyricsDisplayMode>(
        "lyricsDisplayMode",
        default: .singleLine
    )

    // MARK: Weather
    static let enableWeather = Key<Bool>("enableWeather", default: true)
    /// 手动选择的城市名（为空表示使用定位）
    static let weatherCity = Key<String>("weatherCity", default: "")
    static let weatherForecastDays = Key<Int>("weatherForecastDays", default: 3)
    static let weatherRefreshInterval = Key<Double>("weatherRefreshInterval", default: 1800)
    static let weatherOpenMeteoEndpoint = Key<String>(
        "weatherOpenMeteoEndpoint",
        default: "https://api.open-meteo.com/v1/forecast"
    )

    // MARK: 设备卡片
    static let enableDeviceCard = Key<Bool>("enableDeviceCard", default: true)

    /// 看板卡片显示顺序（拖拽调整）。默认 = 设备/日历/天气/番茄钟 各 1 格
    /// 排满一行（2026-12-15 用户定稿的默认刘海配置）
    static let dashboardCardOrder = Key<[String]>(
        "dashboardCardOrder",
        default: ["device", "calendar", "weather", "music"])
    /// 看板卡片宽度格数（1~4 格）；默认四卡全部 1 格
    static let dashboardCardSpans = Key<[String: Int]>(
        "dashboardCardSpans",
        default: ["device": 1, "calendar": 1, "weather": 1, "pomodoro": 1, "music": 1])
    /// 收起条时钟旁的小图标序列（表情/小猫/小狗/小兔/熊猫，可多选）
    /// 收起条空闲占位的样式（音乐 logo 的空闲替身）
    /// 看板行高（90~130，滑条边界即高度上限）

    // MARK: 通知未读（Dock 角标）

    /// 是否在岛上显示未读提醒（关掉则完全不请求辅助功能权限）
    static let notificationsOnIsland = Key<Bool>("notificationsOnIsland", default: true)
    /// 未读白名单（空 = 全部 App 都显示）
    // 默认白名单为用户本机配置烘焙（国内常用 IM）
    static let notificationAppWhitelist = Key<[String]>("notificationAppWhitelist", default: [
        "com.tencent.xinWeChat", "com.tencent.qq",
        "com.electron.lark", "com.electron.lark.helper",
    ])
    /// 已见过的带角标 App（bundleID 注册表，只增不减）：设置页「监听的应用」
    /// 固定列表用——取消勾选的 App 行必须还在，否则勾不回来
    static let notificationKnownApps = Key<[String]>("notificationKnownApps", default: [])

    // MARK: AI 审批（AI 编码工具的权限弹窗上岛）

    /// 总开关：关掉则完全不启动本地审批服务，hook 脚本自动回落终端弹窗
    static let aiApprovalsEnabled = Key<Bool>("aiApprovalsEnabled", default: true)
    /// 「总是允许」规则（"项目路径|工具名"；命中后不再打扰，直接放行）
    static let aiApprovalAlwaysAllow = Key<[String]>("aiApprovalAlwaysAllow", default: [])

    // MARK: 组件分组（一个主题 = 一张组合卡）
    /// 哪些组件分组启用（key = WidgetGroupID.rawValue）
    static let widgetGroupsEnabled = Key<[String: Bool]>("widgetGroupsEnabled", default: [:])
    /// 每个分组勾选了哪些指标（key = WidgetGroupID.rawValue，value = 指标 id 数组）
    // 各卡读数默认配置（用户本机烘焙：设备四项 / 天气四项）
    static let widgetGroupMetrics = Key<[String: [String]]>("widgetGroupMetrics", default: [
        "device": ["cpu", "gpu", "memory", "battery"],
        "weather": ["temperature", "apparent", "humidity", "precipitation"],
    ])

    // MARK: 岛行为
    /// 健康提醒 / 番茄钟事件在岛上展开显示（全屏隐藏已是固定行为，无需开关）
    static let islandNotifications = Key<Bool>("islandNotifications", default: true)

    // MARK: Pomodoro
    static let enablePomodoro = Key<Bool>("enablePomodoro", default: true)
    static let pomodoroWorkMinutes = Key<Int>("pomodoroWorkMinutes", default: 25)
    static let pomodoroShortBreakMinutes = Key<Int>("pomodoroShortBreakMinutes", default: 5)
    static let pomodoroLongBreakMinutes = Key<Int>("pomodoroLongBreakMinutes", default: 15)
    static let pomodoroLongBreakInterval = Key<Int>("pomodoroLongBreakInterval", default: 4)
    static let pomodoroAutoStartBreaks = Key<Bool>("pomodoroAutoStartBreaks", default: true)
    static let pomodoroCompletedToday = Key<Int>("pomodoroCompletedToday", default: 0)
    static let pomodoroCountDate = Key<String>("pomodoroCountDate", default: "")
    static let pomodoroStreak = Key<Int>("pomodoroStreak", default: 0)

    // MARK: Todo（并入日历卡，独立卡片开关已删）


    // MARK: Mirror
    /// 画面左右镜像（镜子体验默认开）
    static let isMirrored = Key<Bool>("isMirrored", default: true)
    /// 数字变焦 1.0–2.0
    static let mirrorZoom = Key<Double>("mirrorZoom", default: 1.0)
    /// 填满（裁边）/ 完整（留黑边）
    static let mirrorFill = Key<Bool>("mirrorFill", default: true)

    // MARK: Front app
    /// 是否显示「前台应用」卡（当前 App + 今日使用时长）
    static let showFrontAppCard = Key<Bool>("showFrontAppCard", default: false)
    /// 今日使用时长（bundleID → 秒），按 frontAppUsageDate 跨天清零
    static let frontAppUsage = Key<[String: Double]>("frontAppUsage", default: [:])
    static let frontAppUsageDate = Key<String>("frontAppUsageDate", default: "")

    // MARK: Health reminders
    static let enableWaterReminder = Key<Bool>("enableWaterReminder", default: true)
    static let waterReminderInterval = Key<Int>("waterReminderInterval", default: 30)
    static let enableStretchReminder = Key<Bool>("enableStretchReminder", default: true)
    static let stretchReminderInterval = Key<Int>("stretchReminderInterval", default: 60)
    
    // MARK: Battery
    static let showPowerStatusNotifications = Key<Bool>("showPowerStatusNotifications", default: true)
    static let showBatteryIndicator = Key<Bool>("showBatteryIndicator", default: true)
    static let showBatteryPercentage = Key<Bool>("showBatteryPercentage", default: true)
    static let showPowerStatusIcons = Key<Bool>("showPowerStatusIcons", default: true)

    // MARK: HUD
    static let hudReplacement = Key<Bool>("hudReplacement", default: false)
    static let inlineHUD = Key<Bool>("inlineHUD", default: false)
    static let enableGradient = Key<Bool>("enableGradient", default: false)
    static let systemEventIndicatorShadow = Key<Bool>("systemEventIndicatorShadow", default: false)
    static let systemEventIndicatorUseAccent = Key<Bool>("systemEventIndicatorUseAccent", default: false)
    static let showOpenNotchHUD = Key<Bool>("showOpenNotchHUD", default: true)
    static let showOpenNotchHUDPercentage = Key<Bool>("showOpenNotchHUDPercentage", default: true)
    static let showClosedNotchHUDPercentage = Key<Bool>("showClosedNotchHUDPercentage", default: false)
    // Option key modifier behaviour for media keys
    static let optionKeyAction = Key<OptionKeyAction>("optionKeyAction", default: OptionKeyAction.openSettings)
    
    // MARK: Shelf
    static let boringShelf = Key<Bool>("boringShelf", default: true)
    static let openShelfByDefault = Key<Bool>("openShelfByDefault", default: true)
    static let quickShareProvider = Key<String>("quickShareProvider", default: QuickShareProvider.defaultProvider.id)
    static let copyOnDrag = Key<Bool>("copyOnDrag", default: false)
    static let autoRemoveShelfItems = Key<Bool>("autoRemoveShelfItems", default: false)
    static let expandedDragDetection = Key<Bool>("expandedDragDetection", default: true)
    
    // MARK: Calendar
    static let calendarSelectionState = Key<CalendarSelectionState>("calendarSelectionState", default: .all)
    static let hideAllDayEvents = Key<Bool>("hideAllDayEvents", default: false)
    static let showFullEventTitles = Key<Bool>("showFullEventTitles", default: false)
    static let autoScrollToNextEvent = Key<Bool>("autoScrollToNextEvent", default: true)
    
    // MARK: Fullscreen Media Detection
    static let hideNotchOption = Key<HideNotchOption>("hideNotchOption", default: .nowPlayingOnly)
    
    // MARK: Media Controller
    static let mediaController = Key<MediaControllerType>("mediaController", default: .nowPlaying)
    
    // MARK: Advanced Settings
    static let useCustomAccentColor = Key<Bool>("useCustomAccentColor", default: false)
    static let customAccentColorData = Key<Data?>("customAccentColorData", default: nil)
    // Show or hide the title bar
    static let hideTitleBar = Key<Bool>("hideTitleBar", default: true)
    
    // Helper to determine the default media controller
    // 键默认值在静态注册时求值，此时 MediaRemote 弃用检测（异步）必然尚未
    // 完成——isNowPlayingDeprecated 恒为 false，等价于直接返回 .nowPlaying；
    // 检测完成后 setActiveControllerBasedOnPreference 会纠正实际控制器
    static var defaultMediaController: MediaControllerType {
        .nowPlaying
    }

    static let didClearLegacyURLCacheV1 = Key<Bool>("didClearLegacyURLCache_v1", default: false)
}
