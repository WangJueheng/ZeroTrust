import AppKit
import SystemConfiguration
import Security

final class SystemProxyManager {
    static let shared = SystemProxyManager()
    private let key = "localProxyReceipt"
    private let defaults = UserDefaults.standard
    private var auth: AuthorizationRef?
    private var session: SCPreferences?
    var hasSession: Bool {session != nil}

    // Only an explicit action in Settings may show the authorization dialog.
    private func networkRight(interactive: Bool) -> Bool {
        if auth == nil && interactive { _ = AuthorizationCreate(nil,nil,[],&auth) }
        guard let auth else{return false}
        return "system.preferences.network".withCString { name in
            var item=AuthorizationItem(name:name,valueLength:0,value:nil,flags:0)
            return withUnsafeMutablePointer(to:&item) { pointer in
                var rights=AuthorizationRights(count:1,items:pointer)
                let flags:AuthorizationFlags = interactive ? [.extendRights,.interactionAllowed] : [.extendRights]
                return AuthorizationCopyRights(auth,&rights,nil,flags,nil)==errAuthorizationSuccess
            }
        }
    }
    func canSwitchFromMenu() -> Bool {
        guard !busy, session != nil else{return false}
        if networkRight(interactive:false){return true}
        session=nil
        return false
    }

    private func lockSession(interactive:Bool=false) -> SCPreferences? {
        guard networkRight(interactive:interactive) else {session=nil;return nil}
        guard let auth, let prefs=session ?? SCPreferencesCreateWithAuthorization(nil,"NetTrust" as CFString,nil,auth) else {return nil}
        SCPreferencesSynchronize(prefs)
        guard SCPreferencesLock(prefs,false) else {return nil}
        session=prefs
        return prefs
    }

    func toggleSession(completion:@escaping ()->Void) {
        guard !busy else{return}
        if hasSession {
            defer {completion()}
            guard restore() else{return}
            session=nil
            if let auth {AuthorizationFree(auth,.destroyRights)}
            auth=nil
        } else {
            busy=true
            // Keep the pending AuthorizationRef isolated until the dialog returns.
            DispatchQueue.global(qos:.userInitiated).async {
                let pending=SystemProxyManager()
                if let prefs=pending.lockSession(interactive:true) {
                    SCPreferencesUnlock(prefs)
                }
                DispatchQueue.main.async {
                    if let old=self.auth { AuthorizationFree(old,[]) }
                    self.auth=pending.auth
                    self.session=pending.session
                    self.busy=false
                    completion()
                }
            }
        }
    }
    private(set) var busy = false
    var menuFailure: ((String)->Void)?
    var active: Bool { defaults.dictionary(forKey: key) != nil }

    private func primary() -> String? {
        guard let store = SCDynamicStoreCreate(nil, "NetTrust" as CFString, nil, nil) else { return nil }
        for entity in [kSCEntNetIPv4, kSCEntNetIPv6] {
            let path = SCDynamicStoreKeyCreateNetworkGlobalEntity(nil, kSCDynamicStoreDomainState, entity)
            if let info = SCDynamicStoreCopyValue(store, path) as? [String:Any],
               let id = info["PrimaryService"] as? String { return id }
        }
        return nil
    }

    func enableProxy() {
        let port = Int(standaloneMixedPort())
        enableProxy(port: port, socksPort: port)
    }

    func enableProxy(port: Int, socksPort: Int) {
        guard !active, RemoteControlManager.selectConfig == nil,
              standaloneCoreAlive() == 1, port > 0, port == Int(standaloneMixedPort()) else { return }
        _ = change(port)
    }

    @discardableResult func restore() -> Bool {
        !active || change(nil)
    }

    func disableProxy(forceDisable: Bool = false, complete: (() -> Void)? = nil) {
        _ = restore()
        complete?()
    }

    private func change(_ port: Int?) -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        func fail(_ message: String) -> Bool {
            if let menuFailure {menuFailure(message)} else {NSAlert.alert(with: message)}
            return false
        }
        let saved = defaults.dictionary(forKey: key)
        guard let id = saved?["service"] as? String ?? primary() else { return fail(tr("未找到活动网络，请检查 Wi-Fi 或以太网连接。","No active network service.")) }
        guard let prefs=lockSession() else { return fail(tr("未获得网络设置权限，或其他程序正在修改网络。请重试。","Network settings unavailable. Grant access in Settings and retry.")) }
        defer { SCPreferencesUnlock(prefs) }
        guard let service = SCNetworkServiceCopy(prefs, id as CFString),
              let proto = SCNetworkServiceCopyProtocol(service, kSCNetworkProtocolTypeProxies) else { return fail(tr("该网络服务没有可用的代理设置。","Proxy settings unavailable on this service.")) }
        let original = SCNetworkProtocolGetConfiguration(proto) as? [String:Any] ?? [:]
        var next = original
        var enabled = SCNetworkProtocolGetEnabled(proto)
        if let port {
            for name in ["HTTP","HTTPS","SOCKS"] {
                next[name+"Enable"] = 1
                next[name+"Proxy"] = "127.0.0.1"
                next[name+"Port"] = port
            }
            next["ProxyAutoConfigEnable"] = 0
            next["ProxyAutoDiscoveryEnable"] = 0
            next["ExceptionsList"] = Settings.proxyIgnoreList
            defaults.set(["service":id,"before":original,"after":next,"enabled":enabled] as [String:Any], forKey:key)
            enabled = true
        } else if let before = saved?["before"] as? [String:Any], let after = saved?["after"] as? [String:Any] {
            for name in ["HTTP","HTTPS","SOCKS"] {
                let keys = ["Enable","Proxy","Port"].map { name+$0 }
                if keys.allSatisfy({ (original[$0] as? NSObject)?.isEqual(after[$0]) == true }) {
                    for k in keys { next[k] = before[k] }
                }
            }
            for k in ["ProxyAutoConfigEnable","ProxyAutoDiscoveryEnable","ExceptionsList"] where (original[k] as? NSObject)?.isEqual(after[k]) == true {
                next[k] = before[k]
            }
            if NSDictionary(dictionary:next).isEqual(to:before) { enabled = saved?["enabled"] as? Bool ?? true }
        } else { return fail(tr("无法读取原代理设置。","Unable to read previous proxy settings.")) }
        guard SCNetworkProtocolSetConfiguration(proto, next as CFDictionary),
              SCNetworkProtocolSetEnabled(proto, enabled), SCPreferencesCommitChanges(prefs) else {
            if port != nil { defaults.removeObject(forKey:key) }
            return fail(tr("系统代理修改未提交，请检查 macOS 授权。","Proxy changes not committed. Check macOS authorization."))
        }
        guard SCPreferencesApplyChanges(prefs) else { return fail(tr("更改已保存但未生效，请再次点击代理开关恢复设置。","Changes saved but not applied. Toggle again to restore.")) }
        if port == nil { defaults.removeObject(forKey:key) }
        ConfigManager.shared.proxyPortAutoSet = active
        return true
    }
}
