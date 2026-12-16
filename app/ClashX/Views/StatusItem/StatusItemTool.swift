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
        let dark=NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        NSApp.applicationIconImage=AboutIcon.artwork(dark,size:1024)
    }
    static func cloud(_ enabled:Bool)->NSImage {
        let image=NSImage(size:NSSize(width:20,height:18),flipped:false){ _ in
            NSColor.black.setFill()
            let path=NSBezierPath()
            path.move(to:NSPoint(x:5,y:2.5))
            path.curve(to:NSPoint(x:4.6,y:13),controlPoint1:NSPoint(x:-1.6,y:2.5),controlPoint2:NSPoint(x:-1.4,y:12.5))
            path.curve(to:NSPoint(x:16.7,y:11.7),controlPoint1:NSPoint(x:8,y:17.6),controlPoint2:NSPoint(x:14.8,y:16.5))
            path.curve(to:NSPoint(x:15.5,y:2.5),controlPoint1:NSPoint(x:22,y:9.8),controlPoint2:NSPoint(x:20,y:2.5))
            path.close()
            path.fill()
            func line(_ a:NSPoint,_ b:NSPoint,_ width:CGFloat,_ clear:Bool){
                NSGraphicsContext.saveGraphicsState()
                let ctx=NSGraphicsContext.current!.cgContext
                ctx.setBlendMode(clear ? .clear : .normal)
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(width);ctx.setLineCap(.round)
                ctx.move(to:a)
                if clear && width<2 {ctx.addCurve(to:b,control1:CGPoint(x:9,y:3),control2:CGPoint(x:9,y:17))}
                else {ctx.addLine(to:b)}
                ctx.strokePath()
                NSGraphicsContext.restoreGraphicsState()
            }
            line(NSPoint(x:2,y:5),NSPoint(x:16,y:12),1.2,true)
            if !enabled {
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
