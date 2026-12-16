import Cocoa
import RxSwift

class SettingsPane: NSViewController {
    func row(_ items: [NSView], gap: CGFloat = 10) -> NSStackView {
        let stack = NSStackView(views: items)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = gap
        return stack
    }
    func label(_ text: String, muted: Bool = false) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: muted ? 12 : 13)
        field.textColor = muted ? .secondaryLabelColor : .labelColor
        return field
    }
    func section(_ title: String, _ symbol: String, _ rows: [NSView]) -> NSStackView {
        let name=NSTextField(wrappingLabelWithString:title+tr("：",":"))
        name.font = .systemFont(ofSize:13,weight:.semibold)
        name.alignment = .right
        name.preferredMaxLayoutWidth=124
        name.widthAnchor.constraint(equalToConstant:124).isActive=true
        let list=NSStackView(views:rows)
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing=10
        for item in rows {item.widthAnchor.constraint(equalToConstant:412).isActive=true}
        let holder=NSView()
        holder.addSubview(name)
        name.translatesAutoresizingMaskIntoConstraints=false
        holder.widthAnchor.constraint(equalToConstant:124).isActive=true
        name.trailingAnchor.constraint(equalTo:holder.trailingAnchor).isActive=true
        let group=row([holder,list],gap:14)
        func firstText(_ v:NSView)->NSView {
            if let stack=v as? NSStackView,let child=stack.arrangedSubviews.first(where:{($0 as? NSTextField)?.stringValue != "●"}) {return firstText(child)}
            return v
        }
        name.firstBaselineAnchor.constraint(equalTo:firstText(rows[0]).firstBaselineAnchor).isActive=true
        holder.heightAnchor.constraint(equalTo:rows[0].heightAnchor).isActive=true
        group.alignment = .top
        return group
    }
    func setting(_ title:String, _ control:NSView)->NSView {
        {
            let dot=label("●")
            dot.font = .systemFont(ofSize:8)
            dot.textColor = .tertiaryLabelColor
            return row([dot,label(title),NSView(),control],gap:7)
        }()
    }
    func note(_ text:String)->NSView {
        let line=NSTextField(wrappingLabelWithString:text)
        line.font = .systemFont(ofSize:12)
        line.textColor = .secondaryLabelColor
        line.preferredMaxLayoutWidth=410
        return line
    }
    func arrange(_ sections:[NSView]){
        let stack=NSStackView(views:sections)
        stack.orientation = .vertical
        stack.spacing=25
        stack.translatesAutoresizingMaskIntoConstraints=false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo:view.centerXAnchor),
            stack.topAnchor.constraint(equalTo:view.topAnchor,constant:26),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo:view.leadingAnchor,constant:16),
            view.bottomAnchor.constraint(greaterThanOrEqualTo:stack.bottomAnchor,constant:16)
        ])
    }
}

final class GeneralSettingViewController: SettingsPane, NSTextFieldDelegate {
    private let bag = DisposeBag()
    private let proxy = NSTextField()
    private let api = NSTextField()
    private let secret = NSSecureTextField()
    private let benchmark = NSTextField()
    private let wifiCount = NSTextField(labelWithString: "")
    private let bypassCount = NSTextField(labelWithString: "")

    private func button(_ title:String,_ action:Selector,_ state:Bool)->NSButton {
        let b = NSButton(checkboxWithTitle:title,target:self,action:action)
        b.state = state ? .on : .off
        return b
    }
    override func viewDidLoad(){
        super.viewDidLoad()
        let login = button(tr("登录时启动","Launch at login"),#selector(loginChanged),false)
        LaunchAtLogin.shared.isEnableVirable.map { $0 ? .on : .off }.bind(to:login.rx.state).disposed(by:bag)
        let quiet = button(tr("减少通知","Reduce notifications"),#selector(quietChanged),Settings.disableNoti)
        let ipv6 = button(tr("启用 IPv6","Enable IPv6"),#selector(ipv6Changed),Settings.enableIPV6)
        let speed=button(tr("显示网速","Show network indicator"),#selector(speedChanged),ConfigManager.shared.showNetSpeedIndicator)
        let general=section(tr("应用","Application"),"gearshape",
            [login,quiet,speed,ipv6].map{row([$0,NSView()])})
        proxy.stringValue = Settings.proxyPort == 0 ? "" : String(Settings.proxyPort)
        api.stringValue = Settings.apiPort == 0 ? "" : String(Settings.apiPort)
        let auto = tr("自动","Auto")
        proxy.placeholderString = auto + " · " + String(standaloneMixedPort())
        api.placeholderString = auto + " · " + ConfigManager.shared.apiPort
        secret.stringValue = Settings.apiSecret
        secret.placeholderString = tr("自动生成","Generated automatically")
        benchmark.stringValue = Settings.benchMarkUrl
        benchmark.placeholderString = Settings.defaultBenchmarkUrl
        for field in [proxy,api,secret,benchmark] {
            field.bezelStyle = .roundedBezel
            field.delegate = self
            field.cell?.isScrollable = true
            field.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
            field.setContentHuggingPriority(.defaultLow,for:.horizontal)
        }
        func caption(_ name:String)->NSTextField{
            let f=label(name)
            f.widthAnchor.constraint(equalToConstant:100).isActive=true
            return f
        }
        proxy.widthAnchor.constraint(equalToConstant:105).isActive=true
        api.widthAnchor.constraint(equalToConstant:105).isActive=true
        let network=section(tr("连接","Connection"),"network",[
            row([caption(tr("代理端口","Proxy port")),proxy,NSView()]),
            row([caption(tr("API 端口","API port")),api,NSView()]),
            row([caption(tr("API 密钥","API secret")),secret]),
            row([caption(tr("测速地址","Test URL")),benchmark]),
            note(tr("修改端口、密钥或 IPv6 后请重启应用。","Restart after changing ports, the secret or IPv6."))
        ])
        func rule(_ name:String,_ count:NSTextField,_ wifi:Bool)->NSView {
            count.textColor = .secondaryLabelColor
            count.font = .systemFont(ofSize:12)
            let edit=NSButton(title:tr("编辑…","Edit…"),target:self,action:#selector(editList))
            edit.tag=wifi ? 1 : 0
            edit.bezelStyle = .rounded
            edit.widthAnchor.constraint(equalToConstant:78).isActive=true
            return row([label(name),NSView(),count,edit])
        }
        let separator=NSBox()
        separator.boxType = .separator
        let rules=section(tr("系统代理例外","Proxy exceptions"),"arrow.triangle.branch",[
            rule(tr("在指定 Wi-Fi 下暂停代理","Pause proxy on Wi-Fi"),wifiCount,true),

            rule(tr("直连地址与域名","Bypass hosts and domains"),bypassCount,false)
        ])
        if CommandLine.arguments.contains("--verify-settings"){
            proxy.stringValue="17890";api.stringValue="65113";secret.stringValue="example";benchmark.stringValue=Settings.defaultBenchmarkUrl
        }
        arrange([general,network,rules])
        refresh()
    }
    @objc private func speedChanged(_ b:NSButton){ConfigManager.shared.showNetSpeedIndicator = b.state == .on}
    @objc private func loginChanged(_ b:NSButton){ LaunchAtLogin.shared.isEnabled = b.state == .on }
    @objc private func quietChanged(_ b:NSButton){ Settings.disableNoti = b.state == .on }
    @objc private func ipv6Changed(_ b:NSButton){ Settings.enableIPV6 = b.state == .on }
    func controlTextDidEndEditing(_ obj: Notification) {
        guard let field=obj.object as? NSTextField else{return}
        let value=field.stringValue
        if field === secret {Settings.apiSecret=value;return}
        if field === benchmark {
            if value.isEmpty || value.isUrlVaild(){Settings.benchMarkUrl=value}
            else {NSSound.beep()}
            field.stringValue=Settings.benchMarkUrl
            return
        }
        if let n=Int(value.isEmpty ? "0":value),(0...65535).contains(n) {
            if field === proxy { Settings.proxyPort=n } else { Settings.apiPort=n }
        } else {NSSound.beep()}
        let n=field === proxy ? Settings.proxyPort : Settings.apiPort
        field.stringValue=n==0 ? "" : String(n)
    }
    private func refresh(){
        let n=Settings.disableSSIDList.count, m=Settings.proxyIgnoreList.count
        wifiCount.stringValue=n==0 ? tr("未设置","None") : tr("\(n) 个网络","\(n) "+(n==1 ? "network":"networks"))
        bypassCount.stringValue=tr("\(m) 项","\(m) "+(m==1 ? "entry":"entries"))
    }
    static func parse(_ text:String,wifi:Bool)->[String] {
        var seen=Set<String>()
        let split=wifi ? CharacterSet.newlines : CharacterSet.newlines.union(CharacterSet(charactersIn:",，"))
        return text.components(separatedBy:split).map{$0.trimmingCharacters(in:.whitespaces)}.filter{!$0.isEmpty && seen.insert($0).inserted}
    }
    @objc private func editList(_ sender:NSButton){
        guard let window=view.window else{return}
        let wifi=sender.tag==1
        let alert=NSAlert()
        alert.messageText=wifi ? tr("暂停代理的 Wi-Fi","Pause on Wi-Fi") : tr("直连地址与域名","Proxy bypass list")
        alert.informativeText=wifi ? tr("每行输入一个 Wi-Fi 名称。识别当前网络可能需要定位权限。","Enter one Wi-Fi name per line. Identifying your network may require location access.") : tr("每行输入一个主机、域名或网段。下次开启系统代理时生效。","Enter one host, domain or subnet per line. Changes apply next time you enable the system proxy.")
        let scroll=NSTextView.scrollableTextView()
        scroll.frame=NSRect(x:0,y:0,width:380,height:220)
        scroll.borderType = .bezelBorder
        let text=scroll.documentView as! NSTextView
        text.isRichText=false
        text.isAutomaticQuoteSubstitutionEnabled=false
        text.isAutomaticDashSubstitutionEnabled=false
        text.isAutomaticTextReplacementEnabled=false
        text.font = .monospacedSystemFont(ofSize:13,weight:.regular)
        text.textContainerInset=NSSize(width:8,height:8)
        text.string=(wifi ? Settings.disableSSIDList : Settings.proxyIgnoreList).joined(separator:"\n")
        alert.accessoryView=scroll
        alert.addButton(withTitle:tr("保存","Save"))
        alert.addButton(withTitle:tr("取消","Cancel"))
        if !wifi {
            let reset=alert.addButton(withTitle:tr("恢复默认","Defaults"))
            reset.target=self
            reset.action=#selector(resetDraft)
        }
        alert.window.initialFirstResponder=text
        draft=text
        alert.beginSheetModal(for:window){ [weak self] result in
            guard result == .alertFirstButtonReturn else{return}
            let values=Self.parse(text.string,wifi:wifi)
            if wifi {
                Settings.disableSSIDList=values
                SSIDSuspendTool.shared.showNoticeOnNotPermission=true
                SSIDSuspendTool.shared.requestPermissionIfNeed()
                SSIDSuspendTool.shared.update()
            } else {Settings.proxyIgnoreList=values}
            self?.refresh()
        }
    }
    private weak var draft:NSTextView?
    @objc private func resetDraft(){draft?.string=Settings.proxyIgnoreListDefaultValue.joined(separator:"\n")}
}
