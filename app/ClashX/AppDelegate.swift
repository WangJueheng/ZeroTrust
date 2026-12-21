//
//  AppDelegate.swift
//  ClashX
//
//  Created by CYC on 2018/6/10.
//  Copyright © 2018年 yichengchen. All rights reserved.
//

import Alamofire
import Cocoa
import CocoaLumberjack
import LetsMove
import RxCocoa
import RxSwift

let statusItemLengthWithSpeed: CGFloat = 72

@main
class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var statusItem: NSStatusItem!
    @IBOutlet var checkForUpdateMenuItem: NSMenuItem!

    @IBOutlet var statusMenu: NSMenu!
    @IBOutlet var proxySettingMenuItem: NSMenuItem!
    @IBOutlet var autoStartMenuItem: NSMenuItem!

    @IBOutlet var proxyModeGlobalMenuItem: NSMenuItem!
    @IBOutlet var proxyModeDirectMenuItem: NSMenuItem!
    @IBOutlet var proxyModeRuleMenuItem: NSMenuItem!
    @IBOutlet var allowFromLanMenuItem: NSMenuItem!

    @IBOutlet var proxyModeMenuItem: NSMenuItem!
    @IBOutlet var showNetSpeedIndicatorMenuItem: NSMenuItem!
    @IBOutlet var dashboardMenuItem: NSMenuItem!
    @IBOutlet var separatorLineTop: NSMenuItem!
    @IBOutlet var sepatatorLineEndProxySelect: NSMenuItem!
    @IBOutlet var configSeparatorLine: NSMenuItem!
    @IBOutlet var logLevelMenuItem: NSMenuItem!
    @IBOutlet var httpPortMenuItem: NSMenuItem!
    @IBOutlet var socksPortMenuItem: NSMenuItem!
    @IBOutlet var apiPortMenuItem: NSMenuItem!
    @IBOutlet var ipMenuItem: NSMenuItem!
    @IBOutlet var remoteConfigAutoupdateMenuItem: NSMenuItem!
    @IBOutlet var copyExportCommandMenuItem: NSMenuItem!
    @IBOutlet var copyExportCommandExternalMenuItem: NSMenuItem!
    @IBOutlet var externalControlSeparator: NSMenuItem!
    @IBOutlet var connectionsMenuItem: NSMenuItem!

    var disposeBag = DisposeBag()
    var statusItemView: StatusItemViewProtocol!
    var isSpeedTesting = false

    var runAfterConfigReload: (() -> Void)?

    func applicationWillFinishLaunching(_ notification: Notification) {
        Logger.log("applicationWillFinishLaunching")
        signal(SIGPIPE, SIG_IGN)
        // crash recorder
        // Preview: preserve user configuration even after repeated launch failures.
        NSAppleEventManager.shared()
            .setEventHandler(self,
                             andSelector: #selector(handleURL(event:reply:)),
                             forEventClass: AEEventClass(kInternetEventClass),
                             andEventID: AEEventID(kAEGetURL))
    }

    // The R15 client and NetTrust share a single Mihomo runtime.
    private func coreInUse() -> Bool {
        let fd = open(kConfigFolderPath + ".core/instance.lock", O_RDWR | O_CLOEXEC)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 {
            flock(fd, LOCK_UN)
            return false
        }
        return errno == EWOULDBLOCK
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--verify-settings") {
            guard kConfigFolderPath.hasSuffix("/.config/zerotrust/"),Bundle.main.bundleIdentifier=="org.zerotrust.client",
                  StatusItemTool.cloud(true).isTemplate,StatusItemTool.cloud(false).isTemplate else {exit(11)}
            let compact = compactMenu()
            guard compact.items.count == 7, profileItem.submenu === statusMenu, NSImage(named:"AboutLight") != nil else {exit(9)}
            let sample=NSMenu(title:"GFW")
            bindNodes(sample)
            refreshHeader()
            guard profileItem.submenu === sample, sample.title=="GFW" else {exit(10)}
            let fixture = #"{"proxies":{"Shadowsocks":{"name":"Shadowsocks","type":"Selector","all":["Auto","Test"],"now":"Test","history":[]},"Auto":{"name":"Auto","type":"URLTest","history":[]},"Test":{"name":"Test","type":"Shadowsocks","history":[]}}}"#
            let response = ClashProxyResp(Data(fixture.utf8))
            for _ in 0..<2 {
                MenuItemFactory.refreshMenuItems(mergedData:response)
                refreshHeader()
                guard let nodes=profileItem.submenu, nodes !== statusMenu, nodes.title=="Shadowsocks",
                      nodes.items.compactMap({$0 as? ProxyMenuItem}).map({$0.title}) == ["Auto","Test"] else {exit(12)}
            }
            print("Direct selector refresh OK, runtime lock busy:",coreInUse())
            let tabs = SettingTabViewController.createFromNib(in:.main)
            _ = tabs.view
            let labels=tabs.tabViewItems.map { $0.label }
            print("Settings",labels)
            for (idx,item) in (tabs.tabViewItems+[NSTabViewItem(viewController:SitePanel())]).enumerated() {
                guard let vc=item.viewController,!vc.view.subviews.isEmpty else { exit(3) }
                vc.view.setFrameSize(NSSize(width:600,height:514))
                vc.view.layoutSubtreeIfNeeded()
                let fit=vc.view.fittingSize
                let frame=vc.view.subviews[0].frame
                print(item.label,fit,frame)
                if let dir=ProcessInfo.processInfo.environment["MAX_PREVIEW_DIR"] {
                    let w=NSWindow(contentRect:NSRect(x:0,y:0,width:600,height:514),styleMask:[.borderless],backing:.buffered,defer:false)
                    let demo:NSViewController = [GeneralSettingViewController(),MaxPreferences(),NetworkPreferences(),InfoPane(),SitePanel()][idx]
                    w.appearance=NSAppearance(named:tr("zh","en")=="zh" ? .aqua:.darkAqua)
                    w.contentViewController=demo
                    w.setContentSize(idx==4 ? NSSize(width:362,height:390) : NSSize(width:600,height:514))
                    if let net=demo as? NetworkPreferences{net.servers.stringValue=""}
                    if let home=demo as? MaxPreferences {
                        home.modeButton.title=tr("规则","Rule")
                        home.status.stringValue="127.0.0.1:17890   ·   HTTP / SOCKS5"
                        home.toggle.title=tr("开启代理","Enable proxy")
                    }
                    demo.view.layoutSubtreeIfNeeded()
                    let rect=demo.view.bounds
                    if let rep=demo.view.bitmapImageRepForCachingDisplay(in:rect){
                        demo.view.cacheDisplay(in:rect,to:rep)
                        let file=URL(fileURLWithPath:dir).appendingPathComponent("Pane"+String(idx)+tr("Light","Dark")+".png")
                        try? rep.representation(using:.png,properties:[:])?.write(to:file)
                    }
                }
                if idx<4 && (fit.width<50 || fit.height<50 || !vc.view.bounds.contains(frame)) {exit(4)}
            }
            let about = AboutViewController.createFromNib(in:.main)
            about.view.layoutSubtreeIfNeeded()
            print(AppIdentity.title,about.view.fittingSize)
            guard AppIdentity.title == "NetTrust v1.19.35", about.view.subviews.count == 1,
                  GeneralSettingViewController.parse("  demo,office\n demo,office\nHome ", wifi:true)==["demo,office","Home"],
                  GeneralSettingViewController.parse(" localhost, *.local\nlocalhost",wifi:false)==["localhost","*.local"] else {exit(5)}
            let panel = NSWindow(contentRect:NSRect(origin:.zero,size:about.preferredContentSize),styleMask:[.titled],backing:.buffered,defer:false)
            panel.contentViewController=about
            panel.setContentSize(about.preferredContentSize)
            let dashboard=DashboardViewController()
            let window=NSWindow(contentRect:NSRect(x:0,y:0,width:900,height:600),styleMask:[.titled,.resizable],backing:.buffered,defer:false)
            window.contentViewController=dashboard
            dashboard.viewWillAppear()
            let icon=(about.view.subviews.first as? NSStackView)?.arrangedSubviews.first as? AboutIcon
            for dark in [false,true,false] {
                let appearance = NSAppearance(named:dark ? .darkAqua : .aqua)
                panel.appearance=appearance
                window.appearance=appearance
                about.view.layoutSubtreeIfNeeded()
                window.contentView?.layoutSubtreeIfNeeded()
                guard let icon, icon.usesDarkImage==dark, icon.image != nil,
                      window.isOpaque, !window.titlebarAppearsTransparent,
                      window.backgroundColor.alphaComponent==1, window.toolbar != nil,
                      let sidebar=(dashboard.children.first as? ConnectionsViewController)?.leftTableView,
                      sidebar.effectView.blendingMode == .withinWindow else {exit(6)}
                print("About & Connections",dark ? "dark":"light",icon.image!.size,window.isOpaque)
                if let dir=ProcessInfo.processInfo.environment["MAX_PREVIEW_DIR"] {
                    let view=about.view
                    let rect=view.bounds
                    if let rep=view.bitmapImageRepForCachingDisplay(in:rect) {
                        view.cacheDisplay(in:rect,to:rep)
                        let file=URL(fileURLWithPath:dir).appendingPathComponent(dark ? "AboutDark.png":"AboutLight.png")
                        try? rep.representation(using:.png,properties:[:])?.write(to:file)
                    }
                }
            }
            exit(labels == [tr("通用","General"),tr("设置","Settings"),tr("网络","Network"),tr("关于","About")] ? 0 : 2)
        }
        if coreInUse() {
            let alert = NSAlert()
            alert.messageText = tr("已有客户端正在运行","Another client is running")
            alert.informativeText = tr("请先从菜单栏退出 ZeroTrust 或另一个 NetTrust，再打开 NetTrust。现有连接和配置将保持不变。","Quit ZeroTrust or the other NetTrust from the menu bar before opening NetTrust. Your current connection and profile are unchanged.")
            NSApp.activate(ignoringOtherApps:true)
            alert.runModal()
            // No session was started. Never restore the active client's proxy.
            exit(0)
        }
        Logger.log("applicationDidFinishLaunching")
        Logger.log("Appversion: \(AppVersionUtil.currentVersion) \(AppVersionUtil.currentBuild)")
        ProcessInfo.processInfo.disableSuddenTermination()
        // setup menu item first
        statusItem = NSStatusBar.system.statusItem(withLength: statusItemLengthWithSpeed)
        statusItemView = StatusItemView.create(statusItem: statusItem)
        statusItemView.updateSize(width: statusItemLengthWithSpeed)
        statusMenu.delegate = self
        setupStatusMenuItemData()
        styleMenu()
        DispatchQueue.main.async {
            self.postFinishLaunching()
        }
    }

    func postFinishLaunching() {
        Logger.log("postFinishLaunching")
        WebDAVBackup.shared.start()
        defer {
            statusItem.menu = compactMenu()
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                self.checkMenuIconVisable()
            }
        }
        if #unavailable(macOS 10.15) {
            // dashboard is not support in macOS 10.15 below
            dashboardMenuItem.isHidden = true
            connectionsMenuItem.isHidden = true
        }
        MaxPreferences.applyAppearance()
        // Preview: isolate local profiles; no upstream iCloud container.

        if WebPortalManager.hasWebProtal {
            WebPortalManager.shared.addWebProtalMenuItem(&statusMenu)
        }
        // Independent core update menu; no upstream app updates.
        AutoUpgardeManager.shared.setup()
        checkForUpdateMenuItem.isHidden = true
        // Initialize local paths and bundled standalone core.
        initClashCore()
        if let executable = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("mihomo") {
            configureStandaloneCore(executable.path.goStringBuffer())
        }
        _ = ClashResourceManager.check()
        // The upstream root helper accepts unauthenticated XPC clients. Do not install it.
        ConfigManager.shared.proxyPortAutoSet = SystemProxyManager.shared.active
        proxySettingMenuItem.title = tr("系统代理","System proxy")
        allowFromLanMenuItem.isHidden = true
        dashboardMenuItem.isHidden = true
        ConfigManager.allowConnectFromLan = false
        ConfigFileManager.copySampleConfigIfNeed()

        PFMoveToApplicationsFolderIfNecessary()

        // claer not existed selected model
        removeUnExistProxyGroups()

        // clash logger
        if ApiRequest.useDirectApi() {
            Logger.log("setup built in logger/traffic")
            clash_setLogBlock { line, level in
                let clashLevel = ClashLogLevel(rawValue: level ?? "info")
                Logger.log(line ?? "", level: clashLevel ?? .info, function: "")
            }
            clashSetupLogger()

            clash_setTrafficBlock { [weak self] up, down in
                if RemoteControlManager.selectConfig == nil {
                    DispatchQueue.main.async {
                        self?.didUpdateTraffic(up: Int(up), down: Int(down))
                    }
                }
            }
            clashSetupTraffic()

        } else {
            Logger.log("do not setup built in logger/traffic, useDirectApi = false")
        }
        // start proxy
        Logger.log("initClashCore")
        Logger.log("initClashCore finish")
        setupData()
        proxySettingMenuItem.target = self
        proxySettingMenuItem.action = #selector(toggleQuickProxy)
        runAfterConfigReload = { [weak self] in
            if !Settings.builtInApiMode {
                self?.selectAllowLanWithMenory()
            }
        }
        updateConfig(showNotification: false)
        updateLoggingLevel()

        // start watch config file change
        ConfigManager.watchCurrentConfigFile()

        RemoteConfigManager.shared.migrateLegacyGeneratedRemoteConfigsIfNeeded()

        RemoteConfigManager.shared.autoUpdateCheck()

        setupNetworkNotifier()
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            if ConfigManager.shared.isRunning && standaloneCoreAlive() == 0 {
                ConfigManager.shared.isRunning = false
                Tunnel.shared.stop()
                _ = SystemProxyManager.shared.restore()
                NSUserNotificationCenter.default.post(title: "Mihomo stopped", info: tr("请检查系统代理并重新加载配置。","Check system proxy and reload the profile."))
            }
        }
        // No upstream telemetry in this fork.
        
        RemoteControlManager.setupMenuItem(separator: externalControlSeparator)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Tunnel.shared.stop()
        guard SystemProxyManager.shared.restore() else { return .terminateCancel }
        return .terminateNow
    }

    func applicationWillTerminate(_ aNotification: Notification) {
        UserDefaults.standard.set(0, forKey: "launch_fail_times")
        Logger.log("ClashX will terminate")
        stopStandaloneCore()
    }

    func checkMenuIconVisable() {
        guard let button = statusItem.button else { assertionFailure(); return }
        guard let window = button.window else { assertionFailure(); return }
        let buttonRect = button.convert(button.bounds, to: nil)
        let onScreenRect = window.convertToScreen(buttonRect)
        var leftScreenX: CGFloat = 0
        for screen in NSScreen.screens where screen.frame.origin.x < leftScreenX {
            leftScreenX = screen.frame.origin.x
        }
        let isMenuIconHidden = onScreenRect.midX < leftScreenX

        var isCoverdByNotch = false
        if #available(macOS 12, *), NSScreen.screens.count == 1, let screen = NSScreen.screens.first {
            // 修复 macOS 15+ 兼容性：添加额外的安全检查
            // auxiliaryTopLeftArea 和 auxiliaryTopRightArea 在某些情况下可能为 nil
            if let leftArea = screen.auxiliaryTopLeftArea, let rightArea = screen.auxiliaryTopRightArea {
                // 添加额外的尺寸验证，避免无效的 CGRect 导致崩溃
                if leftArea.width > 0 && rightArea.width > 0 && leftArea.maxX < rightArea.minX {
                    if onScreenRect.minX > leftArea.maxX, onScreenRect.maxX < rightArea.minX {
                        isCoverdByNotch = true
                    }
                }
            }
        }

        Logger.log("checkMenuIconVisable: \(onScreenRect) \(leftScreenX), hidden: \(isMenuIconHidden), coverd by notch:\(isCoverdByNotch)")

        if isMenuIconHidden || isCoverdByNotch, !Settings.disableMenubarNotice {
            let alert = NSAlert()
            alert.messageText = NSLocalizedString("The status icon is coverd or hide by other app.", comment: "")
            alert.addButton(withTitle: NSLocalizedString("OK", comment: ""))
            alert.addButton(withTitle: NSLocalizedString("Never show again", comment: ""))
            if alert.runModal() == .alertSecondButtonReturn {
                Settings.disableMenubarNotice = true
            }
        }
    }

    func setupStatusMenuItemData() {
        ConfigManager.shared
            .showNetSpeedIndicatorObservable
            .bind { [weak self] show in
                guard let self = self else { return }
                self.showNetSpeedIndicatorMenuItem.state = (show ?? true) ? .on : .off
                let statusItemLength: CGFloat = (show ?? true) ? statusItemLengthWithSpeed : 25
                self.statusItem.length = statusItemLength
                self.statusItemView.updateSize(width: statusItemLength)
                self.statusItemView.showSpeedContainer(show: show ?? true)
            }.disposed(by: disposeBag)

        statusItemView.updateViewStatus(enableProxy: ConfigManager.shared.proxyPortAutoSet)
    }

    func setupData() {
        SSIDSuspendTool.shared.setup()
        ConfigManager.shared
            .showNetSpeedIndicatorObservable.skip(1)
            .bind {
                _ in
                ApiRequest.shared.resetTrafficStreamApi()
            }.disposed(by: disposeBag)

        Observable
            .merge([ConfigManager.shared.proxyPortAutoSetObservable,
                    ConfigManager.shared.isProxySetByOtherVariable.asObservable(),
                    ConfigManager.shared.proxyShouldPaused.asObservable()])
            .observe(on: MainScheduler.instance)
            .map { _ -> NSControl.StateValue in
                if (ConfigManager.shared.isProxySetByOtherVariable.value || ConfigManager.shared.proxyShouldPaused.value) && ConfigManager.shared.proxyPortAutoSet {
                    return .mixed
                }
                return ConfigManager.shared.proxyPortAutoSet ? .on : .off
            }.distinctUntilChanged()
            .bind { [weak self] status in
                guard let self = self else { return }
                self.proxySettingMenuItem.state = status
                self.statusItemView.updateViewStatus(enableProxy: status == .on)
            }.disposed(by: disposeBag)

        let configObservable = ConfigManager.shared
            .currentConfigVariable
            .asObservable()
        Observable.zip(configObservable, configObservable.skip(1))
            .filter { _, new in return new != nil }
            .observe(on: MainScheduler.instance)
            .bind { [weak self] old, config in
                guard let self = self, let config = config else { return }
                self.proxyModeDirectMenuItem.state = .off
                self.proxyModeGlobalMenuItem.state = .off
                self.proxyModeRuleMenuItem.state = .off

                switch config.mode {
                case .direct: self.proxyModeDirectMenuItem.state = .on
                case .global: self.proxyModeGlobalMenuItem.state = .on
                case .rule: self.proxyModeRuleMenuItem.state = .on
                }
                self.allowFromLanMenuItem.state = config.allowLan ? .on : .off

                self.proxyModeMenuItem.title = "\(NSLocalizedString("Proxy Mode", comment: "")) (\(config.mode.name))"

                if old?.usedHttpPort != config.usedHttpPort || old?.usedSocksPort != config.usedSocksPort {
                    Logger.log("port config updated,new: \(config.usedHttpPort),\(config.usedSocksPort)")
                    if ConfigManager.shared.proxyPortAutoSet {
                        SystemProxyManager.shared.enableProxy(port: config.usedHttpPort, socksPort: config.usedSocksPort)
                    }
                }

                self.httpPortMenuItem.title = "Http Port: \(config.usedHttpPort)"
                self.socksPortMenuItem.title = "Socks Port: \(config.usedSocksPort)"
                self.apiPortMenuItem.title = "Api Port: \(ConfigManager.shared.apiPort)"
                self.ipMenuItem.title = "IP: \(NetworkChangeNotifier.getPrimaryIPAddress() ?? "")"

                if RemoteControlManager.selectConfig == nil {
                    ClashStatusTool.checkPortConfig(cfg: config)
                }

            }.disposed(by: disposeBag)

        if !PrivilegedHelperManager.shared.isHelperCheckFinished.value &&
            ConfigManager.shared.proxyPortAutoSet {
            PrivilegedHelperManager.shared.isHelperCheckFinished
                .filter { $0 }
                .take(1)
                .take(while: { _ in ConfigManager.shared.proxyPortAutoSet })
                .observe(on: MainScheduler.instance)
                .bind(onNext: { _ in
                    SystemProxyManager.shared.enableProxy()
                }).disposed(by: disposeBag)
        } else if ConfigManager.shared.proxyPortAutoSet {
            SystemProxyManager.shared.enableProxy()
        }

        LaunchAtLogin.shared
            .isEnableVirable
            .asObservable()
            .subscribe(onNext: { [weak self] enable in
                guard let self = self else { return }
                self.autoStartMenuItem.state = enable ? .on : .off
            }).disposed(by: disposeBag)

        remoteConfigAutoupdateMenuItem.state = RemoteConfigManager.autoUpdateEnable ? .on : .off

        if !PrivilegedHelperManager.shared.isHelperCheckFinished.value {
            proxySettingMenuItem.target = nil
            PrivilegedHelperManager.shared.isHelperCheckFinished
                .filter { $0 }
                .take(1)
                .observe(on: MainScheduler.instance)
                .subscribe { [weak self] _ in
                    guard let self = self else { return }
                    self.proxySettingMenuItem.target = self
                }.disposed(by: disposeBag)
        }
    }

    func setupNetworkNotifier() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            NetworkChangeNotifier.start()
        }

        NotificationCenter
            .default
            .rx
            .notification(.systemNetworkStatusDidChange)
            .observe(on: MainScheduler.instance)
            .delay(.milliseconds(200), scheduler: MainScheduler.instance)
            .bind { _ in
                guard NetworkChangeNotifier.getPrimaryInterface() != nil else { return }
                let proxySetted = NetworkChangeNotifier.isCurrentSystemSetToClash()
                ConfigManager.shared.isProxySetByOtherVariable.accept(!proxySetted)
                if !proxySetted && ConfigManager.shared.proxyPortAutoSet {
                    let proxiesSetting = NetworkChangeNotifier.getRawProxySetting()
                    Logger.log("Proxy changed by other process!, current:\(proxiesSetting), is Interface Set: \(NetworkChangeNotifier.hasInterfaceProxySetToClash())", level: .warning)
                }
            }.disposed(by: disposeBag)

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(resetProxySettingOnWakeupFromSleep),
            name: NSWorkspace.didWakeNotification, object: nil
        )

        NotificationCenter
            .default
            .rx
            .notification(.systemNetworkStatusIPUpdate).map { _ in
                NetworkChangeNotifier.getPrimaryIPAddress(allowIPV6: false)
            }
            .startWith(NetworkChangeNotifier.getPrimaryIPAddress(allowIPV6: false))
            .distinctUntilChanged()
            .skip(1)
            .filter { $0 != nil }
            .observe(on: MainScheduler.instance)
            .debounce(.seconds(5), scheduler: MainScheduler.instance).bind { [weak self] _ in
                self?.healthCheckOnNetworkChange()
            }.disposed(by: disposeBag)

        ConfigManager.shared
            .isProxySetByOtherVariable
            .asObservable()
            .filter { _ in ConfigManager.shared.proxyPortAutoSet }
            .distinctUntilChanged()
            .filter { $0 }
            .filter { _ in !ConfigManager.shared.proxyShouldPaused.value }
            .bind { _ in
                let rawProxy = NetworkChangeNotifier.getRawProxySetting()
                Logger.log("proxy changed to no clashX setting: \(rawProxy)", level: .warning)
                NSUserNotificationCenter.default.postProxyChangeByOtherAppNotice()
            }.disposed(by: disposeBag)

        NotificationCenter
            .default
            .rx
            .notification(.systemNetworkStatusIPUpdate).map { _ in
                NetworkChangeNotifier.getPrimaryIPAddress(allowIPV6: false)
            }.bind { [weak self] _ in
                if RemoteControlManager.selectConfig != nil {
                    self?.resetStreamApi()
                }
            }.disposed(by: disposeBag)
    }

    func updateProxyList(withMenus menus: [NSMenuItem]) {
        let startIndex = statusMenu.items.firstIndex(of: separatorLineTop)! + 1
        let endIndex = statusMenu.items.firstIndex(of: sepatatorLineEndProxySelect)!
        sepatatorLineEndProxySelect.isHidden = menus.isEmpty
        for _ in 0 ..< endIndex - startIndex {
            statusMenu.removeItem(at: startIndex)
        }
        for (offset, each) in menus.enumerated() {
            statusMenu.insertItem(each, at: startIndex + offset)
        }
    }

    func bindNodes(_ nodes:NSMenu?) {
        let next = nodes ?? statusMenu!
        if profileItem.submenu !== next {
            let group=next.title
            profileItem.submenu=next
            next.title=group
        }
    }
    private let quickMenu = NSMenu()
    private let quickSwitch = NSSwitch()
    private let quickState = NSTextField(labelWithString:"")
    private let profileItem = NSMenuItem()
    private func compactMenu() -> NSMenu {
        quickMenu.delegate = self
        quickMenu.appearance = statusMenu.appearance
        let header = NSView(frame:NSRect(x:0,y:0,width:264,height:51))
        let name = NSTextField(labelWithString:"NetTrust")
        name.font = .menuFont(ofSize:0)
        name.frame = NSRect(x:15,y:25,width:170,height:18)
        quickState.font = .systemFont(ofSize:11.5)
        quickState.textColor = .secondaryLabelColor
        quickState.frame = NSRect(x:15,y:8,width:178,height:16)
        quickSwitch.sizeToFit()
        quickSwitch.setFrameOrigin(NSPoint(x:header.bounds.width-16-quickSwitch.frame.width,y:(51-quickSwitch.frame.height)/2))
        quickSwitch.autoresizingMask = [.minXMargin]
        quickSwitch.setAccessibilityLabel(tr("系统代理","System proxy"))
        quickSwitch.target = self
        quickSwitch.action = #selector(toggleQuickProxy)
        header.addSubview(name)
        header.addSubview(quickState)
        header.addSubview(quickSwitch)
        let top = NSMenuItem()
        top.view = header
        quickMenu.addItem(top)
        quickMenu.addItem(.separator())
        profileItem.image = NSImage(systemSymbolName:"square.stack.3d.up",accessibilityDescription:nil)
        if profileItem.submenu == nil {bindNodes(nil)}
        quickMenu.addItem(profileItem)
        quickMenu.addItem(.separator())
        quickMenu.addItem(withTitle:tr("设置…","Settings…"),action:#selector(actionMoreSetting(_:)),keyEquivalent:",").target = self
        quickMenu.addItem(.separator())
        quickMenu.addItem(withTitle:tr("退出","Quit"),action:#selector(actionQuit(_:)),keyEquivalent:"q").target = self
        refreshHeader()
        return quickMenu
    }
    private func refreshHeader() {
        let on = SystemProxyManager.shared.active
        quickSwitch.state = on ? .on : .off
        quickState.stringValue = on ? tr("系统代理已开启","System proxy on") : tr("系统代理已关闭","System proxy off")
        let profile = ConfigManager.selectConfigName

        let group=profileItem.submenu?.title
        profileItem.title = (profile.isEmpty ? tr("配置","Profiles") : String(profile.prefix(20))) + "  ·  " + tr("全部功能","All Controls")

        if let group {profileItem.submenu?.title=group}
        profileItem.toolTip = profile
    }
    @objc private func toggleQuickProxy() {
        let proxy=SystemProxyManager.shared
        quickSwitch.isEnabled=false
        defer {quickSwitch.isEnabled=true}
        refreshHeader()
        guard proxy.active || (RemoteControlManager.selectConfig == nil && standaloneCoreAlive()==1 && standaloneMixedPort()>0) else {
            quickState.stringValue=tr("请检查本地内核","Check local core")
            return
        }
        guard proxy.canSwitchFromMenu() else {
            quickState.stringValue=tr("请在设置中授权","Grant access in Settings")
            return
        }
        var failure:String?
        proxy.menuFailure={failure=$0}
        defer {proxy.menuFailure=nil}
        actionSetSystemProxy(nil)
        refreshHeader()
        quickState.toolTip=failure
        if failure != nil {quickState.stringValue=tr("请在设置中重试","Retry in Settings")}
    }

    private func styleMenu(){
        let symbols = ["actionSpeedTest:":"speedometer","actionConnections:":"list.bullet.rectangle",
            "actionMoreSetting:":"gearshape","actionQuit:":"power","actionCopyExportCommand:":"terminal",
            "actionSetSystemProxy:":"network","actionShowNetSpeedIndicator:":"chart.bar",
            "actionStartAtLogin:":"sunrise","openConfigFolder:":"folder","actionUpdateConfig:":"arrow.clockwise",
            "actionUpdateExternalResource:":"arrow.down.circle"]
        for item in statusMenu.items + (configSeparatorLine.menu?.items ?? []) {
            if let action=item.action,let symbol=symbols[NSStringFromSelector(action)] {
                item.image=NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
            }
        }
        proxyModeMenuItem.image=NSImage(systemSymbolName:"arrow.triangle.branch",accessibilityDescription:nil)
        configSeparatorLine.menu?.supermenu?.items.first(where:{$0.submenu === self.configSeparatorLine.menu})?.image=NSImage(systemSymbolName:"doc.on.doc",accessibilityDescription:nil)
    }
    func updateConfigFiles() {
        guard let menu = configSeparatorLine.menu else { return }
        MenuItemFactory.generateSwitchConfigMenuItems {
            items in
            let lineIndex = menu.items.firstIndex(of: self.configSeparatorLine)!
            for _ in 0 ..< lineIndex {
                menu.removeItem(at: 0)
            }
            for item in items.reversed() {
                menu.insertItem(item, at: 0)
            }
        }
    }

    func updateLoggingLevel() {
        ApiRequest.updateLogLevel(level: ConfigManager.selectLoggingApiLevel)
        for item in logLevelMenuItem.submenu?.items ?? [] {
            item.state = item.title.lowercased() == ConfigManager.selectLoggingApiLevel.rawValue ? .on : .off
        }
        NotificationCenter.default.post(name: .reloadDashboard, object: nil)
    }

    func startProxy() {
        if ConfigManager.shared.isRunning && standaloneCoreAlive() == 1 { return }
        ConfigManager.shared.isRunning = false

        if !Settings.isApiSecretSet {
            if #available(macOS 11.0, *), let password = SecCreateSharedWebCredentialPassword() as? String {
                Settings.apiSecret = password
            } else {
                Settings.apiSecret = UUID().uuidString
            }
        }

        if Settings.apiSecret.isEmpty { Settings.apiSecret = UUID().uuidString }
        clash_setSecret(Settings.apiSecret.goStringBuffer())

        struct StartProxyResp: Codable {
            let externalController: String
            let secret: String
            let warning: String?
        }

        // setup ui config first
        // External Web UI disabled until a pinned, audited local dashboard is integrated.

        Logger.log("Trying start proxy, build-in mode: \(Settings.builtInApiMode), allow lan: \(ConfigManager.allowConnectFromLan) custom port: \(Settings.proxyPort)")

        var apiAddr = ""
        if Settings.apiPort > 0 {
            if Settings.apiPortAllowLan {
                apiAddr = "0.0.0.0:\(Settings.apiPort)"
            } else {
                apiAddr = "127.0.0.1:\(Settings.apiPort)"
            }
        }
        let startRes = run(Settings.builtInApiMode.goObject(),
                           ConfigManager.allowConnectFromLan.goObject(),
                           Settings.enableIPV6.goObject(),
                           GoUint32(max(0, min(65535, Settings.proxyPort))),
                           apiAddr.goStringBuffer())?
            .toString() ?? ""
        let jsonData = startRes.data(using: .utf8) ?? Data()
        if let res = try? JSONDecoder().decode(StartProxyResp.self, from: jsonData) {
            let port = res.externalController.components(separatedBy: ":").last ?? "9090"
            ConfigManager.shared.allowExternalControl = !res.externalController.contains("127.0.0.1") && !res.externalController.contains("localhost")
            ConfigManager.shared.apiPort = port
            ConfigManager.shared.apiSecret = res.secret
            ConfigManager.shared.isRunning = true
            proxyModeMenuItem.isEnabled = true
            dashboardMenuItem.isEnabled = true
            if let warning = res.warning, !warning.isEmpty {
                NSUserNotificationCenter.default.post(title: "Mihomo fallback", info: warning)
            }
        } else {
            ConfigManager.shared.isRunning = false
            proxyModeMenuItem.isEnabled = false
            Logger.log(startRes, level: .error)
            NSUserNotificationCenter.default.postConfigErrorNotice(msg: startRes)
        }
        Logger.log("Start proxy done")
    }

    func syncConfig(completeHandler: (() -> Void)? = nil) {
        ApiRequest.requestConfig { config in
            ConfigManager.shared.currentConfig = config
            completeHandler?()
        }
    }

    func resetStreamApi() {
        ApiRequest.shared.delegate = self
        ApiRequest.shared.resetStreamApis()
    }

    func updateConfig(configName: String? = nil, showNotification: Bool = true, completeHandler: ((ErrorString?) -> Void)? = nil) {
        startProxy()
        guard ConfigManager.shared.isRunning else { return }

        let config = configName ?? ConfigManager.selectConfigName

        ClashProxy.cleanCache()

        ApiRequest.requestConfigUpdate(configName: config) {
            [weak self] err in
            guard let self = self else { return }

            defer {
                completeHandler?(err)
            }

            if let err {
                UpdateConfigAction.showError(text: err, configName: config)
            } else {
                self.syncConfig()
                self.resetStreamApi()
                self.runAfterConfigReload?()
                self.runAfterConfigReload = nil
                if showNotification {
                    NSUserNotificationCenter.default
                        .post(title: NSLocalizedString("Reload Config Succeed", comment: ""),
                              info: NSLocalizedString("Success", comment: ""))
                }

                if let newConfigName = configName {
                    ConfigManager.selectConfigName = newConfigName
                }
                self.selectProxyGroupWithMemory()
                self.selectOutBoundModeWithMenory()
                MenuItemFactory.recreateProxyMenuItems()
                NotificationCenter.default.post(name: .reloadDashboard, object: nil)
            }
        }
    }

    @objc func resetProxySettingOnWakeupFromSleep() {
        guard !ConfigManager.shared.isProxySetByOtherVariable.value,
              ConfigManager.shared.proxyPortAutoSet else { return }
        guard NetworkChangeNotifier.getPrimaryInterface() != nil else { return }
        if RemoteControlManager.selectConfig != nil {
            resetStreamApi()
        }
    }

    @objc func healthCheckOnNetworkChange() {
        ApiRequest.getMergedProxyData {
            proxyResp in
            guard let proxyResp = proxyResp else { return }

            var providers = Set<ClashProxyName>()

            let groups = proxyResp.proxyGroups.filter(\.type.isAutoGroup)
            for group in groups {
                group.all?.compactMap {
                    proxyResp.proxiesMap[$0]?.enclosingProvider?.name
                }.forEach {
                    providers.insert($0)
                }
            }

            for group in groups {
                Logger.log("Start auto health check for group \(group.name)")
                ApiRequest.healthCheck(proxy: group.name)
            }

            for provider in providers {
                Logger.log("Start auto health check for provider \(provider)")
                ApiRequest.healthCheck(proxy: provider)
            }
        }
    }
}

// MARK: Main actions

extension AppDelegate {
    @IBAction func actionDashboard(_ sender: NSMenuItem?) {
        NSAlert.alert(with: "Web dashboard disabled in this preview. Use the native Connections window.")
    }

    @IBAction func actionConnections(_ sender: NSMenuItem?) {
        if #available(macOS 10.15, *) {
            ClashWindowController<DashboardViewController>.create().showWindow(sender)
        }
    }

    @IBAction func actionAllowFromLan(_ sender: NSMenuItem) {
        NSAlert.alert(with: "LAN access disabled in this preview.")
    }

    @IBAction func actionStartAtLogin(_ sender: NSMenuItem) {
        LaunchAtLogin.shared.isEnabled = !LaunchAtLogin.shared.isEnabled
    }

    @IBAction func actionSwitchProxyMode(_ sender: NSMenuItem) {
        let mode: ClashProxyMode
        switch sender {
        case proxyModeGlobalMenuItem:
            mode = .global
        case proxyModeDirectMenuItem:
            mode = .direct
        case proxyModeRuleMenuItem:
            mode = .rule
        default:
            return
        }
        switchProxyMode(mode: mode)
    }

    func switchProxyMode(mode: ClashProxyMode) {
        let config = ConfigManager.shared.currentConfig?.copy()
        config?.mode = mode
        ApiRequest.updateOutBoundMode(mode: mode) { _ in
            ConfigManager.shared.currentConfig = config
            ConfigManager.selectOutBoundMode = mode
            MenuItemFactory.recreateProxyMenuItems()
        }
    }

    @IBAction func actionShowNetSpeedIndicator(_ sender: NSMenuItem) {
        ConfigManager.shared.showNetSpeedIndicator = !(sender.state == .on)
    }

    @IBAction func actionSetSystemProxy(_ sender: Any?) {
        let proxy = SystemProxyManager.shared
        if proxy.active { _ = proxy.restore(); return }
        guard RemoteControlManager.selectConfig == nil, standaloneCoreAlive() == 1, standaloneMixedPort() > 0 else {
            NSAlert.alert(with: tr("本地 Mihomo 未就绪，请检查配置和端口后重新加载。","Check the profile and port, then reload Mihomo."))
            return
        }
        proxy.enableProxy()
    }

    @IBAction func actionCopyExportCommand(_ sender: NSMenuItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let port = ConfigManager.shared.currentConfig?.usedHttpPort ?? 0
        let socksport = ConfigManager.shared.currentConfig?.usedSocksPort ?? 0
        let localhost = "127.0.0.1"
        let isLocalhostCopy = sender == copyExportCommandMenuItem
        let ip = isLocalhostCopy ? localhost :
            NetworkChangeNotifier.getPrimaryIPAddress() ?? localhost
        pasteboard.setString("export https_proxy=http://\(ip):\(port) http_proxy=http://\(ip):\(port) all_proxy=socks5://\(ip):\(socksport)", forType: .string)
    }

    @IBAction func actionSpeedTest(_ sender: Any) {
        if isSpeedTesting {
            NSUserNotificationCenter.default.postSpeedTestingNotice()
            return
        }
        NSUserNotificationCenter.default.postSpeedTestBeginNotice()

        isSpeedTesting = true

        ApiRequest.getMergedProxyData { [weak self] resp in
            let names = Set((resp?.proxies ?? []).filter {
                !ClashProxyType.isProxyGroup($0) && !ClashProxyType.isBuiltInProxy($0)
            }.map { $0.name }).sorted()
            var queue = names.makeIterator()
            var done = 0
            var results = [(String,Int)]()
            func finish() {
                self?.isSpeedTesting = false
                MenuItemFactory.recreateProxyMenuItems()
                let top = results.sorted { $0.1 < $1.1 }.prefix(8).map { "\($0.1) ms    \($0.0)" }
                let title = tr("可用节点","Reachable") + "  \(results.count) / \(names.count)"
                NSAlert.alert(with: ([title]+top).joined(separator:"\n"))
            }
            func next() {
                guard let name = queue.next() else { return }
                ApiRequest.getProxyDelay(proxyName:name) { ms in
                    if ms > 0 { results.append((name,ms)) }
                    done += 1
                    if done == names.count { finish() } else { next() }
                }
            }
            if names.isEmpty { finish() }
            for _ in 0..<min(8,names.count) { next() }
        }
    }

    @IBAction func actionUpdateExternalResource(_ sender: Any) {
        UpdateExternalResourceAction.run()
    }

    @IBAction func actionQuit(_ sender: Any) {
        NSApplication.shared.terminate(self)
    }

    @IBAction func actionMoreSetting(_ sender: Any) {
        let controller = ClashWindowController<SettingTabViewController>.create()
        controller.showWindow(sender)
        if let w=controller.window {
            w.contentMinSize = NSSize(width:600,height:514)
            if !w.styleMask.contains(.fullScreen) { w.setContentSize(NSSize(width:600,height:514)) }
        }
        controller.window?.title = tr("NetTrust · 设置","NetTrust · Settings")
    }
}

// MARK: Streaming Info

extension AppDelegate: ApiRequestStreamDelegate {
    func didUpdateTraffic(up: Int, down: Int) {
        statusItemView.updateSpeedLabel(up: up, down: down)
    }

    func didGetLog(log: String, level: String) {
        Logger.log(log, level: ClashLogLevel(rawValue: level) ?? .unknow)
    }
}

// MARK: Help actions

extension AppDelegate {
    @IBAction func actionShowLog(_ sender: Any?) {
        NSWorkspace.shared.openFile(Logger.shared.logFilePath())
    }
}

// MARK: Config actions

extension AppDelegate {
    @IBAction func openConfigFolder(_ sender: Any) {
        if ICloudManager.shared.useiCloud.value {
            ICloudManager.shared.getUrl {
                url in
                if let url = url {
                    NSWorkspace.shared.open(url)
                }
            }
        } else {
            NSWorkspace.shared.openFile(kConfigFolderPath)
        }
    }

    @IBAction func actionUpdateConfig(_ sender: AnyObject) {
        updateConfig()
    }

    @IBAction func actionSetLogLevel(_ sender: NSMenuItem) {
        let level = ClashLogLevel(rawValue: sender.title.lowercased()) ?? .unknow
        ConfigManager.selectLoggingApiLevel = level
        dynamicLogLevel = level.toDDLogLevel()
        updateLoggingLevel()
        resetStreamApi()
    }

    @IBAction func actionAutoUpdateRemoteConfig(_ sender: Any) {
        RemoteConfigManager.autoUpdateEnable = !RemoteConfigManager.autoUpdateEnable
        remoteConfigAutoupdateMenuItem.state = RemoteConfigManager.autoUpdateEnable ? .on : .off
    }

    @IBAction func actionUpdateRemoteConfig(_ sender: Any) {
        RemoteConfigManager.shared.updateCheck(ignoreTimeLimit: true, showNotification: true)
    }

    @IBAction func actionSetUpdateInterval(_ sender: Any) {
        RemoteConfigManager.showAdd()
    }
}

// MARK: crash hanlder

extension AppDelegate {
    func registCrashLogger() {
        // Intentionally disabled: no upstream analytics or crash upload.
    }

    func failLaunchProtect() {
        #if DEBUG
            return
        #else
            UserDefaults.standard.register(defaults: ["NSApplicationCrashOnExceptions": false])
            let x = UserDefaults.standard
            var launch_fail_times = 0
            if let xx = x.object(forKey: "launch_fail_times") as? Int { launch_fail_times = xx }
            launch_fail_times += 1
            x.set(launch_fail_times, forKey: "launch_fail_times")
            if launch_fail_times > 3 {
                // 发生连续崩溃
                ConfigFileManager.backupAndRemoveConfigFile()
                try? FileManager.default.removeItem(atPath: kConfigFolderPath + "Country.mmdb")
                if let domain = Bundle.main.bundleIdentifier {
                    UserDefaults.standard.removePersistentDomain(forName: domain)
                    UserDefaults.standard.synchronize()
                }
                NSUserNotificationCenter.default.post(title: "Fail on launch protect", info: "You origin Config has been renamed", notiOnly: false)
            }
            DispatchQueue.global().asyncAfter(deadline: DispatchTime.now() + Double(Int64(5 * Double(NSEC_PER_SEC))) / Double(NSEC_PER_SEC)) {
                x.set(0, forKey: "launch_fail_times")
            }
        #endif
    }
}

// MARK: Memory

extension AppDelegate {
    func selectProxyGroupWithMemory() {
        let copy = [SavedProxyModel](ConfigManager.selectedProxyRecords)
        for item in copy {
            guard item.config == ConfigManager.selectConfigName else { continue }
            Logger.log("Auto selecting \(item.group) \(item.selected)", level: .debug)
            ApiRequest.updateProxyGroup(group: item.group, selectProxy: item.selected) { success in
                if !success {
                    ConfigManager.selectedProxyRecords.removeAll { model -> Bool in
                        return model.key == item.key
                    }
                }
            }
        }
    }

    func removeUnExistProxyGroups() {
        let action: (([String]) -> Void) = { list in
            let unexists = ConfigManager.selectedProxyRecords.filter {
                !list.contains($0.config)
            }
            ConfigManager.selectedProxyRecords.removeAll {
                unexists.contains($0)
            }
        }

        if ICloudManager.shared.useiCloud.value {
            ICloudManager.shared.getConfigFilesList { list in
                action(list)
            }
        } else {
            let list = ConfigManager.getConfigFilesList()
            action(list)
        }
    }

    func selectOutBoundModeWithMenory() {
        ApiRequest.updateOutBoundMode(mode: ConfigManager.selectOutBoundMode) {
            [weak self] _ in
            ConnectionManager.closeAllConnection()
            self?.syncConfig()
        }
    }

    func selectAllowLanWithMenory() {
        ApiRequest.updateAllowLan(allow: ConfigManager.allowConnectFromLan) {
            [weak self] in
            self?.syncConfig()
        }
    }

    func hasMenuSelected() -> Bool {
        if #available(macOS 11, *) {
            return statusMenu.items.contains { $0.state == .on }
        } else {
            return true
        }
    }
}

// MARK: NSMenuDelegate

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === quickMenu { refreshHeader() }
        MenuItemFactory.refreshExistingMenuItems()
        updateConfigFiles()
        syncConfig()
        NotificationCenter.default.post(name: .proxyMeneViewShowLeftPadding,
                                        object: nil,
                                        userInfo: ["show": hasMenuSelected()])
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        for element in menu.items {
            (element.view as? ProxyGroupMenuHighlightDelegate)?.highlight(item: item)
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        for element in menu.items {
            (element.view as? ProxyGroupMenuHighlightDelegate)?.highlight(item: nil)
        }
    }
}

// MARK: URL Scheme

extension AppDelegate {
    @objc func handleURL(event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let url = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue else {
            return
        }

        guard let components = URLComponents(string: url),
              let scheme = components.scheme,
              scheme == "zerotrust",
              let host = components.host
        else { return }

        if host == "install-config" {
            guard let url = components.queryItems?.first(where: { item in
                item.name == "url"
            })?.value else { return }

            var userInfo = ["url": url]
            if let name = components.queryItems?.first(where: { item in
                item.name == "name"
            })?.value {
                userInfo["name"] = name
            }

            remoteConfigAutoupdateMenuItem.menu?.performActionForItem(at: 0)

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                NotificationCenter.default.post(name: Notification.Name(rawValue: "didGetUrl"), object: nil, userInfo: userInfo)
            }
        } else if host == "update-config" {
            updateConfig()
        }
    }
}
