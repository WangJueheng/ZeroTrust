//
//  SpeedTextView.swift
//  ClashX
//
//  Custom NSView that draws speed text directly using NSString.draw(at:withAttributes:)
//  instead of NSTextField, to avoid the rendering loop bug on macOS 26+ (Tahoe)
//  where NSTextField in NSStatusBarButton causes infinite redraws and high CPU usage.
//

import AppKit

class SpeedTextView: NSView {
    private var upSpeed: String = "0KB/s"
    private var downSpeed: String = "0KB/s"
    private var horizontal: Bool { UserDefaults.standard.bool(forKey:"netSpeedHorizontal") }
    private var combined: NSString { "↑ \(upSpeed)   ↓ \(downSpeed)" as NSString }
    private var rowFont: NSFont { .monospacedDigitSystemFont(ofSize:12,weight:.regular) }
    override var isFlipped: Bool { true }
    var textWidth: CGFloat {
        if horizontal { return ceil(combined.size(withAttributes:[.font:rowFont]).width) }
        return ceil([upSpeed,downSpeed].map { ($0 as NSString).size(withAttributes:[.font:StatusItemTool.font]).width }.max() ?? 0)
    }
    func update(up:String,down:String) {
        upSpeed=up
        downSpeed=down
        needsDisplay=true
    }

    override func draw(_ dirtyRect: NSRect) {
        if horizontal {
            let attributes:[NSAttributedString.Key:Any]=[.font:rowFont,.foregroundColor:NSColor.labelColor]
            let size=combined.size(withAttributes:attributes)
            combined.draw(at:NSPoint(x:bounds.width-size.width,y:floor((bounds.height-size.height)/2)),withAttributes:attributes)
            return
        }

        let font = StatusItemTool.font
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor
        ]

        let upSize = (upSpeed as NSString).size(withAttributes: attrs)
        let downSize = (downSpeed as NSString).size(withAttributes: attrs)

        let upX = bounds.width - upSize.width
        let downX = bounds.width - downSize.width

        (upSpeed as NSString).draw(at: NSPoint(x: upX, y: 1), withAttributes: attrs)
        (downSpeed as NSString).draw(at: NSPoint(x: downX, y: bounds.height / 2 + 1), withAttributes: attrs)
    }
}
