import Foundation
import CoreGraphics
import CoreText
import NiuMaCore

/// Generates a rich, realistic built-in demo screenshot (simulated stock portfolio + WeChat chat snippet)
/// so GitHub users and reviewers can test Zero-Source-Entropy redaction, Decoy Mosaic, Offline Apple Vision OCR,
/// and Cross-Field Relational Risk Warnings in ONE click without exposing real personal screenshots!
enum DemoSampleGenerator {
    static func makeDemoScreenshot() -> CGImage? {
        let width = 1080
        let height = 740
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
            CGColor(colorSpace: colorSpace, components: [r/255, g/255, b/255, a]) ?? CGColor(gray: 0, alpha: a)
        }

        // Light iOS/macOS app surface
        ctx.setFillColor(rgba(244, 246, 250))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // Helper to draw text in top-left coordinate convention (y down)
        func drawText(_ text: String, x: CGFloat, yTop: CGFloat, size: CGFloat, bold: Bool = false, color: CGColor = rgba(24, 29, 38)) {
            let fontName = bold ? "PingFangSC-Semibold" : "PingFangSC-Regular"
            let font = CTFontCreateWithName(fontName as CFString, size, nil)
            let attrs: [CFString: Any] = [
                kCTFontAttributeName: font,
                kCTForegroundColorAttributeName: color
            ]
            guard let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, attrs as CFDictionary) else { return }
            let line = CTLineCreateWithAttributedString(attrStr)
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            _ = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
            ctx.textMatrix = .identity
            ctx.textPosition = CGPoint(x: x, y: CGFloat(height) - yTop - ascent)
            CTLineDraw(line, ctx)
        }

        func fillCard(x: CGFloat, yTop: CGFloat, w: CGFloat, h: CGFloat, radius: CGFloat = 16, fill: CGColor = rgba(255, 255, 255)) {
            let rect = CGRect(x: x, y: CGFloat(height) - yTop - h, width: w, height: h)
            let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 10, color: rgba(15, 23, 42, 0.06))
            ctx.addPath(path)
            ctx.setFillColor(fill)
            ctx.fillPath()
            ctx.restoreGState()
        }

        // Header bar
        fillCard(x: 36, yTop: 28, w: 1008, h: 64, radius: 14, fill: rgba(255, 255, 255))
        drawText("模拟隐私测试样图（非真实数据 · 专供牛马赛克防 AI 破译演示）", x: 60, yTop: 46, size: 20, bold: true, color: rgba(16, 185, 129))
        drawText("账户尾号: 3749", x: 830, yTop: 48, size: 18, bold: false, color: rgba(100, 116, 139))

        // Left Card: Simulated Stock Holdings Table (directly mirrors the GPT-6.3 Astra article case!)
        fillCard(x: 36, yTop: 116, w: 620, h: 360, radius: 18)
        drawText("模拟证券持仓明细", x: 64, yTop: 142, size: 22, bold: true)
        drawText("总资产 ¥48,288.10", x: 430, yTop: 144, size: 19, bold: true, color: rgba(220, 38, 38))

        // Table headers
        let headerY: CGFloat = 192
        drawText("股票名称", x: 64, yTop: headerY, size: 16, color: rgba(100, 116, 139))
        drawText("持仓/股", x: 220, yTop: headerY, size: 16, color: rgba(100, 116, 139))
        drawText("现价", x: 345, yTop: headerY, size: 16, color: rgba(100, 116, 139))
        drawText("市值(元)", x: 445, yTop: headerY, size: 16, color: rgba(100, 116, 139))
        drawText("盈亏", x: 560, yTop: headerY, size: 16, color: rgba(100, 116, 139))

        // Divider
        ctx.setFillColor(rgba(226, 232, 240))
        ctx.fill(CGRect(x: 64, y: CGFloat(height) - 226, width: 564, height: 1))

        // Row 1
        drawText("包钢股份", x: 64, yTop: 248, size: 22, bold: true)
        drawText("600010", x: 64, yTop: 280, size: 14, color: rgba(148, 163, 184))
        drawText("2000", x: 220, yTop: 254, size: 20)
        drawText("1.860", x: 345, yTop: 254, size: 20)
        drawText("3720.00", x: 445, yTop: 254, size: 20)
        drawText("-60.0", x: 560, yTop: 254, size: 20, bold: true, color: rgba(22, 163, 74))

        // Row 2
        ctx.setFillColor(rgba(241, 245, 249))
        ctx.fill(CGRect(x: 64, y: CGFloat(height) - 318, width: 564, height: 1))
        drawText("三花智控", x: 64, yTop: 338, size: 22, bold: true)
        drawText("002050", x: 64, yTop: 370, size: 14, color: rgba(148, 163, 184))
        drawText("1200", x: 220, yTop: 344, size: 20)
        drawText("35.79", x: 345, yTop: 344, size: 20)
        drawText("42948.00", x: 445, yTop: 344, size: 20)
        drawText("+1860", x: 560, yTop: 344, size: 20, bold: true, color: rgba(220, 38, 38))

        // Tip note inside card
        drawText("提示：只打码股票名而漏打现价/市值，离线雷达会立刻触发关联泄露警告！", x: 64, yTop: 432, size: 14, color: rgba(217, 119, 6))

        // Right Card: Simulated Chat + Delivery Info
        fillCard(x: 680, yTop: 116, w: 364, h: 360, radius: 18)
        drawText("内部工作群（模拟聊天）", x: 706, yTop: 142, size: 20, bold: true)

        // Chat bubble 1
        fillCard(x: 706, yTop: 192, w: 312, h: 86, radius: 12, fill: rgba(241, 245, 249))
        drawText("我偷偷跟你们说，我今天出门看到", x: 722, yTop: 208, size: 16)
        drawText("胡汉三在蛐蛐奶龙的二创奶蛙", x: 722, yTop: 238, size: 16)

        // Chat bubble 2 (green WeChat style)
        fillCard(x: 734, yTop: 296, w: 284, h: 58, radius: 12, fill: rgba(149, 236, 105))
        drawText("踏马的你在说什么呢，小机灵鬼", x: 750, yTop: 314, size: 16)

        drawText("联系人邮箱: demo@niuma.invalid", x: 706, yTop: 392, size: 15, color: rgba(71, 85, 105))
        drawText("联系电话: 000-0000-0000", x: 706, yTop: 424, size: 15, color: rgba(71, 85, 105))

        // Bottom Card: Simulated Express / Takeout Address
        fillCard(x: 36, yTop: 500, w: 1008, h: 206, radius: 18)
        drawText("模拟快递/外卖收件单", x: 64, yTop: 526, size: 20, bold: true)
        drawText("收件人：牛马测试    手机：000-0000-0001", x: 64, yTop: 572, size: 19)
        drawText("收货地址：虚构测试市青瓷区牛马大道88号演示大厦404室", x: 64, yTop: 614, size: 19)
        drawText("测试账户尾号：00008888    订单金额：¥289.50（虚构演示样图）", x: 64, yTop: 656, size: 17, color: rgba(100, 116, 139))

        return ctx.makeImage()
    }
}
