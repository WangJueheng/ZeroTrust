import Cocoa

func tr(_ zh:String,_ en:String)->String {
    Bundle.main.preferredLocalizations.first?.hasPrefix("zh") == true ? zh : en
}

final class AutoUpgardeManager: NSObject {
    static let shared = AutoUpgardeManager()
    private var busy = false
    private let prefs = UserDefaults.standard
    func setup() {
        prefs.register(defaults:["vergeAuto":true])
        DispatchQueue.main.asyncAfter(deadline:.now()+15){self.tick()}
        Timer.scheduledTimer(withTimeInterval:3600,repeats:true){ _ in self.tick() }
    }
    private func tick(){
        if prefs.bool(forKey:"vergeAuto"), Date().timeIntervalSince1970-prefs.double(forKey:"vergeLast") >= 86400, standaloneCoreAlive()==1 { check(false) }
    }
    @objc func checkForUpdates(_ sender:Any){ check(true) }
    private func check(_ manual:Bool){
        if busy { if manual { NSAlert.alert(with:tr("正在检查内核…","Checking the core…")) };return }
        busy=true
        DispatchQueue.global(qos:.utility).async {
            let s=checkVergeCore()?.toString() ?? "Error"
            DispatchQueue.main.async {
                self.busy=false
                if s=="pending" || s=="current" { self.prefs.set(Date().timeIntervalSince1970,forKey:"vergeLast") }
                let msg=s=="pending" ? tr("新内核已校验，重启应用后生效。","Core verified. Restart the app to activate it.") : s=="current" ? tr("已是最新稳定内核。","The stable core is up to date.") : s
                if manual { NSAlert.alert(with:msg) }
                else if s=="pending" { NSUserNotificationCenter.default.post(title:"ZeroTrust",info:msg) }
            }
        }
    }
    func addChannelMenuItem(_ button:NSPopUpButton){button.isEnabled=false}
}
