//
//  ContentView.swift
//  boringNotchApp
//
//  Created by Harsh Vardhan Goswami  on 02/08/24
//  Modified by Richard Kunkli on 24/08/2024.
//

import AVFoundation
import Combine
import Defaults
import KeyboardShortcuts
import SwiftUI

@MainActor
struct ContentView: View {
    @EnvironmentObject var vm: BoringViewModel
    /// 系统「减少动态效果」开启时，岛身动画改为近乎瞬时（无障碍）
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var brightnessManager = BrightnessManager.shared
    @ObservedObject var volumeManager = VolumeManager.shared
    @ObservedObject var weatherManager = WeatherManager.shared
    @ObservedObject var pomodoroManager = PomodoroManager.shared
    @ObservedObject var approvalHub = ApprovalHub.shared
    @ObservedObject var fullscreenMonitor = FullscreenMonitor.shared
    @State private var hoverTask: Task<Void, Never>?
    /// 最近一次打开岛身的时刻：展开动画中鼠标移出边界是常见路径，
    /// 不能据此误收（等动画追上鼠标后再按正常的 hover-exit 收起）
    @State private var openedAt = Date.distantPast
    /// 最近一次打开岛身的时刻（展开动画期间忽略 hover-exit 误收）
    @State private var isHovering: Bool = false
    @State private var anyDropDebounceTask: Task<Void, Never>?

    @State private var gestureProgress: CGFloat = .zero

    @State private var haptics: Bool = false

    @Namespace var albumArtNamespace

    @Default(.useMusicVisualizer) var useMusicVisualizer

    @Default(.enableWeather) private var enableWeather
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.showCalendar) private var showCalendar

    /// 内容宽度（恒等于窗口宽 640）：根视图已改为铺满窗口（见下方 frame 注释），
    /// 只有「铺满整窗的浮层」需要这个宽度，高度不再由 SwiftUI 决定。
    var fullContentWidth: CGFloat {
        currentViewContentSize().width
    }

    /// 审批卡纵向位置：收起态贴刘海下沿；展开态贴**当前 tab 内容底缘之下**——
    /// 窗口打开态恒为最高 tab 高（updateWindowSize），面板下方有大片透明区，
    /// 卡放那里既不盖看板内容、也不用改窗口尺寸。只有镜子（内容=窗口高、
    /// 下方没有透明区）才回落到「内容底缘内 64pt」的旧摆位。
    private var approvalBannerY: CGFloat {
        guard vm.notchState == .open else {
            return vm.effectiveClosedNotchHeight + 8
        }
        let contentHeight = currentViewContentSize().height
        let roomBelow = openWindowHeight() - contentHeight
        if roomBelow >= 80 {
            return contentHeight + 8
        }
        return max(vm.effectiveClosedNotchHeight + 8, contentHeight - 64)
    }

    // Shared interactive spring for movement/resizing to avoid conflicting animations
    private let animationSpring = Animation.interactiveSpring(response: 0.38, dampingFraction: 0.8, blendDuration: 0)

    private var topCornerRadius: CGFloat {
       ((vm.notchState == .open) && Defaults[.cornerRadiusScaling])
                ? cornerRadiusInsets.opened.top
                : cornerRadiusInsets.closed.top
    }

    private var currentNotchShape: NotchShape {
        NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: ((vm.notchState == .open) && Defaults[.cornerRadiusScaling])
                ? cornerRadiusInsets.opened.bottom
                : cornerRadiusInsets.closed.bottom
        )
    }

    private var computedChinWidth: CGFloat {
        var chinWidth: CGFloat = vm.closedNotchSize.width

        if coordinator.expandingView.type == .battery && coordinator.expandingView.show
            && vm.notchState == .closed && Defaults[.showPowerStatusNotifications]
        {
            chinWidth = 640
        } else if (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
            && vm.notchState == .closed && (musicManager.isPlaying || !musicManager.isPlayerIdle)
            && coordinator.musicLiveActivityEnabled && !vm.hideOnClosed
        {
            chinWidth += (2 * max(0, vm.effectiveClosedNotchHeight - 12) + 20)
        }

        return chinWidth
    }

    var body: some View {
        // Calculate scale based on gesture progress only
        let gestureScale: CGFloat = {
            guard gestureProgress != 0 else { return 1.0 }
            let scaleFactor = 1.0 + gestureProgress * 0.01
            return max(0.6, scaleFactor)
        }()
        
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                let mainLayout = NotchLayout()
                    .frame(alignment: .top)
                    .padding(
                        .horizontal,
                        vm.notchState == .open
                        ? Defaults[.cornerRadiusScaling]
                        ? (cornerRadiusInsets.opened.top) : (cornerRadiusInsets.opened.bottom)
                        : cornerRadiusInsets.closed.bottom
                    )
                    .padding([.horizontal, .bottom], vm.notchState == .open ? 8 : 0)
                    .background(.black)
                    .clipShape(currentNotchShape)
                    // 收起态歌词弹幕：渲染在刘海形状下方的透明区域（对标 Nook X 左下角弹幕）
                    .overlay(alignment: .top) {
                        if closedDanmakuVisible {
                            DanmakuLyricsView(width: max(vm.closedNotchSize.width - 10, 170), compact: true)
                                .offset(y: vm.effectiveClosedNotchHeight + 6)
                                .allowsHitTesting(false)
                        }
                    }
                    .padding(
                        .bottom,
                        vm.effectiveClosedNotchHeight == 0 ? 10 : 0
                    )
                
                mainLayout
                    // 顶部对齐：展开内容不足 190pt 时也要贴住菜单栏，而不是悬浮在窗口中央
                    .frame(height: vm.notchState == .open ? vm.notchSize.height : nil, alignment: .top)
                    .conditionalModifier(true) { view in
                        let openAnimation: Animation = reduceMotion
                            ? .linear(duration: 0.06)
                            : .spring(response: 0.42, dampingFraction: 0.8, blendDuration: 0)
                        let closeAnimation: Animation = reduceMotion
                            ? .linear(duration: 0.06)
                            : .spring(response: 0.45, dampingFraction: 1.0, blendDuration: 0)
                        
                        return view
                            .animation(vm.notchState == .open ? openAnimation : closeAnimation, value: vm.notchState)
                            .animation(reduceMotion ? nil : .smooth, value: gestureProgress)
                    }
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        handleHover(hovering)
                    }
                    .onTapGesture {
                        // 引导期间 handleHover 被 firstLaunch 门禁忽略，点开将无法自动收起，
                        // 所以引导完成前不允许点开刘海
                        guard !coordinator.firstLaunch else { return }
                        doOpen()
                    }
                    .conditionalModifier(Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .down) { translation, phase in
                                handleDownGesture(translation: translation, phase: phase)
                            }
                    }
                    .conditionalModifier(Defaults[.closeGestureEnabled] && Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .up) { translation, phase in
                                handleUpGesture(translation: translation, phase: phase)
                            }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .sharingDidFinish)) { _ in
                        if vm.notchState == .open && !isHovering && !vm.isBatteryPopoverActive {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if self.vm.notchState == .open && !self.isHovering && !self.vm.isBatteryPopoverActive && !SharingStateManager.shared.preventNotchClose {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .onChange(of: fullscreenMonitor.fullscreenScreens) { _, _ in
                        // 前台应用进入全屏时收起小岛（对标 Nook X；按本窗口所在屏判断）
                        if vm.notchState == .open,
                           fullscreenMonitor.isFullscreen(on: vm.screenUUID) {
                            vm.close()
                        }
                    }
                    .onChange(of: coordinator.currentView) { _, newView in
                        // 收起状态点摄像头 tab：自动展开刘海直接进镜子大画面（480），
                        // 否则镜子页会挤进收起态组件条窗口（错位+截断）
                        if newView == .mirror, vm.notchState != .open {
                            vm.open()
                        }
                        guard vm.notchState == .open else { return }
                        // 内层内容高度：镜子 480 / 其余（主页/置物架/快捷启动）同高。
                        // 只改高度、不做整树动画——避免切 tab 时看起来「全部重新渲染」。
                        let targetHeight = currentViewContentSize().height
                        if abs(vm.notchSize.height - targetHeight) > 1 {
                            vm.notchSize.height = targetHeight
                        }
                        // 无条件通知窗口按当前视图重算尺寸并「顶边钉回菜单栏」。
                        // 之前只在高度变化时才发，且窗口尺寸可能被宿主拟合高度缩回
                        // 造成整体下移——现在窗口与内容同源，一次原子重排即可。
                        NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
                    }
                    .onChange(of: vm.notchState) { _, newState in
                        if newState == .closed && isHovering {
                            withAnimation {
                                isHovering = false
                            }
                        }
                        // 展开/收起都通知窗口按「打开态统一高度 / 收起小尺寸」重排。
                        // 打开时窗口一次长到统一高度（多出来的是透明区，视觉无变化），
                        // 之后在打开态里切 tab 就不再改窗口尺寸 → 不会整体重渲染。
                        NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
                    }
                    .onChange(of: vm.isBatteryPopoverActive) {
                        if !vm.isBatteryPopoverActive && !isHovering && vm.notchState == .open && !SharingStateManager.shared.preventNotchClose {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if !self.vm.isBatteryPopoverActive && !self.isHovering && self.vm.notchState == .open && !SharingStateManager.shared.preventNotchClose {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .sensoryFeedback(.alignment, trigger: haptics)
                    .contextMenu {
                        Button("Settings") {
                            DispatchQueue.main.async {
                                SettingsWindowController.shared.showWindow()
                            }
                        }
                        .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
                    }
                if vm.chinHeight > 0 {
                    Rectangle()
                        .fill(Color.black.opacity(0.01))
                        .frame(width: computedChinWidth, height: vm.chinHeight)
                }
            }
        }
        .padding(.bottom, 8)
        // **必须铺满窗口**，不能用「应然高度」作为 maxHeight。
        // 那是 SwiftUI 侧算出的「应然高度」，但窗口高度由 AppDelegate 直接
        // 读 Defaults/NotificationHub 算出、会先落地；而本视图不观察 hub，
        // 未读数变化时不会重算 body —— 于是出现「窗口 192 / 内容 168」的
        // 高度差，根视图被**居中**放进窗口，收起态组件条整体下移 12pt、
        // 悬在菜单栏下方（用户截图：有未读提醒时黑条掉下来一截）。
        // 铺满窗口 + 顶对齐后，任何一侧的高度差都只表现为底部透明区，
        // 岛身/组件条永远贴住屏幕顶边。
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity,
            alignment: .top
        )
        // 收起态组件条（对标 Nook X）：画在窗口透明两翼，黑色岛身贴住物理刘海。
        // 挂在最外层容器上，坐标空间与窗口一致，避免岛身窄条带来的定位偏移；
        // 物理刘海会遮挡屏幕中央像素，组件绝不画进刘海正上方。
        .overlay(alignment: .top) {
            if Defaults[.compactWidgetBar], vm.notchState == .closed,
               !vm.hideOnClosed, widgetBarHasContent {
                CompactWidgetBarView(
                    height: vm.effectiveClosedNotchHeight,
                    notchWidth: vm.closedNotchSize.width,
                    screenUUID: vm.screenUUID
                )
                .frame(width: fullContentWidth)
                // 开合瞬间随刘海形态直接出现/消失：默认的透明度过渡会让
                // 收起态组件条在展开动画里滞留几帧，和长大的面板叠在一起
                .transition(.identity)
                // 组件条内部自己管理命中：黑带/时钟/网速等全部穿透，
                // 只有最右侧的未读槽位可点击（打开未读最多的 App）。
                // 这里不能再挂 allowsHitTesting(false)——父级一旦禁用，
                // 子视图无法重新打开，通知槽位就点不了了。
            }
        }
        // 开合形态衔接：展开期间在「组件条整体轮廓」处垫一块纯黑。
        // 收起态的黑色剪影是整条宽刘海（含两翼），岛身本体却是从窄药丸
        // 长大的——不垫这一块，展开第一帧剪影骤缩成最小刘海，读起来
        // 就是「重新绘制」。垫上后剪影从整条刘海连续长成面板；展开到位
        // 后它被面板黑底完全盖住，收起时随状态同帧移除（岛身黑底同帧
        // 开始收缩，无可见跳变）。不挂任何过渡：外层无 notchState 作用域
        // 的 .animation，插拔即瞬时，正合「第一帧就是整条」的诉求。
        // 必须放 .background（内容下层）：挂 overlay 会盖住面板头部 tab。
        .background(alignment: .top) {
            if vm.notchState == .open {
                let barMetrics = collapsedIslandBarMetrics(screenUUID: vm.screenUUID)
                Color.black
                    .frame(width: barMetrics.width, height: vm.effectiveClosedNotchHeight)
                    .offset(x: barMetrics.offsetX)
                    .allowsHitTesting(false)
            }
        }
        // 岛上通知横幅：刘海正下方的紧凑居中胶囊（番茄钟/健康提醒/置物架反馈触发）
        .overlay(alignment: .top) {
            if coordinator.expandingView.show,
               (coordinator.expandingView.type == .pomodoro
                || coordinator.expandingView.type == .health
                || coordinator.expandingView.type == .shelf),
               vm.notchState == .closed, Defaults[.islandNotifications],
               approvalHub.pending.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: coordinator.expandingView.icon)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white)
                    Text(coordinator.expandingView.message)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 16)
                .frame(height: max(40, vm.effectiveClosedNotchHeight + 10))
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.black.opacity(0.95))
                )
                .offset(y: vm.effectiveClosedNotchHeight + 8)
                .frame(width: fullContentWidth, alignment: .top)
                .allowsHitTesting(false)
            }
        }
        // AI 审批卡：AI 编码工具要执行敏感操作时浮出来，用户点 ✓/✗ 即可
        // 替代终端弹窗。**不自动开岛、不抢焦点**——你多半正在别的 App 里。
        // 收起态贴刘海下方；展开态浮在面板内容底缘，避免盖住头部信息。
        .overlay(alignment: .top) {
            if let request = approvalHub.pending.first {
                ApprovalBannerView(request: request, hub: approvalHub, screenUUID: vm.screenUUID)
                    .offset(y: approvalBannerY)
                    .frame(width: fullContentWidth, alignment: .top)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        // 不用 compositingGroup：它把整个岛身压成单层，任何子视图重绘
        // （读数 1Hz 刷新）都会连带重算 .shadow 阴影 → 底缘阴影 1Hz 闪烁。
        // 去掉后各视图独立合成，阴影层只随形状/开关变化重绘。
        .scaleEffect(
            x: gestureScale,
            y: gestureScale,
            anchor: .top
        )
        .animation(reduceMotion ? nil : .smooth, value: gestureProgress)
        .background(dragDetector)
        .preferredColorScheme(.dark)
        .environmentObject(vm)
        // 组件条可见性推送网速管理器：条不渲染（空闲回落药丸/总开关关）即停采样
        .onChange(of: widgetBarActive) { _, active in
            NetworkSpeedManager.shared.setBarVisible(active)
        }
        .onAppear {
            NetworkSpeedManager.shared.setBarVisible(widgetBarActive)
            NetworkSpeedManager.shared.setConsumer("island", active: vm.notchState == .open)
            NotificationHub.shared.setConsumer("island-open", active: vm.notchState == .open)
        }
        .onChange(of: widgetBarActive) { _, active in
            NotificationHub.shared.setConsumer("island-bar", active: active)
        }
        .onChange(of: vm.notchState) { _, state in
            let open = (state == .open)
            NetworkSpeedManager.shared.setConsumer("island", active: open)
            NotificationHub.shared.setConsumer("island-open", active: open)
        }
        .onChange(of: vm.anyDropZoneTargeting) { _, isTargeted in
            anyDropDebounceTask?.cancel()

            if isTargeted {
                // 引导未完成时不经拖放开岛（同 hover 门禁，防止卡在展开态）
                if vm.notchState == .closed, !coordinator.firstLaunch {
                    coordinator.currentView = .shelf
                    doOpen()
                }
                return
            }

            anyDropDebounceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }

                if vm.dropEvent {
                    vm.dropEvent = false
                    return
                }

                vm.dropEvent = false
                if !SharingStateManager.shared.preventNotchClose {
                    vm.close()
                }
            }
        }
    }

    @ViewBuilder
    func NotchLayout() -> some View {
        VStack(alignment: .leading) {
            VStack(alignment: .leading) {
                if coordinator.helloAnimationRunning {
                    Spacer()
                    HelloAnimation(onFinish: {
                        vm.closeHello()
                    }).frame(
                        width: getClosedNotchSize().width,
                        height: 80
                    )
                    .padding(.top, 40)
                    Spacer()
                } else {
                    if coordinator.expandingView.type == .battery && coordinator.expandingView.show
                        && vm.notchState == .closed && Defaults[.showPowerStatusNotifications]
                    {
                        HStack(spacing: 0) {
                            HStack {
                                Text(batteryModel.statusText)
                                    .font(.subheadline)
                                    .foregroundStyle(.white)
                            }

                            Rectangle()
                                .fill(.black)
                                .frame(width: vm.closedNotchSize.width + 10)

                            HStack {
                                BoringBatteryView(
                                    batteryWidth: 30,
                                    isCharging: batteryModel.isCharging,
                                    isInLowPowerMode: batteryModel.isInLowPowerMode,
                                    isPluggedIn: batteryModel.isPluggedIn,
                                    levelBattery: batteryModel.levelBattery,
                                    isForNotification: true
                                )
                            }
                            .frame(width: 76, alignment: .trailing)
                        }
                        .frame(height: vm.effectiveClosedNotchHeight, alignment: .center)
                      } else if coordinator.sneakPeek.show && Defaults[.inlineHUD] && (coordinator.sneakPeek.type != .music) && (coordinator.sneakPeek.type != .battery) && vm.notchState == .closed {
                          InlineHUD(type: $coordinator.sneakPeek.type, value: $coordinator.sneakPeek.value, icon: $coordinator.sneakPeek.icon, hoverAnimation: $isHovering, gestureProgress: $gestureProgress)
                              .transition(.opacity)
                      } else if (!coordinator.expandingView.show || coordinator.expandingView.type == .music) && vm.notchState == .closed && (musicManager.isPlaying || !musicManager.isPlayerIdle) && coordinator.musicLiveActivityEnabled && !vm.hideOnClosed && !widgetBarActive {
                          // 组件条启用时音乐由两翼 26pt 封面块展示，刘海内不重复
                          MusicLiveActivity()
                              .frame(alignment: .center)

                       } else if vm.notchState == .open {
                           BoringHeader()
                               .frame(height: max(24, vm.effectiveClosedNotchHeight))
                               .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
                       } else if Defaults[.enablePomodoro], pomodoroManager.isRunning, !widgetBarActive {
                           // 番茄钟计时中时在收起状态显示倒计时（组件条启用时由两翼展示，刘海内不重复）
                           // 尺寸必须约束在收起刘海内，否则黑色背景会撑满整个窗口宽度
                           PomodoroCompactView()
                               .frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight, alignment: .center)
                       } else if Defaults[.enableWeather], !widgetBarActive,
                                 weatherManager.snapshot != nil
                                 || weatherManager.isLoading
                                 || weatherManager.lastError != nil {
                           // 空闲时显示当前天气（组件条启用时由两翼展示，刘海内不重复）。
                           // 加载中/失败也占位：此前失败即静默消失，用户分不清网络挂了还是功能没了
                           WeatherCompactView()
                               .frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight, alignment: .center)
                       } else {
                           Rectangle().fill(.clear).frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight)
                       }

                      if coordinator.sneakPeek.show {
                          if (coordinator.sneakPeek.type != .music) && (coordinator.sneakPeek.type != .battery) && !Defaults[.inlineHUD] && vm.notchState == .closed {
                              SystemEventIndicatorModifier(
                                  eventType: $coordinator.sneakPeek.type,
                                  value: $coordinator.sneakPeek.value,
                                  icon: $coordinator.sneakPeek.icon,
                                  sendEventBack: { newVal in
                                      switch coordinator.sneakPeek.type {
                                      case .volume:
                                          VolumeManager.shared.setAbsolute(Float32(newVal))
                                      case .brightness:
                                          BrightnessManager.shared.setAbsolute(value: Float32(newVal))
                                      default:
                                          break
                                      }
                                  }
                              )
                              .padding(.bottom, 10)
                              .padding(.leading, 4)
                              .padding(.trailing, 8)
                          }
                          // Old sneak peek music
                          else if coordinator.sneakPeek.type == .music {
                              if vm.notchState == .closed && !vm.hideOnClosed && Defaults[.sneakPeekStyles] == .standard {
                                  HStack(alignment: .center) {
                                      Image(systemName: "music.note")
                                      GeometryReader { geo in
                                          MarqueeText(.constant(musicManager.songTitle + " - " + musicManager.artistName),  textColor: Defaults[.playerColorTinting] ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.6) : .gray, minDuration: 1, frameWidth: geo.size.width)
                                      }
                                  }
                                  .foregroundStyle(.gray)
                                  .padding(.bottom, 10)
                              }
                          }
                      }
                  }
              }
              .conditionalModifier((coordinator.sneakPeek.show && (coordinator.sneakPeek.type == .music) && vm.notchState == .closed && !vm.hideOnClosed && Defaults[.sneakPeekStyles] == .standard) || (coordinator.sneakPeek.show && (coordinator.sneakPeek.type != .music) && (vm.notchState == .closed))) { view in
                  view
                      .fixedSize()
              }
              .zIndex(2)
            if vm.notchState == .open {
                VStack {
                    switch coordinator.currentView {
                    case .home:
                        // 卡片看板：有效率模块时显示卡片流，否则内部回落经典主页
                        DashboardView(albumArtNamespace: albumArtNamespace)
                    case .shelf:
                        ShelfView()
                    case .launcher:
                        LauncherBoardView()
                    case .mirror:
                        MirrorBoardView()
                    }
                }
                // 不挂可见性过渡（.identity）：外层 .animation(value: notchState)
                // 会给结构性插拔套默认的透明度过渡——开岛瞬间卡片整体淡入，
                // 刘海条与半透明卡片叠一帧，顶部看着像空白（连拍帧实锤）。
                // .identity 后内容从第一帧就在最终位置，随岛身弹簧直接长大。
                .transition(.identity)
                .zIndex(1)
                .allowsHitTesting(vm.notchState == .open)
                .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
            }
        }
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], delegate: GeneralDropTargetDelegate(isTargeted: $vm.generalDropTargeting))
    }

    /// 收起态弹幕歌词的显示条件：开着歌词 + 弹幕模式 + 正在播放 + 收起状态
    private var closedDanmakuVisible: Bool {
        vm.notchState == .closed
            && !vm.hideOnClosed
            && musicManager.isPlaying
            && Defaults[.enableLyrics]
            && Defaults[.lyricsDisplayMode] == .danmaku
    }

    /// 收起态组件条是否有内容（空闲时回落经典小药丸，对标"默认和以前一样"）。
    /// 时钟不作为触发条件——否则组件条会常驻，空闲形态就回不到小药丸了。
    private var widgetBarHasContent: Bool {
        let music = musicManager.isPlaying || !musicManager.isPlayerIdle
        let weather = Defaults[.enableWeather] && weatherManager.snapshot != nil
        let pomodoro = Defaults[.enablePomodoro] && pomodoroManager.isRunning
        // 网速与时钟一样只作附加块——不触发组件条常驻，空闲回落经典小药丸
        return music || weather || pomodoro
    }

    /// 收起态组件条是否处于激活状态（启用 + 收起 + 有内容）。
    /// 激活时刘海内的音乐/天气/番茄钟兜底药丸让位给两翼组件条，避免重复展示。
    private var widgetBarActive: Bool {
        Defaults[.compactWidgetBar] && vm.notchState == .closed && !vm.hideOnClosed && widgetBarHasContent
    }

    @ViewBuilder
    func MusicLiveActivity() -> some View {
        HStack {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .clipped()
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: MusicPlayerImageSizes.cornerRadiusInset.closed)
                )
                .matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
                .frame(
                    width: max(0, vm.effectiveClosedNotchHeight - 12),
                    height: max(0, vm.effectiveClosedNotchHeight - 12)
                )

            Rectangle()
                .fill(.black)
                .overlay(
                    HStack(alignment: .top) {
                        if coordinator.expandingView.show
                            && coordinator.expandingView.type == .music
                        {
                            MarqueeText(
                                .constant(musicManager.songTitle),
                                textColor: Defaults[.coloredSpectrogram]
                                    ? Color(nsColor: musicManager.avgColor) : Color.gray,
                                frameWidth: 100
                            )
                            .opacity(
                                (coordinator.expandingView.show
                                    && Defaults[.sneakPeekStyles] == .inline)
                                    ? 1 : 0
                            )
                            Spacer(minLength: vm.closedNotchSize.width)
                            // Song Artist
                            Text(musicManager.artistName)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundStyle(
                                    Defaults[.coloredSpectrogram]
                                        ? Color(nsColor: musicManager.avgColor)
                                        : Color.gray
                                )
                                .opacity(
                                    (coordinator.expandingView.show
                                        && coordinator.expandingView.type == .music
                                        && Defaults[.sneakPeekStyles] == .inline)
                                        ? 1 : 0
                                )
                        }
                    }
                )
                .frame(
                    width: (coordinator.expandingView.show
                        && coordinator.expandingView.type == .music
                        && Defaults[.sneakPeekStyles] == .inline)
                        ? 380
                        : vm.closedNotchSize.width
                            + -cornerRadiusInsets.closed.top
                )

            HStack {
                if useMusicVisualizer {
                    Rectangle()
                        .fill(
                            Defaults[.coloredSpectrogram]
                                ? Color(nsColor: musicManager.avgColor).gradient
                                : Color.gray.gradient
                        )
                        .frame(width: 50, alignment: .center)
                        .matchedGeometryEffect(id: "spectrum", in: albumArtNamespace)
                        .mask {
                            AudioSpectrumView(isPlaying: $musicManager.isPlaying)
                                .frame(width: 16, height: 12)
                        }
                }

            }
            .frame(
                width: max(
                    0,
                    vm.effectiveClosedNotchHeight - 12
                        + gestureProgress / 2
                ),
                height: max(
                    0,
                    vm.effectiveClosedNotchHeight - 12
                ),
                alignment: .center
            )
        }
        .frame(
            height: vm.effectiveClosedNotchHeight,
            alignment: .center
        )
    }

    @ViewBuilder
    var dragDetector: some View {
        if Defaults[.boringShelf] && vm.notchState == .closed {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
            vm.dropEvent = true
            ShelfStateViewModel.shared.load(providers)
            return true
        }
        } else {
            EmptyView()
        }
    }

    private func doOpen() {
        // 记录打开时刻：展开动画期间面板宽度还在长，
        // 鼠标横向移出动画中的边界会误触发 hover-exit → 岛身被误收
        openedAt = Date()
        // 岛上横幅（番茄钟/健康提醒）只画在收起态：展开时主动撤掉，
        // 避免横幅被展开中途截断、定时器还在跑
        if coordinator.expandingView.show {
            coordinator.expandingView.show = false
        }
        // 不再包 withAnimation：岛身的开合动画统一交给 mainLayout 上的
        // .animation(value: notchState) 一套时钟驱动。此前点击/悬停路径用
        // 隐式动画事务再套一层，与 .animation(value:) 双驱动，展开瞬间的
        // 插拔/重排被第二套时钟接管，出现「顶部空白 + 卡一下」；启动路径
        // （-openNotch）没有这层事务、渲染正常，实锤差异就在这里。
        vm.open()
    }

    // MARK: - Hover Management

    private func handleHover(_ hovering: Bool) {
        if coordinator.firstLaunch { return }
        hoverTask?.cancel()
        
        if hovering {
            withAnimation(animationSpring) {
                isHovering = true
            }
            
            if vm.notchState == .closed && Defaults[.enableHaptics] {
                haptics.toggle()
            }
            
            guard vm.notchState == .closed,
                  !coordinator.sneakPeek.show,
                  !coordinator.expandingView.show,
                  Defaults[.openNotchOnHover] else { return }

            hoverTask = Task {
                try? await Task.sleep(for: .seconds(Defaults[.minimumHoverDuration]))
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    guard self.vm.notchState == .closed,
                          self.isHovering,
                          !self.coordinator.sneakPeek.show,
                          !self.coordinator.expandingView.show else { return }

                    self.doOpen()
                }
            }
        } else {
            // 展开动画宽限期：动画未完时鼠标可能已移出旧边界。
            // 不能丢弃本次 hover-out（丢弃 = 鼠标已在外、再无新事件，
            // 岛身将永不收起）——推迟到宽限结束再判；
            // 期间鼠标重新进入会触发 onHover(true) 并 cancel 本任务。
            let grace = max(0, 0.9 - Date().timeIntervalSince(openedAt))
            hoverTask = Task {
                try? await Task.sleep(for: .milliseconds(100 + Int(grace * 1000)))
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    withAnimation(animationSpring) {
                        self.isHovering = false
                    }

                    if self.vm.notchState == .open
                        && !self.isHovering
                        && !self.vm.isBatteryPopoverActive
                        && !SharingStateManager.shared.preventNotchClose {
                        // 收起动画同样走 .animation(value: notchState) 单时钟
                        //（与 doOpen 的开方向对称，见该处注释）
                        self.vm.close()
                    }
                }
            }
        }
    }

    // MARK: - Gesture Handling

    private func handleDownGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .closed else { return }

        if phase == .ended {
            withAnimation(animationSpring) { gestureProgress = .zero }
            return
        }

        withAnimation(animationSpring) {
            gestureProgress = (translation / max(Defaults[.gestureSensitivity], 1)) * 20
        }

        if translation > Defaults[.gestureSensitivity] {
            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
            doOpen()
        }
    }

    private func handleUpGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .open && !vm.isHoveringCalendar else { return }

        withAnimation(animationSpring) {
            gestureProgress = (translation / max(Defaults[.gestureSensitivity], 1)) * -20
        }

        if phase == .ended {
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
        }

        if translation > Defaults[.gestureSensitivity] {
            withAnimation(animationSpring) {
                isHovering = false
            }
            if !SharingStateManager.shared.preventNotchClose { 
                gestureProgress = .zero
                vm.close()
            }

            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
        }
    }
}

struct FullScreenDropDelegate: DropDelegate {
    @Binding var isTargeted: Bool
    let onDrop: () -> Void

    func dropEntered(info _: DropInfo) {
        isTargeted = true
    }

    func dropExited(info _: DropInfo) {
        isTargeted = false
    }

    func performDrop(info _: DropInfo) -> Bool {
        isTargeted = false
        onDrop()
        return true
    }

}

struct GeneralDropTargetDelegate: DropDelegate {
    @Binding var isTargeted: Bool

    func dropEntered(info: DropInfo) {
        isTargeted = true
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        return DropProposal(operation: .cancel)
    }

    func performDrop(info: DropInfo) -> Bool {
        return false
    }
}

#Preview {
    let vm = BoringViewModel()
    vm.open()
    return ContentView()
        .environmentObject(vm)
        .frame(width: vm.notchSize.width, height: vm.notchSize.height)
}
