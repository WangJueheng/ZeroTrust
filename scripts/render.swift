import Cocoa
let app = NSApplication.shared
for prefix in ["About","Pane0","Pane1","Pane2","Pane3","Pane4"] { for dark in [true,false] {
    let url=URL(fileURLWithPath:"app/build/previews/"+prefix+(dark ? "Dark":"Light")+".png")
    let appearance = NSAppearance(named:dark ? .darkAqua:.aqua)!
    appearance.performAsCurrentDrawingAppearance {
        let content = NSImage(contentsOf:url)!
        let size=prefix=="About" ? NSSize(width:640,height:408) : prefix=="Pane4" ? NSSize(width:724,height:780) : NSSize(width:1200,height:1028)
        let bounds=NSRect(origin:.zero,size:size)
        let output=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width),pixelsHigh:Int(size.height),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:output)
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        content.draw(in:bounds)
        NSGraphicsContext.restoreGraphicsState()
        try! output.representation(using:.png,properties:[:])!.write(to:url)
    }
}
}
