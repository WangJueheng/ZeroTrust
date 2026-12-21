import Cocoa
import CryptoKit

class SettingTabViewController: NSTabViewController, NibLoadable {
    override func viewWillAppear() {
        super.viewWillAppear()
        view.window?.toolbarStyle = .preference
        view.window?.toolbar?.displayMode = .iconAndLabel
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        tabStyle = .unspecified
        for item in tabViewItems {
            item.image = nil
            switch item.viewController {
            case is GeneralSettingViewController: item.label = tr("通用","General")
            
            default: removeTabViewItem(item)
            }
        }
        let home = NSTabViewItem(viewController: MaxPreferences())
        home.label = tr("设置","Settings")
        insertTabViewItem(home, at: 1)
        let net = NSTabViewItem(viewController: NetworkPreferences())
        net.label = tr("网络","Network")
        insertTabViewItem(net,at:2)
        let auto = NSTabViewItem(viewController:InfoPane())
        auto.label=tr("关于","About")
        insertTabViewItem(auto,at:3)
        for (item,symbol) in zip(tabViewItems,["gearshape","slider.horizontal.3","network","info.circle"]) {
            item.image = NSImage(systemSymbolName:symbol,accessibilityDescription:item.label)
        }
        tabStyle = .toolbar
        selectedTabViewItemIndex = 0
        preferredContentSize = NSSize(width: 600, height: 514)
    }
}

final class MaxPreferences: SettingsPane {
    lazy var permission=NSButton(title:"",target:self,action:#selector(authorize))
    @objc func authorize(){SystemProxyManager.shared.toggleSession { [weak self] in self?.refresh() }
        refresh()}
    let toggle = NSButton(title: tr("开启系统代理","Enable proxy"), target: nil, action: nil)
    let status = NSTextField(labelWithString: "")
    let theme = NSSegmentedControl(labels: [tr("跟随系统","System"), tr("浅色","Light"), tr("深色","Black")], trackingMode: .selectOne, target: nil, action: nil)
    static func applyAppearance() {
        let n = UserDefaults.standard.integer(forKey: "maxTheme")
        NSApp.appearance = n == 2 ? NSAppearance(named: .darkAqua) : n == 1 ? NSAppearance(named: .aqua) : nil
        StatusItemTool.updateBrand()
        AppDelegate.shared.statusMenu.appearance = NSApp.appearance
        AppDelegate.shared.statusItem?.menu?.appearance = NSApp.appearance
    }
    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 610, height: 500))
        let heading = label(AppIdentity.title)
        heading.font = .systemFont(ofSize: 13, weight: .regular)
        toggle.target = self
        toggle.action = #selector(change)
        theme.target = self
        theme.action = #selector(selectTheme)
        theme.selectedSegment = UserDefaults.standard.integer(forKey: "maxTheme")
        let language = NSSegmentedControl(labels:[tr("简体中文","Chinese"),tr("英语","English")],trackingMode:.selectOne,target:self,action:#selector(switchLanguage(_:)))
        language.selectedSegment = tr("zh","en")=="zh" ? 0 : 1
        let mark = NSStackView(views:[heading,status])
        mark.orientation = .vertical
        mark.alignment = .leading
        mark.spacing=4
        status.font = .monospacedDigitSystemFont(ofSize:12,weight:.regular)
        status.textColor = .secondaryLabelColor
        let header=section(tr("系统代理","System proxy"),"switch.2",[row([mark,NSView(),toggle]),setting(tr("本次运行授权","Session access"),permission)])
        let layout=NSPopUpButton()
        layout.addItems(withTitles:[tr("上下排列","Stacked"),tr("左右并排","Side by side")])
        layout.selectItem(at:UserDefaults.standard.bool(forKey:"netSpeedHorizontal") ? 1:0)
        layout.target=self
        layout.action=#selector(speedLayout(_:))
        let appearance=section(tr("界面","Interface"),"circle.lefthalf.filled",[
            setting(tr("语言","Language"),language),setting(tr("外观","Appearance"),theme),setting(tr("网速排列","Speed layout"),layout)])
        func button(_ name:String,_ action:Selector)->NSButton { NSButton(title:name,target:self,action:action) }
        let proxy=section(tr("路由","Routing"),"network",[
            setting(tr("代理模式","Proxy mode"),modeButton),setting(tr("终端","Terminal"),button(tr("复制终端命令","Copy shell command"),#selector(copyShell))),setting(tr("节点延迟","Node latency"),button(tr("测速","Benchmark"),#selector(benchmark)))])
        let sites=section(tr("网站检测","Website checks"),"globe",[
            setting(tr("通过本地 Mihomo 检测网页响应","Check via local Mihomo"),button(tr("检测网站…","Test sites…"),#selector(checkSites(_:))))])
        let dav=WebDAVBackup.shared
        let statusLine=NSTextField(labelWithString:dav.summary)
        statusLine.lineBreakMode = .byTruncatingTail
        statusLine.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        statusLine.font = .systemFont(ofSize:12)
        statusLine.textColor = .secondaryLabelColor
        let dot=label("●")
        dot.font = .systemFont(ofSize:8)
        let modes=NSSegmentedControl(labels:[tr("手动","Manual"),tr("自动","Automatic")],trackingMode:.selectOne,target:dav,action:#selector(WebDAVBackup.mode(_:)))
        let setup=NSButton(title:tr("配置…","Configure…"),target:dav,action:#selector(WebDAVBackup.configure(_:)))
        let upload=NSButton(title:tr("立即备份…","Back up now…"),target:dav,action:#selector(WebDAVBackup.choose(_:)))
        func sync(){
            dot.textColor=dav.connected ? .systemBlue : .systemGray
            dot.toolTip=dav.connected ? tr("最近连接成功","Last check succeeded") : tr("未连接","Disconnected")
            statusLine.stringValue=dav.summary
            modes.selectedSegment=dav.enabled ? 1 : 0
            upload.isEnabled = !dav.running
            setup.isEnabled = !dav.running
            statusLine.toolTip=dav.summary
            modes.isEnabled = dav.configured && !dav.running
        }
        sync()
        NotificationCenter.default.addObserver(forName:WebDAVBackup.changed,object:nil,queue:.main){ _ in sync() }
        let backup=section("WebDAV","icloud",[row([dot,label(tr("坚果云","Nutstore")),NSView(),modes,setup],gap:7),row([statusLine,NSView(),upload])])
        arrange([header,appearance,proxy,sites,backup])
        NotificationCenter.default.addObserver(self, selector:#selector(refresh), name:NSMenu.didEndTrackingNotification, object:nil)
        refresh()
    }
    override func viewWillAppear() { super.viewWillAppear(); refresh() }
    lazy var modeButton=NSButton(title:"",target:self,action:#selector(mode(_:)))
    @objc func mode(_ b:NSButton){AppDelegate.shared.proxyModeMenuItem.submenu?.popUp(positioning:nil,at:.zero,in:b)}
    @objc func copyShell(){let a=AppDelegate.shared;a.actionCopyExportCommand(a.copyExportCommandMenuItem)}
    @objc func benchmark(){AppDelegate.shared.actionSpeedTest(self)}

    @objc func checkSites(_ b:NSButton){
        guard standaloneCoreAlive()==1, standaloneMixedPort()>0 else {NSAlert.alert(with:tr("本地内核未启动","Local core offline"));return}
        guard let parent=view.window else{return}
        let panel=SitePanel()
        let alert=NSAlert()
        alert.messageText=tr("网站检测","Website checks")
        alert.accessoryView=panel.view
        alert.addButton(withTitle:tr("完成","Done"))
        alert.beginSheetModal(for:parent){_ in panel.cancelChecks()}
        panel.runAll()
    }
    @objc func refresh() {
        modeButton.title=ConfigManager.shared.currentConfig?.mode.name ?? tr("未连接","Offline")
        let proxy=SystemProxyManager.shared
        permission.isEnabled = !proxy.busy
        toggle.isEnabled = !proxy.busy && proxy.hasSession
        permission.title=proxy.busy ? tr("授权中…","Authorizing…") : SystemProxyManager.shared.hasSession ? tr("恢复并撤销","Restore & revoke") : tr("授权…","Grant…")
        toggle.title = SystemProxyManager.shared.active ? tr("关闭系统代理","Disable proxy") : tr("开启系统代理","Enable proxy")
        status.stringValue = standaloneCoreAlive() == 1 ? "127.0.0.1:\(standaloneMixedPort())   ·   HTTP / SOCKS5" : tr("未启动，请检查配置","Offline. Check your profile.")
    }
    @objc func speedLayout(_ sender:NSPopUpButton) {
        UserDefaults.standard.set(sender.indexOfSelectedItem==1,forKey:"netSpeedHorizontal")
        if let view=AppDelegate.shared.statusItemView as? StatusItemView, !view.speedContainerView.isHidden {
            view.showSpeedContainer(show:true)
        }
    }
    @objc func change() { AppDelegate.shared.actionSetSystemProxy(nil); refresh() }
    @objc func switchLanguage(_ sender:NSSegmentedControl) {
        UserDefaults.standard.set([sender.selectedSegment==0 ? "zh-Hans":"en"],forKey:"AppleLanguages")
        NSAlert.alert(with:tr("重启应用后切换语言。","Restart to apply the language."))
    }
    @objc func autoChanged(_ sender:NSButton){UserDefaults.standard.set(sender.state == .on,forKey:"vergeAuto")}
    @objc func selectTheme() {
        UserDefaults.standard.set(theme.selectedSegment,forKey:"maxTheme")
        Self.applyAppearance()
    }
}

final class Tunnel {
    static let shared = Tunnel()
    var flag:URL?
    var running=false
    var busy=false
    var onChange:(()->Void)?
    func stop(){
        if let f=flag { try? FileManager.default.removeItem(at:f) }
        flag=nil
        onChange?()
    }
    func start(_ stack:String){
        guard !busy, standaloneCoreAlive()==1, RemoteControlManager.selectConfig==nil,
              let en=NetworkChangeNotifier.getPrimaryInterface(), en.hasPrefix("en"),
              let dir=Bundle.main.resourceURL,
              let script=try? String(contentsOf:dir.appendingPathComponent("tun.sh"),encoding:.utf8),
              SHA256.hash(data:Data(script.utf8)).map({String(format:"%02x",$0)}).joined()=="fdec60cf53efac436dfb44fb497bd8b096e66e4dc22c375d6dc674785ee08f85"
        else { NSAlert.alert(with:tr("需要本地内核及 Wi-Fi 或以太网连接。","Requires local Mihomo and Wi-Fi or Ethernet."));return }
        let file=URL(fileURLWithPath:"/private/tmp/MaxTun-"+UUID().uuidString)
        guard FileManager.default.createFile(atPath:file.path,contents:Data()),
              pinInterface(en.goStringBuffer())==1 else {
            try? FileManager.default.removeItem(at:file)
            NSAlert.alert(with:tr("无法绑定出口网卡。","Could not bind the outbound interface."));return
        }
        let existing=tunnelNames()
        flag=file;busy=true;onChange?()
        func quote(_ s:String)->String { "'"+s.replacingOccurrences(of:"'",with:"'\\''")+"'" }
        let args=[String(standaloneMixedPort()),stack,String(getpid()),file.path,dir.appendingPathComponent("tun-core.bin").path]
        let command="/bin/sh -c "+quote(script)+" MaxTun "+args.map(quote).joined(separator:" ")
        let proc=Process()
        proc.executableURL=URL(fileURLWithPath:"/usr/bin/osascript")
        proc.arguments=["-e","on run argv","-e","do shell script (item 1 of argv) with administrator privileges","-e","end run",command]
        proc.terminationHandler={ _ in DispatchQueue.main.async {self.finished()} }
        do { try proc.run() } catch { finished();return }
        Timer.scheduledTimer(withTimeInterval:1,repeats:true){ timer in
            guard self.flag==file else {timer.invalidate();return}
            let added=self.tunnelNames().subtracting(existing)
            guard !added.isEmpty else {return}
            timer.invalidate()
            DispatchQueue.global(qos:.utility).async {
                // Read the routing table only. These lookups send no test packets.
                for _ in 0..<6 {
                    guard FileManager.default.fileExists(atPath:file.path) else {return}
                    if let name=Self.route("1.1.1.1"), added.contains(name), Self.route("208.67.222.222")==name {
                        DispatchQueue.main.async {
                            guard self.flag==file else {return}
                            self.running=true
                            self.onChange?()
                        }
                        return
                    }
                    Thread.sleep(forTimeInterval:0.5)
                }
                DispatchQueue.main.async {
                    guard self.flag==file else {return}
                    self.stop()
                    NSAlert.alert(with:tr("未确认 IPv4 路由已进入新隧道，已请求停止 TUN。","Could not verify IPv4 routes. Stopping TUN."))
                }
            }
        }
    }
    private static func route(_ ip:String)->String? {
        let task=Process()
        let pipe=Pipe()
        task.executableURL=URL(fileURLWithPath:"/sbin/route")
        task.arguments=["-n","get",ip]
        task.standardOutput=pipe
        do {try task.run()} catch {return nil}
        let output=String(decoding:pipe.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self)
        task.waitUntilExit()
        guard task.terminationStatus==0 else {return nil}
        for line in output.split(separator:"\n") {
            let parts=line.split(whereSeparator:{$0.isWhitespace})
            if parts.count==2 && parts[0]=="interface:" {return String(parts[1])}
        }
        return nil
    }
    private func tunnelNames()->Set<String>{
        var names=Set<String>()
        var addr:UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addr)==0, let first=addr else{return []}
        defer{freeifaddrs(first)}
        var ptr:UnsafeMutablePointer<ifaddrs>?=first
        while let cur=ptr {
            defer{ptr=cur.pointee.ifa_next}
            guard String(cString:cur.pointee.ifa_name).hasPrefix("utun"), let sa=cur.pointee.ifa_addr, sa.pointee.sa_family==AF_INET else{continue}
            let ip=UnsafeRawPointer(sa).assumingMemoryBound(to:sockaddr_in.self).pointee.sin_addr
            if String(cString:inet_ntoa(ip)).hasPrefix("198.18.") { names.insert(String(cString:cur.pointee.ifa_name)) }
        }
        return names
    }
    private func finished(){
        let failed=flag != nil
        busy=false;running=false
        _=pinInterface("".goStringBuffer())
        stop()
        if failed { NSAlert.alert(with:tr("TUN 已停止，请检查授权或其他 VPN。","TUN stopped. Check authorization or another VPN.")) }
    }
}

final class NetworkPreferences:SettingsPane {
    let mode=NSPopUpButton()
    let servers=NSTextField()
    let tunnel=NSButton()
    let stack=NSPopUpButton()
    let save=NSButton()
    let dnsURL=URL(fileURLWithPath:kConfigFolderPath).appendingPathComponent(".core/dns.json")
    let modes=["inherit","off","redir-host","fake-ip"]
    let types=["system","mixed","gvisor"]
    override func loadView(){
        view=NSView(frame:NSRect(x:0,y:0,width:610,height:500))
        mode.addItems(withTitles:[tr("沿用配置","Use profile"),tr("关闭","Off"),tr("真实地址","Redir-Host"),tr("虚拟地址","Fake-IP")])
        stack.addItems(withTitles:[tr("系统","System"),tr("混合","Mixed"),"gVisor"])
        stack.selectItem(at:types.firstIndex(of:UserDefaults.standard.string(forKey:"tunStack") ?? "mixed") ?? 1)
        if let data=try? Data(contentsOf:dnsURL),let info=try? JSONSerialization.jsonObject(with:data) as? [String:Any] {
            mode.selectItem(at:modes.firstIndex(of:info["mode"] as? String ?? "") ?? 0)
            servers.stringValue=(info["servers"] as? [String] ?? []).joined(separator:", ")
        }
        servers.placeholderString="1.1.1.1, 8.8.8.8"
        servers.widthAnchor.constraint(equalToConstant:280).isActive=true
        mode.target=self;mode.action=#selector(refresh)
        save.title=tr("保存并重载","Save and reload");save.target=self;save.action=#selector(apply)
        tunnel.target=self;tunnel.action=#selector(toggle)
        servers.bezelStyle = .roundedBezel
        let dns=section("DNS","network",[
            setting(tr("解析模式","DNS mode"),mode),
            setting(tr("上游服务器","Resolvers"),servers),
            note(tr("仅影响 Mihomo。多个 IP 或 HTTPS 地址用逗号分隔。","Applies to Mihomo only. Separate IP or HTTPS addresses with commas.")),
            row([NSView(),save])])
        let tun=section(tr("增强模式 · 实验性","TUN (Beta)"),"point.3.connected.trianglepath.dotted",[
            setting(tr("协议栈","Network stack"),stack),
            setting(tr("IPv4 隧道","IPv4 tunnel"),tunnel),
            note(tr("需要管理员授权。请先断开其他 VPN，切换网络前关闭隧道。","Experimental. Requires administrator approval. Disconnect other VPNs first and stop the tunnel before changing networks."))])
        let details=NSButton(title:tr("连接详情","Connections"),target:AppDelegate.shared,action:#selector(AppDelegate.actionConnections(_:)))
        let configs=NSButton(title:tr("配置","Configs"),target:self,action:#selector(openConfigs(_:)))
        let subscriptions=NSButton(title:tr("订阅","Subscriptions"),target:self,action:#selector(openSubscriptions(_:)))
        let tools=NSButton(title:tr("工具","Tools"),target:self,action:#selector(openTools(_:)))
        managementButtons=[configs,subscriptions,details,tools]
        NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:NSWindow.didBecomeKeyNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:UserDefaults.didChangeNotification,object:nil)
        func entry(_ name:String,_ button:NSButton)->NSView {
            button.widthAnchor.constraint(equalToConstant:187).isActive=true
            button.cell?.lineBreakMode = .byTruncatingMiddle
            if button !== details {button.image=NSImage(systemSymbolName:"chevron.up.chevron.down",accessibilityDescription:nil);button.imagePosition = .imageTrailing;button.imageScaling = .scaleProportionallyDown}
            button.setAccessibilityLabel(name)
            return setting(name,button)
        }
        let management=section(tr("管理","Management"),"folder",[
            entry(tr("配置","Configs"),configs),entry(tr("订阅","Subscriptions"),subscriptions),
            entry(tr("连接详情","Connections"),details),entry(tr("工具","Tools"),tools)])
        arrange([dns,tun,management])
        Tunnel.shared.onChange={ [weak self] in
            self?.refresh()
            AppDelegate.shared.statusItemView?.updateViewStatus(enableProxy:SystemProxyManager.shared.active)
        }
        refresh()
    }
    private var managementButtons=[NSButton]()
    override func viewWillAppear(){super.viewWillAppear();refresh()}
    @objc func refresh(){
        if !Thread.isMainThread {DispatchQueue.main.async { [weak self] in self?.refresh() };return}
        if managementButtons.count==4 {
            let tab=UserDefaults.standard.integer(forKey:"connectionTab")
            let titles=[ConfigManager.selectConfigName,
                RemoteConfigManager.autoUpdateEnable ? tr("自动更新","Auto update") : tr("手动更新","Manual update"),
                tab==1 ? tr("活跃连接","Active connections") : tr("最近连接","Recent connections"),
                lastTool ?? tr("日志 · ","Log · ")+ConfigManager.selectLoggingApiLevel.rawValue.uppercased()]
            for (button,title) in zip(managementButtons,titles) {
                button.title=String(title.prefix(24))
                button.toolTip=title
            }
        }
        servers.isEnabled=mode.indexOfSelectedItem>1
        let t=Tunnel.shared
        stack.isEnabled = !t.busy
        tunnel.isEnabled = !t.busy || t.flag != nil
        tunnel.title = !t.busy ? tr("开启 TUN…","Start TUN…") : t.running ? tr("关闭 TUN","Stop TUN") : tr("正在连接 · 取消","Starting · Cancel")
    }
    private var lastTool:String?
    private func present(_ items:[NSMenuItem],from b:NSButton){
        let menu=NSMenu()
        menu.autoenablesItems=false
        for source in items where !source.isHidden && !source.isSeparatorItem {
            let item=NSMenuItem(title:source.title.trimmingCharacters(in:.whitespaces),action:#selector(runItem(_:)),keyEquivalent:"")
            item.tag = b === managementButtons.last ? 1 : 0
            item.target=self
            item.representedObject=source
            item.state=source.state
            item.isEnabled=source.isEnabled
            menu.addItem(item)
        }
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:b.isFlipped ? b.bounds.maxY+4 : -4),in:b)
    }
    @objc private func runItem(_ item:NSMenuItem){
        guard let source=item.representedObject as? NSMenuItem else{return}
        if item.tag==1 {lastTool=item.title;refresh()}
        if let child=source.submenu {
            DispatchQueue.main.async {child.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)}
        } else if let action=source.action {NSApp.sendAction(action,to:source.target,from:source)}
    }
    @objc private func importProfile(){
        guard let window=view.window else{return}
        let picker=NSOpenPanel()
        picker.allowedFileTypes=["yaml","yml"]
        picker.beginSheetModal(for:window){ result in
            guard result == .OK,let url=picker.url else{return}
            let base=url.deletingPathExtension().lastPathComponent
            guard !base.hasPrefix("."),!base.isEmpty else{return}
            let dir=URL(fileURLWithPath:kConfigFolderPath)
            var name=base
            var n=1
            while FileManager.default.fileExists(atPath:Paths.localConfigPath(for:name)){
                n+=1
                name=base+" (\(n))"
            }
            do {
                let dst=dir.appendingPathComponent(name+".yaml")
                try Data(contentsOf:url).write(to:dst,options:.withoutOverwriting)
                try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:dst.path)
                AppDelegate.shared.updateConfig(configName:name)
            }catch{NSAlert(error:error).runModal()}
        }
    }
    @objc private func openConfigs(_ b:NSButton){
        let app=AppDelegate.shared
        MenuItemFactory.generateSwitchConfigMenuItems { [weak self] profiles in
            guard let menu=app.configSeparatorLine.menu else{return}
            let commands=menu.items.drop(while:{$0 !== app.configSeparatorLine}).filter{$0.submenu==nil}
            var list=profiles+commands
            if RemoteControlManager.selectConfig==nil && !ICloudManager.shared.useiCloud.value {
                let load=NSMenuItem(title:tr("导入配置…","Import profile…"),action:#selector(NetworkPreferences.importProfile),keyEquivalent:"")
                load.target=self
                list.insert(load,at:profiles.count)
            }
            self?.present(list,from:b)
        }
    }
    @objc private func openSubscriptions(_ b:NSButton){
        present(AppDelegate.shared.remoteConfigAutoupdateMenuItem.menu?.items ?? [],from:b)
    }
    @objc private func openTools(_ b:NSButton){
        let app=AppDelegate.shared
        let groups=app.statusMenu.items.drop(while:{$0 !== app.separatorLineTop}).prefix(while:{$0 !== app.sepatatorLineEndProxySelect})
        let remote=app.configSeparatorLine.menu?.items.filter{$0.submenu != nil && $0.submenu !== app.remoteConfigAutoupdateMenuItem.menu} ?? []
        let logs=app.logLevelMenuItem.menu?.items.filter{$0.action == #selector(AppDelegate.actionShowLog(_:))} ?? []
        present(Array(groups)+remote+[app.logLevelMenuItem]+logs,from:b)
    }
    @objc func toggle(){
        if Tunnel.shared.busy {Tunnel.shared.stop();return}
        let type=types[stack.indexOfSelectedItem]
        UserDefaults.standard.set(type,forKey:"tunStack")
        Tunnel.shared.start(type)
    }
    @objc func apply(){
        guard standaloneCoreAlive()==1, RemoteControlManager.selectConfig==nil else{NSAlert.alert(with:tr("请先启动本地内核。","Start the local core first."));return}
        let values=servers.stringValue.split(separator:",").map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}
        if servers.isEnabled && (values.isEmpty || !values.allSatisfy({ value in
            var ip=in_addr();var ip6=in6_addr()
            if inet_pton(AF_INET,value,&ip)==1 || inet_pton(AF_INET6,value,&ip6)==1{return true}
            guard let url=URLComponents(string:value),url.scheme=="https",url.host != nil,url.user==nil,url.password==nil else{return false}
            return true
        })) {NSAlert.alert(with:tr("请输入有效的 IP 或 HTTPS 地址。","Enter valid IP or HTTPS resolvers."));return}
        let old=try? Data(contentsOf:dnsURL)
        do{
            let data=try JSONSerialization.data(withJSONObject:["mode":modes[mode.indexOfSelectedItem],"servers":values] as [String:Any])
            try data.write(to:dnsURL,options:.atomic)
            save.isEnabled=false
            AppDelegate.shared.updateConfig(showNotification:false){err in
                self.save.isEnabled=true
                if err != nil {
                    if let old {try? old.write(to:self.dnsURL,options:.atomic)}else{try? FileManager.default.removeItem(at:self.dnsURL)}
                } else {NSAlert.alert(with:tr("DNS 设置已生效。","DNS settings applied."))}
            }
        }catch{NSAlert.alert(with:error.localizedDescription)}
    }
}

final class InfoPane: SettingsPane {
    override func loadView(){
        view=NSView(frame:NSRect(x:0,y:0,width:540,height:454))
        let logo=AboutIcon()
        logo.widthAnchor.constraint(equalToConstant:108).isActive=true
        logo.heightAnchor.constraint(equalToConstant:108).isActive=true
        let title=label(tr("NetTrust · macOS 版","NetTrust for macOS"))
        title.font = .systemFont(ofSize:14,weight:.medium)
        let version=AppIdentity.title.replacingOccurrences(of:"NetTrust ",with:"Mihomo ")
        let text=NSStackView(views:[title,label(version,muted:true),label(tr("苹果芯片 · 个人版","Apple Silicon · Personal"),muted:true)])
        text.orientation = .vertical
        text.alignment = .leading
        let header=row([NSView(),logo,text,NSView()],gap:16)
        header.arrangedSubviews.first!.widthAnchor.constraint(equalTo:header.arrangedSubviews.last!.widthAnchor).isActive=true
        header.widthAnchor.constraint(equalToConstant:490).isActive=true
        header.heightAnchor.constraint(equalToConstant:172).isActive=true
        let core=NSButton(title:tr("立即检查…","Check now…"),target:AutoUpgardeManager.shared,action:#selector(AutoUpgardeManager.checkForUpdates(_:)))
        let daily=NSButton(checkboxWithTitle:tr("每天检查并下载稳定版内核","Check and download stable cores daily"),target:self,action:#selector(change(_:)))
        daily.state=UserDefaults.standard.bool(forKey:"vergeAuto") ? .on : .off
        arrange([header,section(tr("内核更新","Core updates"),"arrow.triangle.2.circlepath",[setting("Clash Verge Rev · Mihomo",core),row([daily,NSView()]),note(tr("仅更新内核，重启应用后生效。","Core updates take effect after restarting the app."))])])
    }
    @objc func change(_ b:NSButton){UserDefaults.standard.set(b.state == .on,forKey:"vergeAuto")}
}

final class SitePanel:NSViewController {
    let sites=[("ChatGPT","chatgpt.com"),("Claude","claude.ai"),("Gemini","gemini.google.com"),("Disney+","www.disneyplus.com"),("Netflix","www.netflix.com"),("Prime Video","www.primevideo.com"),("Spotify","open.spotify.com"),("TikTok","www.tiktok.com"),("YouTube Premium","www.youtube.com/premium"),("Bilibili","www.bilibili.com"),("Bahamut Anime","ani.gamer.com.tw")]
    var results=[NSTextField]()
    var buttons=[NSButton]()
    private var session:URLSession?
    override func loadView(){
        view=NSView(frame:NSRect(x:0,y:0,width:362,height:390))
        let tip=NSTextField(labelWithString:tr("网页响应 · 不代表地区或会员权限","HTTP response · not a region or plan check"))
        tip.font = .systemFont(ofSize:12,weight:.medium)
        tip.frame=NSRect(x:16,y:354,width:335,height:21)
        view.addSubview(tip)
        for (i,site) in sites.enumerated(){
            let y=CGFloat(322-i*28)
            let name=NSTextField(labelWithString:site.0)
            name.frame=NSRect(x:16,y:y,width:136,height:20)
            let result=NSTextField(labelWithString:"—")
            result.frame=NSRect(x:153,y:y,width:156,height:20)
            result.font = .monospacedDigitSystemFont(ofSize:12,weight:.regular)
            let retry=NSButton(image:NSImage(systemSymbolName:"arrow.clockwise",accessibilityDescription:site.0)!,target:self,action:#selector(test(_:)))
            retry.tag=i
            retry.isBordered=false
            retry.frame=NSRect(x:316,y:y,width:28,height:22)
            results.append(result)
            buttons.append(retry)
            for v in [name,result,retry] as [NSView]{view.addSubview(v)}
        }
        let all=NSButton(title:tr("全部重测","Retest all"),target:self,action:#selector(runAll))
        all.frame=NSRect(x:208,y:5,width:140,height:30)
        view.addSubview(all)
        let config=URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary=["HTTPSEnable":1,"HTTPSProxy":"127.0.0.1","HTTPSPort":Int(standaloneMixedPort())]
        config.timeoutIntervalForResource=10
        config.httpShouldSetCookies=false
        session=URLSession(configuration:config)
    }
    func cancelChecks(){session?.invalidateAndCancel()}
    @objc func runAll(){buttons.filter{$0.isEnabled}.forEach{test($0)}}
    @objc func test(_ b:NSButton){
        let i=b.tag
        b.isEnabled=false
        let result=results[i]
        result.stringValue=tr("检测中…","Checking…")
        result.textColor = .secondaryLabelColor
        var request=URLRequest(url:URL(string:"https://"+sites[i].1)!)
        request.httpMethod="HEAD"
        let start=ProcessInfo.processInfo.systemUptime
        session?.dataTask(with:request){_,response,error in
            let ms=Int((ProcessInfo.processInfo.systemUptime-start)*1000)
            let code=(response as? HTTPURLResponse)?.statusCode ?? 0
            DispatchQueue.main.async{
                b.isEnabled=true
                result.toolTip=error?.localizedDescription
                if code==0 {
                    result.stringValue=(error as? URLError)?.code == .timedOut ? tr("超时","Timeout") : tr("连接失败","Failed")
                    result.textColor = .systemRed
                }else{
                    result.stringValue="HTTP \(code) · \(ms) ms"
                    result.textColor=(200..<300).contains(code) ? .systemGreen : .systemOrange
                }
            }
        }.resume()
    }
}
