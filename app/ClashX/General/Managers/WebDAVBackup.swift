import Cocoa
import Security
import CryptoKit

// Only the fixed HTTPS origin may receive credentials or subscription contents.
final class NutstoreClient: NSObject, URLSessionTaskDelegate {
    static let folder=URL(string:"https://dav.jianguoyun.com/dav/ZeroTrust/")!
    static func destination(_ name:String)->URL? {
        guard !name.isEmpty,!name.hasPrefix("."),!name.contains("/"),!name.contains("\\"),
              name.rangeOfCharacter(from:.controlCharacters)==nil else{return nil}
        return folder.appendingPathComponent(name+".yaml",isDirectory:false)
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void){
        completionHandler(nil)
    }
    // Called exclusively on a serial worker queue. No shared cookies or password cache.
    func send(_ user:String,_ password:String,file:URL?=nil,data:Data?=nil,config:URLSessionConfiguration = .ephemeral)->Int {
        config.urlCredentialStorage=nil
        config.httpShouldSetCookies=false
        config.urlCache=nil
        config.timeoutIntervalForResource=35
        let session=URLSession(configuration:config,delegate:self,delegateQueue:nil)
        defer{session.finishTasksAndInvalidate()}
        func request(_ method:String,_ url:URL,_ body:Data?=nil)->Int {
            guard url.absoluteString.hasPrefix(Self.folder.absoluteString) else{return -1}
            var req=URLRequest(url:url)
            req.httpMethod=method
            req.setValue("Basic "+Data((user+":"+password).utf8).base64EncodedString(),forHTTPHeaderField:"Authorization")
            if method=="PROPFIND" {req.setValue("0",forHTTPHeaderField:"Depth")}
            if let body {req.httpBody=body;req.setValue("application/octet-stream",forHTTPHeaderField:"Content-Type")}
            let done=DispatchSemaphore(value:0)
            final class Response: @unchecked Sendable {var code=0}
            let result=Response()
            session.dataTask(with:req){_,response,error in
                if error==nil {result.code=(response as? HTTPURLResponse)?.statusCode ?? 0}
                done.signal()
            }.resume()
            done.wait()
            return result.code
        }
        if let file,let data {
            let code=request("PUT",file,data)
            return [200,201,204].contains(code) ? 1 : code
        }
        let check=request("PROPFIND",Self.folder)
        if check==207 {return 1}
        guard check==404 else{return check}
        let create=request("MKCOL",Self.folder)
        return create==201 ? 1 : create
    }
}

final class WebDAVBackup:NSObject {
    static let shared=WebDAVBackup()
    static let changed=Notification.Name("ZeroTrust.WebDAV")
    private let worker=DispatchQueue(label:"org.zerotrust.webdav",qos:.utility)
    private let prefs=UserDefaults.standard
    private var user:String {prefs.string(forKey:"davUser") ?? ""}
    var configured:Bool {!user.isEmpty}
    var enabled:Bool {configured && prefs.bool(forKey:"davFolderAuto")}
    private var summaryText:String?
    var summary:String {
        let mode=enabled ? tr("自动备份","Automatic") : tr("手动备份","Manual")
        if let text=summaryText {return text}
        if user.isEmpty {return tr("未配置 · 仅备份 YAML","Not configured · YAML files only")}
        return mode+" · /ZeroTrust/"
    }
    private func status(_ s:String?){
        summaryText=s
        NotificationCenter.default.post(name:Self.changed,object:nil)
    }
    private var query:[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"org.zerotrust.client.webdav",kSecAttrAccount as String:"nutstore"]
    }
    private func store(_ account:String,_ password:String)->Bool {
        let values=[kSecValueData as String:Data((account+"\n"+password).utf8)]
        let result=SecItemUpdate(query as CFDictionary,values as CFDictionary)
        if result != errSecItemNotFound {return result==errSecSuccess}
        var record=query
        record[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        record[kSecValueData as String]=values[kSecValueData as String]
        return SecItemAdd(record as CFDictionary,nil)==errSecSuccess
    }
    private func secret(_ account:String)->String? {
        var q=query
        q[kSecReturnData as String]=true
        var item:CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&item)==errSecSuccess,let data=item as? Data,
              let pair=String(data:data,encoding:.utf8),pair.hasPrefix(account+"\n") else{return nil}
        return String(pair.dropFirst(account.count+1))
    }
    private func error(_ code:Int)->String {
        switch code {
        case 0:return tr("连接失败或超时","Connection failed or timed out")
        case 401,403:return tr("请检查账号、应用密码和权限","Check login and permissions")
        case 404,409:return tr("请重新验证云端目录","Verify the folder again")
        case 429,507:return tr("请求过多或云空间不足","Rate limit or storage quota reached")
        default:return tr("请求失败","Request failed")+" · HTTP "+String(code)
        }
    }
    @objc func configure(_ sender:NSButton){
        guard !running,let window=sender.window else{return}
        running=true
        let alert=NSAlert()
        alert.messageText=tr("坚果云 WebDAV","Nutstore WebDAV")
        alert.informativeText=tr("验证会检查或创建 ZeroTrust 文件夹。备份的 YAML 可能含密钥，云端同名文件会被覆盖。","Verification checks or creates the ZeroTrust folder. YAML may contain secrets. Matching cloud files will be replaced.")
        let email=NSTextField(string:user)
        email.placeholderString=tr("坚果云邮箱","Nutstore email")
        let pass=NSSecureTextField()
        pass.placeholderString=user.isEmpty ? tr("第三方应用密码","App password") : tr("留空沿用此账号已保存的密码","Leave blank to reuse saved password")
        let original=user
        let watcher=NotificationCenter.default.addObserver(forName:NSControl.textDidChangeNotification,object:email,queue:.main){ _ in pass.stringValue="" }
        if !original.isEmpty {
            worker.async {
                let saved=self.secret(original)
                DispatchQueue.main.async {
                    if email.stringValue==original, pass.stringValue.isEmpty, let saved {
                        pass.stringValue=saved
                    }
                }
            }
        }
        let stack=NSStackView(views:[NSTextField(labelWithString:NutstoreClient.folder.absoluteString),email,pass])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing=10
        for field in [email,pass] {field.widthAnchor.constraint(equalToConstant:365).isActive=true}
        stack.frame=NSRect(origin:.zero,size:stack.fittingSize)
        alert.accessoryView=stack
        alert.addButton(withTitle:tr("验证并保存","Verify & Save"))
        alert.addButton(withTitle:tr("取消","Cancel"))
        if !user.isEmpty {alert.addButton(withTitle:tr("断开并清除凭据","Disconnect & Forget"))}
        alert.window.initialFirstResponder=email
        alert.beginSheetModal(for:window){ result in
            NotificationCenter.default.removeObserver(watcher)
            self.running=false
            if result == .alertThirdButtonReturn {
                self.connected=false
                self.prefs.removeObject(forKey:"davUser")
                self.prefs.removeObject(forKey:"davFolderAuto")
                self.worker.async {
                    let code=SecItemDelete(self.query as CFDictionary)
                    DispatchQueue.main.async {self.status(nil)
                        if code != errSecSuccess && code != errSecItemNotFound {NSAlert.alert(with:tr("钥匙串删除失败","Could not clear Keychain"))}
                    }
                }
                return
            }
            guard result == .alertFirstButtonReturn else{return}
            let account=email.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
            let input=pass.stringValue

            guard account.contains("@"),!account.contains(":"),account.rangeOfCharacter(from:.controlCharacters)==nil else{NSAlert.alert(with:tr("请输入有效邮箱","Enter a valid email"));return}
            self.running=true
            sender.isEnabled=false
            self.status(tr("正在验证…","Verifying…"))
            self.worker.async {
                let password=input.isEmpty ? self.secret(account) ?? "" : input
                let code=password.isEmpty ? 401 : NutstoreClient().send(account,password)
                let saved=code==1 && self.store(account,password)
                DispatchQueue.main.async {
                    self.running=false
                    sender.isEnabled=true
                    if saved {
                        self.prefs.set(account,forKey:"davUser")
                        if original != account {self.prefs.set(false,forKey:"davFolderAuto")}
                        self.connected=true
                        self.status(tr("服务器已验证","Server verified"))
                    }else{
                        self.connected=false
                        let reason=code==1 ? tr("钥匙串保存失败","Keychain save failed") : self.error(code)
                        self.status(reason)
                        NSAlert.alert(with:reason)
                    }
                }
            }
        }
    }
    private(set) var connected=false
    private(set) var running=false
    private var timer:Timer?
    func start(){
        guard timer==nil else{return}
        scan()
        timer=Timer.scheduledTimer(withTimeInterval:120,repeats:true){ [weak self] _ in self?.scan() }
    }
    static func files(in root:URL)throws->[URL] {
        let keys:Set<URLResourceKey>=[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]
        let urls=try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles)
        var selected=[String:URL]()
        for url in urls.sorted(by:{$0.path<$1.path}) {
            let name=url.deletingPathExtension().lastPathComponent
            let ext=url.pathExtension.lowercased()
            guard ["yaml","yml"].contains(ext),NutstoreClient.destination(name) != nil else{continue}
            let info=try url.resourceValues(forKeys:keys)
            guard info.isRegularFile==true,info.isSymbolicLink==false,(info.fileSize ?? 0)>0 else{continue}
            if selected[name]==nil || ext=="yaml" {selected[name]=url}
        }
        return selected.values.sorted{$0.path<$1.path}
    }
    private func confirm()->Bool {
        let alert=NSAlert()
        alert.messageText=tr("备份配置目录中的所有 YAML？","Back up all YAML profiles?")
        alert.informativeText=kConfigFolderPath+"\n"+tr("仅上传顶层可见 .yaml 和 .yml 文件，可能含密钥。覆盖云端同名文件。自动模式会持续上传新增和变更文件。","Visible top-level .yaml and .yml files may contain secrets. Matching cloud files will be replaced. Automatic mode includes future changes.")
        alert.addButton(withTitle:tr("继续","Continue"))
        alert.addButton(withTitle:tr("取消","Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }
    @objc func mode(_ sender:NSSegmentedControl){
        let auto=sender.selectedSegment==1
        if auto && !confirm(){sender.selectedSegment=0;return}
        prefs.set(auto,forKey:"davFolderAuto")
        status(nil)
        if auto {scan()}
    }
    @objc func choose(_ sender:NSButton){
        guard !user.isEmpty else{configure(sender);return}
        if confirm(){scan(manual:true)}
    }
    func updated(){
        DispatchQueue.main.async {if self.enabled {self.scan()}}
    }
    private func scan(manual:Bool=false){
        let account=user
        guard !account.isEmpty,!running else{return}
        running=true
        let upload=manual || enabled
        status(upload ? tr("扫描中…","Scanning…") : tr("正在验证…","Verifying…"))
        worker.async {
            let client=NutstoreClient()
            let password=self.secret(account) ?? ""
            var code=password.isEmpty ? 401 : client.send(account,password)
            var count=0
            var readError=false
            if code==1 && upload {
                do {
                    for url in try Self.files(in:URL(fileURLWithPath:kConfigFolderPath)){
                        guard self.user==account,manual || self.enabled else{break}
                        guard let file=NutstoreClient.destination(url.deletingPathExtension().lastPathComponent),
                              let data=try? Data(contentsOf:url),!data.isEmpty else{readError=true;continue}
                        let key="davHash."+Data(SHA256.hash(data:Data((account+"\n"+file.absoluteString).utf8))).base64EncodedString()
                        let digest=Data(SHA256.hash(data:data))
                        if !manual && self.prefs.data(forKey:key)==digest {continue}
                        code=client.send(account,password,file:file,data:data)
                        guard code==1 else{break}
                        self.prefs.set(digest,forKey:key)
                        count+=1
                    }
                } catch {readError=true}
            }
            let ok=code==1
            let result = !ok ? self.error(code) : readError ? tr("部分文件读取失败","File read error") : upload ? tr("本次上传 ","Uploaded ")+String(count) : tr("已连接","Connected")
            DispatchQueue.main.async {
                self.running=false
                guard self.user==account else{return}
                self.connected=ok
                self.status(result+" · "+DateFormatter.localizedString(from:Date(),dateStyle:.none,timeStyle:.short))
            }
        }
    }
}
