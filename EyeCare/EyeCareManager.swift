/*
 * Copyright (c) 2025, Qixiang Xu. All rights reserved.
 *
 * SPDX-License-Identifier: BSD-3-Clause
 */

import SwiftUI
import Cocoa

// MARK: - 应用状态枚举
enum EyeCareAppState {
    case normal      // 正常状态
    case inShortRest // 短休息状态
    case inLongRest  // 长休息状态
    case pause       // 暂停状态
    case stop        // 停止状态
}

class EyeCareManager: ObservableObject {
    private struct RestSession {
        let id = UUID()
        let isLongRest: Bool
        let duration: Int
        let deadline: Date
    }

    // 使用配置管理器
    private let configManager = AppConfigManager.shared
    
    // MARK: - 应用状态
    @Published var appState: EyeCareAppState = .normal {
        didSet {
            print("应用查看状态变更: \(oldValue) -> \(appState)")
            handleAppStateChange()
        }
    }
    
    // MARK: - 基础设置
    @Published var isEnabled = true {
        didSet {
            guard !isLoadingSettings else { return }
            configManager.isEnabled = isEnabled
            handleConfigurationChange()
        }
    }
    
    @Published var longIntervalMinutes: Int = 90 {
        didSet {
            guard !isLoadingSettings else { return }
            configManager.longIntervalMinutes = longIntervalMinutes
            handleConfigurationChange()
        }
    }
    
    @Published var longRestDuration: Int = 5 {
        didSet {
            guard !isLoadingSettings else { return }
            configManager.longRestDuration = longRestDuration
        }
    }
    
    // MARK: - 短休息设置
    @Published var shortRestEnabled = true {
        didSet {
            guard !isLoadingSettings else { return }
            configManager.shortRestEnabled = shortRestEnabled
            handleConfigurationChange()
        }
    }
    
    @Published var shortRestDuration: Int = 30 {
        didSet {
            guard !isLoadingSettings else { return }
            configManager.shortRestDuration = shortRestDuration
        }
    }
    
    @Published var shortRestCount: Int = 1 {  // 这个参数决定短休息次数
        didSet {
            guard !isLoadingSettings else { return }
            configManager.shortRestCount = shortRestCount
            handleConfigurationChange()
        }
    }
    
    // MARK: - 用户活动检测设置
    @Published var pauseDetectionMinutes: Int = 1 {
        didSet {
            guard !isLoadingSettings else { return }
            configManager.pauseDetectionMinutes = pauseDetectionMinutes
        }
    }
    
    @Published var stopDetectionMinutes: Int = 5 {
        didSet {
            guard !isLoadingSettings else { return }
            configManager.stopDetectionMinutes = stopDetectionMinutes
        }
    }
    
    // MARK: - 状态栏设置
    @Published var showStatusBarCountdown = true {
        didSet {
            guard !isLoadingSettings else { return }
            configManager.showStatusBarCountdown = showStatusBarCountdown
            updateStatusBarTitle()
        }
    }

    // 休息界面设置
    @Published var showQuotesInRestView = true {
        didSet {
            guard !isLoadingSettings else { return }
            configManager.showQuotesInRestView = showQuotesInRestView
        }
    }
    
    // 内部状态
    private var mainTimer: Timer?        // 主计时器（每秒触发）
    private var restWindows: [NSWindow] = []
    private var activeRestSession: RestSession?
    @Published private(set) var restRemainingSeconds = 0
    private var idleSeconds: Int = 0     // 空闲秒数
    private var isLoadingSettings = false
    
    // 倒计时相关
    private var nextRestSeconds: Int = 0
    private var nextRestDeadline: Date?
    @Published var statusBarTitle: String = ""
    
    // 全局事件监控器
    private var globalEventMonitor: Any?
    private var localEventMonitor: Any?
    
    // 锁屏检测相关
    private var lockScreenObserver: NSObjectProtocol?
    private var screenParametersObserver: NSObjectProtocol?
    
    // 调试模式标志
#if DEBUG
    private let isDebugMode = true
#else
    private let isDebugMode = false
#endif
    private let debugInterval = 30
    private let debugShortReset = 5
    private let debugLongReset = 10
    private let debugPauseInterval = 50
    private let debugStopInterval = 200
    
    // 休息计数
    private var currentShortRestIndex: Int = 0  // 当前短休息索引
    
    init() {
        loadSettingsFromConfig()
        resetNextRestDeadline()
        updateStatusBarTitle()
        setupActivityMonitoring()
        setupScreenLockMonitoring()
        setupScreenParametersMonitoring()
        startMainTimer()
    }
    
    // MARK: - 从配置管理器加载设置
    private func loadSettingsFromConfig() {
        isLoadingSettings = true
        isEnabled = configManager.isEnabled
        longIntervalMinutes = configManager.longIntervalMinutes
        longRestDuration = configManager.longRestDuration
        shortRestEnabled = configManager.shortRestEnabled
        shortRestDuration = configManager.shortRestDuration
        shortRestCount = configManager.shortRestCount
        pauseDetectionMinutes = configManager.pauseDetectionMinutes
        stopDetectionMinutes = configManager.stopDetectionMinutes
        showStatusBarCountdown = configManager.showStatusBarCountdown
        showQuotesInRestView = configManager.showQuotesInRestView
        isLoadingSettings = false
    }
    
    // MARK: - 处理应用状态变更
    private func handleAppStateChange() {
        switch appState {
        case .normal:
            print("应用查看进入正常状态")
            updateStatusBarTitle()
            
        case .inShortRest:
            print("应用查看进入短休息状态")
            showShortRestView()
            
        case .inLongRest:
            print("应用查看进入长休息状态")
            showLongRestView()
            
        case .pause:
            print("应用查看进入暂停状态")
            updateStatusBarTitle()
            
        case .stop:
            print("应用查看进入停止状态")
            updateStatusBarTitle()
        }
    }
    
    // MARK: - 处理配置变更
    private func handleConfigurationChange() {
        if isEnabled && (appState == .normal || appState == .pause) {
            currentShortRestIndex = 0
            resetNextRestDeadline()
        }
        updateStatusBarTitle()
    }
    
    // MARK: - 全局事件监控设置
    private func setupActivityMonitoring() {
         // 移除现有的监控器
         if let globalMonitor = globalEventMonitor {
             NSEvent.removeMonitor(globalMonitor)
         }
         if let localMonitor = localEventMonitor {
             NSEvent.removeMonitor(localMonitor)
         }
         
         let eventMask: NSEvent.EventTypeMask = [
             .mouseMoved, .leftMouseDown, .leftMouseUp, .rightMouseDown,
             .rightMouseUp, .otherMouseDown, .otherMouseUp, .scrollWheel,
             .keyDown, .keyUp, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged
         ]
         
         // 设置全局事件监控器（监控其他应用的事件）
         globalEventMonitor = NSEvent.addGlobalMonitorForEvents(
             matching: eventMask
         ) { [weak self] _ in
             DispatchQueue.main.async {
                 self?.updateLastActivityTime()
             }
         }
         
         // 设置本地事件监控器（监控自己应用的事件）
         localEventMonitor = NSEvent.addLocalMonitorForEvents(
             matching: eventMask
         ) { [weak self] event in
             DispatchQueue.main.async {
                 self?.updateLastActivityTime()
             }
             return event  // 返回事件继续传递
         }
    }
    
    // 更新最后活动时间
    private func updateLastActivityTime() {
        idleSeconds = 0  // 重置空闲时间
        
        // 用户重新活跃
        switch appState {
        case .stop:
            // 从停止状态恢复到正常状态
            appState = .normal
            currentShortRestIndex = 0
            resetNextRestDeadline()
            print("用户活动，从停止状态恢复到正常状态")
            
        case .pause:
            // 从暂停状态恢复到正常状态
            appState = .normal
            print("用户活动，从暂停状态恢复到正常状态")
            
        default:
            break
        }
    }
    
    // MARK: - 主计时器管理
    func startMainTimer() {
        
        mainTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            self.tick()
        }
        print("主计时器已启动")
       
    }
    
    private func stopMainTimer() {
        if mainTimer != nil {
            mainTimer?.invalidate()
            mainTimer = nil
            print("主计时器已停止")
        }
    }
    
    
    // MARK: - 每秒触发的主逻辑
    private func tick() {
        guard isEnabled else { return }

        if let session = activeRestSession {
            restRemainingSeconds = max(0, Int(ceil(session.deadline.timeIntervalSinceNow)))
            if restRemainingSeconds == 0 {
                finishRest(session)
            }
            return
        }

        detectKeyboardActivity()
        checkUserActivity()
        // 根据当前状态处理逻辑
        if appState  == .normal {
            guard let deadline = nextRestDeadline else { return }

            nextRestSeconds = max(0, Int(ceil(deadline.timeIntervalSinceNow)))
            if nextRestSeconds == 0 {
                nextRestDeadline = nil
                triggerRest()
            }

            updateStatusBarTitle()
        }
    }

    private func detectKeyboardActivity() {
        let secondsSinceKeyPress = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: .keyDown
        )

        if secondsSinceKeyPress < 1.5 {
            updateLastActivityTime()
        }
    }
    
    // MARK: - 用户活动检测
    private func checkUserActivity() {
        let pauseSeconds = isDebugMode ? debugPauseInterval : pauseDetectionMinutes * 60
        let stopSeconds = isDebugMode ? debugStopInterval : stopDetectionMinutes * 60
        
        // 增加空闲时间
        idleSeconds += 1
        
        switch appState {
        case .normal:
            // 正常状态下检测是否应该暂停
            if idleSeconds > pauseSeconds {
                appState = .pause
                print("用户无活动超过 \(pauseSeconds) 秒，进入暂停状态")
            }
            
        case .pause:
            // 暂停状态下检测是否应该停止
            if idleSeconds > stopSeconds {
                appState = .stop
                print("用户无活动超过 \(stopSeconds) 秒，进入停止状态")
            }
            
        default:
            break
        }
    }
    
    // MARK: - 触发休息
    private func triggerRest() {
        // 计算当前应该触发哪种休息
        if isNextResetShortRest() {
            // 触发短休息
            appState = .inShortRest
            currentShortRestIndex += 1
            
        } else {
            // 触发长休息
            appState = .inLongRest
            currentShortRestIndex = 0  // 重置短休息计数
        }
    }
    
    // 判断是否应该触发短休息
    func isNextResetShortRest() -> Bool {
        guard shortRestEnabled && shortRestCount > 0 else {
            return false
        }
        
        // 根据当前短休息索引判断
        return currentShortRestIndex < shortRestCount
    }
    
    // 计算下次休息时间
    private func calculateNextRestTime() -> Int {
        let totalInterval = isDebugMode ? debugInterval : longIntervalMinutes * 60
        
        if shortRestEnabled && shortRestCount > 0 {
            // 启用短休息：将总时间分成 (shortRestCount + 1) 段
            return Int(Double(totalInterval) / Double(shortRestCount + 1))
        } else {
            // 不启用短休息：直接返回完整间隔时间
            return totalInterval
        }
    }

    private func resetNextRestDeadline() {
        let interval = calculateNextRestTime()
        nextRestDeadline = Date().addingTimeInterval(TimeInterval(interval))
        nextRestSeconds = interval
    }
    
    // MARK: - 休息视图显示
    private func showLongRestView() {
        let duration = isDebugMode ? debugLongReset : longRestDuration * 60
        showRestView(isLongRest: true, duration: duration)
    }
    
    private func showShortRestView() {
        let duration = isDebugMode ? debugShortReset : shortRestDuration
        showRestView(isLongRest: false, duration: duration)
    }

#if DEBUG
    func startTestShortRest() {
        appState = .inShortRest
    }

    func startTestLongRest() {
        appState = .inLongRest
    }
#endif
    
    private func showRestView(isLongRest: Bool, duration: Int) {
        let session = RestSession(
            isLongRest: isLongRest,
            duration: duration,
            deadline: Date().addingTimeInterval(TimeInterval(duration))
        )
        activeRestSession = session
        restRemainingSeconds = duration
        showRestWindows(for: session)
    }

    private func showRestWindows(for session: RestSession) {
        closeRestWindows()

        for screen in NSScreen.screens {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false,
                screen: screen
            )
            
            window.isReleasedWhenClosed = false
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.backgroundColor = NSColor.clear
            window.isOpaque = false
            window.ignoresMouseEvents = false
            window.setFrame(screen.frame, display: true)

            let restView = RestView(
                manager: self,
                isLongRest: session.isLongRest,
                duration: session.duration,
                backgroundImage: BackgroundImageManager.shared.getRandomBackgroundImage(),
                showQuotes: showQuotesInRestView,
                onSkip: {
                    self.finishRest(session)
                }
            )
            
            window.contentView = NSHostingView(rootView: restView)
            window.orderFrontRegardless()
            
            restWindows.append(window)
        }
        
    }

    private func finishRest(_ session: RestSession) {
        guard activeRestSession?.id == session.id else { return }
        dismissAllViews()
        resumeAfterRest()
    }
    
    // 休息结束后恢复
    private func resumeAfterRest() {
        // 设置为暂停状态，等待用户活动恢复
        appState = .pause
        resetNextRestDeadline()
    }
    
    func dismissAllViews() {
        activeRestSession = nil
        restRemainingSeconds = 0
        closeRestWindows()
    }

    private func closeRestWindows() {
        restWindows.forEach { $0.close() }
        restWindows.removeAll()
    }
    
    
    private func updateStatusBarTitle() {
        guard isEnabled else {
            statusBarTitle = LocalizedStrings.disabled
            return
        }

        switch appState {
            case .normal:
                if showStatusBarCountdown && isEnabled {
                    if nextRestSeconds > 0 {
                        statusBarTitle = formatTimeForStatusBar(nextRestSeconds)
                    } else {
                        statusBarTitle = ""
                    }
                }else{
                    statusBarTitle = ""
                }
                
            case .pause:
                statusBarTitle = "Pause"
                
            case .stop:
                statusBarTitle = "Stop"
                
            default:
                statusBarTitle = ""
        }
       
    }
    
    // 格式化时间用于状态栏显示
    private func formatTimeForStatusBar(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let secs = seconds % 60
        
        if minutes > 0 {
            return "\(minutes):\(String(format: "%02d", secs))"
        } else {
            return "\(secs)s"
        }
    }
    
    private func setupScreenLockMonitoring() {
        let center = DistributedNotificationCenter.default()
        
        // 监听锁屏事件
        lockScreenObserver = center.addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.handleScreenLocked()
            }
        }
    }

    private func setupScreenParametersMonitoring() {
        screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: NSApplication.shared,
            queue: .main
        ) { [weak self] _ in
            guard let self, let session = self.activeRestSession else { return }
            self.showRestWindows(for: session)
        }
    }
    
    // MARK: - 锁屏/解锁事件处理
    private func handleScreenLocked() {
        print("检测到用户锁屏")
        // 更新应用状态
        if appState == .inShortRest || appState == .inLongRest {
            resumeAfterRest()
            print("锁屏时正在休息，暂停计时器并关闭休息视图")
        }
        // 锁屏时关闭所有休息视图
        dismissAllViews()
    }
    
    
    deinit {
        if let monitor = globalEventMonitor {
            NSEvent.removeMonitor(monitor)
        }
        // 清理本地事件监控器
        if let localMonitor = localEventMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        
        let center = DistributedNotificationCenter.default()
        
        if let lockObserver = lockScreenObserver {
            center.removeObserver(lockObserver)
            lockScreenObserver = nil
        }

        if let screenParametersObserver {
            NotificationCenter.default.removeObserver(screenParametersObserver)
        }
        
        stopMainTimer()
    }
}
