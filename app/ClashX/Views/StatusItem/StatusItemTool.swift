//
//  StatusItemTool.swift
//  ClashX Pro
//
//  Created by yicheng on 2023/3/1.
//  Copyright © 2023 west2online. All rights reserved.
//

import AppKit

enum StatusItemTool {
    static func updateBrand(){
        let theme=UserDefaults.standard.integer(forKey:"maxTheme")
        let dark=theme==2 || (theme==0 && NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua)
        let art=AboutIcon.artwork(dark,size:1024)
        guard let bitmap=art.cgImage(forProposedRect:nil,context:nil,hints:nil) else{return}
        let icon=NSImage(cgImage:bitmap,size:art.size)
        NSApp.applicationIconImage=icon
        let view=NSImageView(image:icon)
        view.imageScaling = .scaleProportionallyUpOrDown
        NSApp.dockTile.contentView=view
        NSApp.dockTile.display()
    }
    static func cloud(_ enabled:Bool, connecting:Bool=false)->NSImage {
        let image=NSImage(size:NSSize(width:20,height:18),flipped:false){ _ in
            NSColor.black.setFill()
            let path=NSBezierPath()
            path.move(to:NSPoint(x:4.875,y:3.475))
            path.curve(to:NSPoint(x:1.375,y:6.725),controlPoint1:NSPoint(x:2.750,y:3.475),controlPoint2:NSPoint(x:1.375,y:4.875))
            path.curve(to:NSPoint(x:4.475,y:10.150),controlPoint1:NSPoint(x:1.375,y:8.600),controlPoint2:NSPoint(x:2.725,y:9.925))
            path.curve(to:NSPoint(x:9.575,y:14.525),controlPoint1:NSPoint(x:4.900,y:12.700),controlPoint2:NSPoint(x:7.050,y:14.525))
            path.curve(to:NSPoint(x:14.800,y:10.300),controlPoint1:NSPoint(x:12.225,y:14.525),controlPoint2:NSPoint(x:14.350,y:12.625))
            path.curve(to:NSPoint(x:18.525,y:6.750),controlPoint1:NSPoint(x:16.925,y:10.150),controlPoint2:NSPoint(x:18.525,y:8.725))
            path.curve(to:NSPoint(x:15.025,y:3.475),controlPoint1:NSPoint(x:18.525,y:4.875),controlPoint2:NSPoint(x:17.075,y:3.475))
            path.close()
            NSColor.black.setStroke()
            path.lineWidth=1.9
            path.lineJoinStyle = .round
            path.stroke()
            func line(_ a:NSPoint,_ b:NSPoint,_ width:CGFloat,_ clear:Bool){
                NSGraphicsContext.saveGraphicsState()
                let ctx=NSGraphicsContext.current!.cgContext
                ctx.setBlendMode(clear ? .clear : .normal)
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(width);ctx.setLineCap(.round)
                ctx.move(to:a)
                ctx.addLine(to:b)
                ctx.strokePath()
                NSGraphicsContext.restoreGraphicsState()
            }
            if connecting {
                for x in [7,10,13] {
                    NSBezierPath(ovalIn:NSRect(x:CGFloat(x)-0.8,y:7,width:1.6,height:1.6)).fill()
                }
            } else if !enabled {
                let a=NSPoint(x:2,y:16),b=NSPoint(x:18,y:1.7)
                line(a,b,4,true);line(a,b,1.6,false)
            }
            return true
        }
        image.isTemplate=true
        return image
    }
    static let font: NSFont = {
        let fontSize: CGFloat = 9
        let font: NSFont
        if let fontName = UserDefaults.standard.string(forKey: "kStatusMenuFontName"),
           let f = NSFont(name: fontName, size: fontSize) {
            font = f
        } else {
            font = NSFont.menuBarFont(ofSize: fontSize)
        }
        return font
    }()
}
