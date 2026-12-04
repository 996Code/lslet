//
//  Constants.swift
//  boringNotch
//
//  Created by Richard Kunkli on 2024. 10. 17..
//

import SwiftUI
import Defaults

private let availableDirectories = FileManager
    .default
    .urls(for: .documentDirectory, in: .userDomainMask)
let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
let bundleIdentifier = Bundle.main.bundleIdentifier!
let appVersion = "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))"

let temporaryDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
let spacing: CGFloat = 16

struct CustomVisualizer: Codable, Hashable, Equatable, Defaults.Serializable {
    let UUID: UUID
    var name: String
    var url: URL
    var speed: CGFloat = 1.0
}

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
    static let menubarIcon = Key<Bool>("menubarIcon", default: true)
    static let showOnAllDisplays = Key<Bool>("showOnAllDisplays", default: false)
    static let automaticallySwitchDisplay = Key<Bool>("automaticallySwitchDisplay", default: true)
    static let releaseName = Key<String>("releaseName", default: "Flying Rabbit 🐇🪽")
    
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
    static let expandedWidth = Key<Double>("expandedWidth", default: 640)
    /// 展开态高度（卡片看板需要两行内容，比基座的 190 更高）
    static let expandedHeight = Key<Double>("expandedHeight", default: 320)
    /// 卡片背景风格
    static let cardStyle = Key<CardStyle>("cardStyle", default: .plain)
    /// 锁定展开：开启后鼠标移出、通知结束都不自动收起
    static let keepNotchExpanded = Key<Bool>("keepNotchExpanded", default: false)
    /// 是否在刘海头部显示锁定展开按钮
    static let showKeepNotchExpandedToggle = Key<Bool>("showKeepNotchExpandedToggle", default: true)
    /// 收起态宽组件条（对标 Nook X 的标志性形态）。默认关闭——收起态保持
    /// 上游原版行为，想要组件条的用户在 设置→外观→组件条 里打开。
    static let compactWidgetBar = Key<Bool>("compactWidgetBar", default: false)
    /// 组件条排版：各组件的显示开关（时钟与音乐跟随系统状态，其余按此开关）
    static let widgetBarShowClock = Key<Bool>("widgetBarShowClock", default: true)
    static let widgetBarShowMusic = Key<Bool>("widgetBarShowMusic", default: true)
    static let widgetBarShowWeather = Key<Bool>("widgetBarShowWeather", default: true)
    static let widgetBarShowPomodoro = Key<Bool>("widgetBarShowPomodoro", default: true)
    static let widgetBarShowTodo = Key<Bool>("widgetBarShowTodo", default: true)

    // MARK: 快捷启动 / 速记 / 剪贴板 / AI 对话（对标 Nook X 组件）
    static let enableQuickLaunch = Key<Bool>("enableQuickLaunch", default: false)
    /// 钉住的应用（bundle ID，顺序即显示顺序）
    static let quickLaunchApps = Key<[String]>("quickLaunchApps", default: [])
    static let enableQuickNote = Key<Bool>("enableQuickNote", default: false)
    static let quickNoteText = Key<String>("quickNoteText", default: "")
    static let enableClipboardHistory = Key<Bool>("enableClipboardHistory", default: false)
    /// 最近复制的文本（隐私敏感，仅存本机 Defaults）
    static let clipboardHistory = Key<[String]>("clipboardHistory", default: [])
    static let enableAIChat = Key<Bool>("enableAIChat", default: false)
    /// OpenAI 兼容接口配置（DeepSeek / 通义兼容模式 / 自定义）
    static let aiBaseURL = Key<String>("aiBaseURL", default: "https://api.deepseek.com/v1")
    static let aiAPIKey = Key<String>("aiAPIKey", default: "")
    static let aiModel = Key<String>("aiModel", default: "deepseek-chat")
    //static let openLastTabByDefault = Key<Bool>("openLastTabByDefault", default: false)
    static let showOnLockScreen = Key<Bool>("showOnLockScreen", default: false)
    static let hideFromScreenRecording = Key<Bool>("hideFromScreenRecording", default: false)
    
    // MARK: Appearance
    static let showEmojis = Key<Bool>("showEmojis", default: false)
    //static let alwaysShowTabs = Key<Bool>("alwaysShowTabs", default: true)
    static let showMirror = Key<Bool>("showMirror", default: false)
    static let mirrorShape = Key<MirrorShapeEnum>("mirrorShape", default: MirrorShapeEnum.rectangle)
    static let settingsIconInNotch = Key<Bool>("settingsIconInNotch", default: true)
    static let lightingEffect = Key<Bool>("lightingEffect", default: true)
    static let enableShadow = Key<Bool>("enableShadow", default: true)
    static let cornerRadiusScaling = Key<Bool>("cornerRadiusScaling", default: true)

    static let showNotHumanFace = Key<Bool>("showNotHumanFace", default: false)
    static let tileShowLabels = Key<Bool>("tileShowLabels", default: false)
    static let showCalendar = Key<Bool>("showCalendar", default: false)
    static let hideCompletedReminders = Key<Bool>("hideCompletedReminders", default: true)
    static let sliderColor = Key<SliderColorEnum>(
        "sliderUseAlbumArtColor",
        default: SliderColorEnum.white
    )
    static let playerColorTinting = Key<Bool>("playerColorTinting", default: true)
    static let useMusicVisualizer = Key<Bool>("useMusicVisualizer", default: true)
    static let customVisualizers = Key<[CustomVisualizer]>("customVisualizers", default: [])
    static let selectedVisualizer = Key<CustomVisualizer?>("selectedVisualizer", default: nil)
    
    // MARK: Gestures
    static let enableGestures = Key<Bool>("enableGestures", default: true)
    static let closeGestureEnabled = Key<Bool>("closeGestureEnabled", default: true)
    static let gestureSensitivity = Key<CGFloat>("gestureSensitivity", default: 200.0)
    
    // MARK: Media playback
    static let coloredSpectrogram = Key<Bool>("coloredSpectrogram", default: true)
    static let enableSneakPeek = Key<Bool>("enableSneakPeek", default: false)
    static let sneakPeekStyles = Key<SneakPeekStyle>("sneakPeekStyles", default: .standard)
    static let waitInterval = Key<Double>("waitInterval", default: 3)
    static let showShuffleAndRepeat = Key<Bool>("showShuffleAndRepeat", default: false)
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
    static let enableWeather = Key<Bool>("enableWeather", default: false)
    /// 手动选择的城市名（为空表示使用定位）
    static let weatherCity = Key<String>("weatherCity", default: "")
    static let weatherUseQWeather = Key<Bool>("weatherUseQWeather", default: false)
    static let weatherQWeatherKey = Key<String>("weatherQWeatherKey", default: "")
    static let weatherForecastDays = Key<Int>("weatherForecastDays", default: 3)
    static let weatherRefreshInterval = Key<Double>("weatherRefreshInterval", default: 1800)
    static let weatherOpenMeteoEndpoint = Key<String>(
        "weatherOpenMeteoEndpoint",
        default: "https://api.open-meteo.com/v1/forecast"
    )

    // MARK: Pomodoro
    static let enablePomodoro = Key<Bool>("enablePomodoro", default: false)
    static let pomodoroWorkMinutes = Key<Int>("pomodoroWorkMinutes", default: 25)
    static let pomodoroShortBreakMinutes = Key<Int>("pomodoroShortBreakMinutes", default: 5)
    static let pomodoroLongBreakMinutes = Key<Int>("pomodoroLongBreakMinutes", default: 15)
    static let pomodoroLongBreakInterval = Key<Int>("pomodoroLongBreakInterval", default: 4)
    static let pomodoroAutoStartBreaks = Key<Bool>("pomodoroAutoStartBreaks", default: true)
    static let pomodoroSoundEnabled = Key<Bool>("pomodoroSoundEnabled", default: true)
    static let pomodoroCompletedToday = Key<Int>("pomodoroCompletedToday", default: 0)
    static let pomodoroStreak = Key<Int>("pomodoroStreak", default: 0)

    // MARK: Todo
    static let enableTodo = Key<Bool>("enableTodo", default: false)
    static let todoItems = Key<[TodoItem]>("todoItems", default: [])
    static let todoShowInNotch = Key<Bool>("todoShowInNotch", default: true)

    // MARK: Health reminders
    static let enableWaterReminder = Key<Bool>("enableWaterReminder", default: false)
    static let waterReminderInterval = Key<Int>("waterReminderInterval", default: 45)
    static let enableStretchReminder = Key<Bool>("enableStretchReminder", default: false)
    static let stretchReminderInterval = Key<Int>("stretchReminderInterval", default: 60)
    static let enableSleepReminder = Key<Bool>("enableSleepReminder", default: false)
    static let sleepReminderHour = Key<Int>("sleepReminderHour", default: 23)
    static let sleepReminderMinute = Key<Int>("sleepReminderMinute", default: 0)
    static let healthReminderSound = Key<Bool>("healthReminderSound", default: true)
    
    // MARK: Battery
    static let showPowerStatusNotifications = Key<Bool>("showPowerStatusNotifications", default: true)
    static let showBatteryIndicator = Key<Bool>("showBatteryIndicator", default: true)
    static let showBatteryPercentage = Key<Bool>("showBatteryPercentage", default: true)
    static let showPowerStatusIcons = Key<Bool>("showPowerStatusIcons", default: true)
    
    // MARK: Downloads
    static let enableDownloadListener = Key<Bool>("enableDownloadListener", default: true)
    static let enableSafariDownloads = Key<Bool>("enableSafariDownloads", default: true)
    static let selectedDownloadIndicatorStyle = Key<DownloadIndicatorStyle>("selectedDownloadIndicatorStyle", default: DownloadIndicatorStyle.progress)
    static let selectedDownloadIconStyle = Key<DownloadIconStyle>("selectedDownloadIconStyle", default: DownloadIconStyle.onlyAppIcon)
    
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
    static let shelfTapToOpen = Key<Bool>("shelfTapToOpen", default: true)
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
    static let mediaController = Key<MediaControllerType>("mediaController", default: defaultMediaController)
    
    // MARK: Advanced Settings
    static let useCustomAccentColor = Key<Bool>("useCustomAccentColor", default: false)
    static let customAccentColorData = Key<Data?>("customAccentColorData", default: nil)
    // Show or hide the title bar
    static let hideTitleBar = Key<Bool>("hideTitleBar", default: true)
    
    // Helper to determine the default media controller based on NowPlaying deprecation status
    static var defaultMediaController: MediaControllerType {
        if MusicManager.shared.isNowPlayingDeprecated {
            return .appleMusic
        } else {
            return .nowPlaying
        }
    }

    static let didClearLegacyURLCacheV1 = Key<Bool>("didClearLegacyURLCache_v1", default: false)
}
