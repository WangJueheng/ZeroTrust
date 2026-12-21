import Cocoa

enum AppIdentity {
    static var title: String {
        let active = standaloneCoreVersion()?.toString() ?? ""
        let bundled = (Bundle.main.object(forInfoDictionaryKey: "coreVersion") as? String)?.split(separator: " ").first.map(String.init) ?? ""
        let version = active.isEmpty ? bundled : active
        return "NetTrust " + (version.hasPrefix("v") ? version : "v" + version)
    }
}

final class AboutIcon: NSView {
    private let light = NSImage(named:"AboutLight")
    private let dark = NSImage(named:"AboutDark")
    var usesDarkImage: Bool { effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua }
    var image: NSImage? { usesDarkImage ? dark : light }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
    override func draw(_ dirtyRect: NSRect) {
        Self.artwork(usesDarkImage,size:bounds.width).draw(in:bounds)
    }
    static func artwork(_ darkMode:Bool,size:CGFloat)->NSImage {
        let dimensions=NSSize(width:size,height:size)
        let source=NSImage(named:darkMode ? "AboutDark":"AboutLight")
        return NSImage(size:dimensions,flipped:false) { _ in
        guard let image=source else{return false}
        let bounds=NSRect(origin:.zero,size:dimensions)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current?.imageInterpolation = .high
        let target = bounds.insetBy(dx:size*0.07,dy:size*0.07)
        image.draw(in:target,from:.zero,operation:.sourceOver,fraction:1)
        return true
        }
    }
}

final class AboutViewController: NSViewController, NibLoadable {
    private let heading = NSTextField(labelWithString: "")
    override func viewDidLoad() {
        super.viewDidLoad()
        title = tr("关于","About")
        heading.stringValue = AppIdentity.title
        heading.font = .systemFont(ofSize: 16, weight: .semibold)
        let icon = AboutIcon()
        icon.setAccessibilityLabel("NetTrust")
        let subtitle = NSTextField(labelWithString:"Apple Silicon · Personal")
        subtitle.font = .systemFont(ofSize:12,weight:.regular)
        subtitle.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [icon, heading, subtitle])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 5
        stack.setCustomSpacing(8,after:icon)
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 100),
            icon.heightAnchor.constraint(equalToConstant: 100),
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 26),
            stack.topAnchor.constraint(greaterThanOrEqualTo: view.topAnchor, constant: 22)
        ])
        preferredContentSize = NSSize(width: max(320,heading.intrinsicContentSize.width+60), height: 204)
    }
    override func viewWillAppear() {
        super.viewWillAppear()
        heading.stringValue = AppIdentity.title
        view.window?.styleMask.remove(.resizable)
        view.window?.setContentSize(preferredContentSize)
        view.window?.level = .floating
        NSApp.activate(ignoringOtherApps:true)
    }
}
