import SwiftUI

/// Bespoke Duotone Studio Iconography for 牛马赛克 (NiuMaSaike) — Celadon Studio & Persimmon Seal DNA.
/// Every icon is drawn with unified geometric rules:
///   - 1.65pt rounded stroke caps & joins in Deep Pine / current ink
///   - Coordinated translucent ceramic-glaze fill accents (Persimmon / Jade / Brass)
///   - 100% harmonious with our sculptural Celadon Ox Icon & Mascot (zero generic thin Apple SF Symbol clutter!)
enum NiuMaIconKind {
    case captureCrop      // Precision viewfinder frame with persimmon seal corner
    case decoyMask        // Stylized geometric mosaic pixel glasses (signature Ox Visor!)
    case radarPulse       // Concentric zero-leakage scanning arc with jade center
    case cleanCopySeal    // Layered document with vermilion lacquer privacy stamp
    case exportFlat       // Clean bitmap tray export arrow
    case diceReroll       // Playful tactile rounded cube with 3 pips
    case pasteBoard       // Minimal clipboard with celadon clip
    case folderImage      // Clean photo frame with subtle mountain/sun
    case sparkDemo        // 4-point geometric studio star with micro-spark
    case peekEye          // Geometric aperture eye
    case shieldSPlus      // Minimalist hexagonal seal with checkmark
    case boltShield       // Crisp lightning seal for relational fix
}

struct NiuMaIcon: View {
    let kind: NiuMaIconKind
    var size: CGFloat = 16
    var primary: Color = NiuMaTheme.inkPrimary
    var accent: Color = NiuMaTheme.primaryAccent

    var body: some View {
        Canvas { ctx, canvasSize in
            let s = min(canvasSize.width, canvasSize.height)
            let scale = s / 20.0
            let lw = 1.65 * scale
            let stroke = StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)

            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * scale, y: y * scale)
            }
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> Path {
                let cg = CGRect(x: x * scale, y: y * scale, width: w * scale, height: h * scale)
                return r > 0 ? Path(roundedRect: cg, cornerRadius: r * scale) : Path(cg)
            }

            switch kind {
            case .captureCrop:
                // 4 precision viewfinder brackets + glowing center seal square
                var p = Path()
                // Top-left
                p.move(to: pt(3, 7)); p.addLine(to: pt(3, 4)); p.addQuadCurve(to: pt(4, 3), control: pt(3, 3)); p.addLine(to: pt(7, 3))
                // Top-right
                p.move(to: pt(13, 3)); p.addLine(to: pt(16, 3)); p.addQuadCurve(to: pt(17, 4), control: pt(17, 3)); p.addLine(to: pt(17, 7))
                // Bottom-right
                p.move(to: pt(17, 13)); p.addLine(to: pt(17, 16)); p.addQuadCurve(to: pt(16, 17), control: pt(17, 17)); p.addLine(to: pt(13, 17))
                // Bottom-left
                p.move(to: pt(7, 17)); p.addLine(to: pt(4, 17)); p.addQuadCurve(to: pt(3, 16), control: pt(3, 17)); p.addLine(to: pt(3, 13))
                ctx.stroke(p, with: .color(primary), style: stroke)
                // Signature 2x2 mosaic center seal
                ctx.fill(rect(6.5, 6.5, 3.2, 3.2, r: 0.7), with: .color(accent))
                ctx.fill(rect(10.3, 6.5, 3.2, 3.2, r: 0.7), with: .color(primary.opacity(0.45)))
                ctx.fill(rect(6.5, 10.3, 3.2, 3.2, r: 0.7), with: .color(primary.opacity(0.45)))
                ctx.fill(rect(10.3, 10.3, 3.2, 3.2, r: 0.7), with: .color(accent.opacity(0.75)))

            case .decoyMask:
                // Iconic NiuMaSaike pixel-mosaic visor silhouette (direct DNA from our Ox Mascot!)
                let visor = rect(2, 6, 16, 8, r: 2.5)
                ctx.fill(visor, with: .color(accent.opacity(0.18)))
                ctx.stroke(visor, with: .color(primary), style: stroke)
                // 3 stylized pixel cubes inside visor
                ctx.fill(rect(4.2, 8.2, 2.8, 3.6, r: 0.7), with: .color(accent))
                ctx.fill(rect(8.6, 8.2, 2.8, 3.6, r: 0.7), with: .color(primary))
                ctx.fill(rect(13.0, 8.2, 2.8, 3.6, r: 0.7), with: .color(accent.opacity(0.7)))

            case .radarPulse:
                // Concentric scanning rings + glowing core
                ctx.fill(Path(ellipseIn: CGRect(x: 7.5*scale, y: 7.5*scale, width: 5*scale, height: 5*scale)), with: .color(accent.opacity(0.25)))
                ctx.fill(Path(ellipseIn: CGRect(x: 8.5*scale, y: 8.5*scale, width: 3*scale, height: 3*scale)), with: .color(accent))
                var a1 = Path()
                a1.addArc(center: pt(10, 10), radius: 5.2*scale, startAngle: .degrees(-50), endAngle: .degrees(50), clockwise: false)
                a1.move(to: pt(10 - 5.2*cos(50 * .pi/180), 10 - 5.2*sin(50 * .pi/180)))
                a1.addArc(center: pt(10, 10), radius: 5.2*scale, startAngle: .degrees(130), endAngle: .degrees(230), clockwise: false)
                ctx.stroke(a1, with: .color(primary), style: stroke)
                var a2 = Path()
                a2.addArc(center: pt(10, 10), radius: 8.2*scale, startAngle: .degrees(-42), endAngle: .degrees(42), clockwise: false)
                a2.move(to: pt(10 - 8.2*cos(42 * .pi/180), 10 - 8.2*sin(42 * .pi/180)))
                a2.addArc(center: pt(10, 10), radius: 8.2*scale, startAngle: .degrees(138), endAngle: .degrees(222), clockwise: false)
                ctx.stroke(a2, with: .color(primary.opacity(0.55)), style: stroke)

            case .cleanCopySeal:
                // Back card
                let back = rect(6.5, 2.5, 10.5, 12.5, r: 2.2)
                ctx.stroke(back, with: .color(primary.opacity(0.55)), style: stroke)
                // Front sealed card
                let front = rect(3, 5.5, 10.5, 12, r: 2.2)
                ctx.fill(front, with: .color(accent.opacity(0.18)))
                ctx.stroke(front, with: .color(primary), style: stroke)
                // Tiny mosaic seal bar inside front card
                ctx.fill(rect(5.5, 10.2, 5.5, 2.6, r: 0.7), with: .color(accent))

            case .exportFlat:
                var tray = Path()
                tray.move(to: pt(3.5, 12.5)); tray.addLine(to: pt(3.5, 15.5))
                tray.addQuadCurve(to: pt(5, 17), control: pt(3.5, 17))
                tray.addLine(to: pt(15, 17))
                tray.addQuadCurve(to: pt(16.5, 15.5), control: pt(16.5, 17))
                tray.addLine(to: pt(16.5, 12.5))
                ctx.stroke(tray, with: .color(primary), style: stroke)
                var arrow = Path()
                arrow.move(to: pt(10, 3.5)); arrow.addLine(to: pt(10, 13))
                arrow.move(to: pt(6.5, 9.8)); arrow.addLine(to: pt(10, 13.3)); arrow.addLine(to: pt(13.5, 9.8))
                ctx.stroke(arrow, with: .color(accent), style: stroke)

            case .diceReroll:
                let die = rect(3, 3, 14, 14, r: 3.5)
                ctx.fill(die, with: .color(accent.opacity(0.16)))
                ctx.stroke(die, with: .color(primary), style: stroke)
                for (px, py) in [(6.8, 6.8), (10.0, 10.0), (13.2, 13.2)] {
                    ctx.fill(Path(ellipseIn: CGRect(x: (px - 1.25)*scale, y: (py - 1.25)*scale, width: 2.5*scale, height: 2.5*scale)), with: .color(accent))
                }

            case .pasteBoard:
                let board = rect(4, 4.5, 12, 13, r: 2.4)
                ctx.fill(board, with: .color(accent.opacity(0.12)))
                ctx.stroke(board, with: .color(primary), style: stroke)
                let clip = rect(7.2, 2.5, 5.6, 3.4, r: 1.2)
                ctx.fill(clip, with: .color(accent))
                var bar = Path()
                bar.move(to: pt(7, 10.5)); bar.addLine(to: pt(13, 10.5))
                bar.move(to: pt(7, 13.5)); bar.addLine(to: pt(11, 13.5))
                ctx.stroke(bar, with: .color(primary.opacity(0.7)), style: stroke)

            case .folderImage:
                let frame = rect(2.8, 4.2, 14.4, 11.6, r: 2.5)
                ctx.fill(frame, with: .color(accent.opacity(0.12)))
                ctx.stroke(frame, with: .color(primary), style: stroke)
                ctx.fill(Path(ellipseIn: CGRect(x: 5.5*scale, y: 6.6*scale, width: 2.6*scale, height: 2.6*scale)), with: .color(accent))
                var mtn = Path()
                mtn.move(to: pt(4.5, 14.2)); mtn.addLine(to: pt(9.2, 9.8)); mtn.addLine(to: pt(12.2, 12.6)); mtn.addLine(to: pt(14.0, 11.0)); mtn.addLine(to: pt(15.8, 14.2))
                ctx.stroke(mtn, with: .color(primary), style: stroke)

            case .sparkDemo:
                var star = Path()
                star.move(to: pt(10, 2.2))
                star.addQuadCurve(to: pt(17.8, 10), control: pt(11.4, 8.6))
                star.addQuadCurve(to: pt(10, 17.8), control: pt(11.4, 11.4))
                star.addQuadCurve(to: pt(2.2, 10), control: pt(8.6, 11.4))
                star.addQuadCurve(to: pt(10, 2.2), control: pt(8.6, 8.6))
                star.closeSubpath()
                ctx.fill(star, with: .color(accent))

            case .peekEye:
                var eye = Path()
                eye.move(to: pt(2.2, 10))
                eye.addQuadCurve(to: pt(17.8, 10), control: pt(10, 3.8))
                eye.addQuadCurve(to: pt(2.2, 10), control: pt(10, 16.2))
                ctx.stroke(eye, with: .color(primary), style: stroke)
                ctx.fill(Path(ellipseIn: CGRect(x: 7.4*scale, y: 7.4*scale, width: 5.2*scale, height: 5.2*scale)), with: .color(accent.opacity(0.28)))
                ctx.fill(Path(ellipseIn: CGRect(x: 8.6*scale, y: 8.6*scale, width: 2.8*scale, height: 2.8*scale)), with: .color(primary))

            case .shieldSPlus:
                var shield = Path()
                shield.move(to: pt(10, 2.4))
                shield.addLine(to: pt(16.6, 5.2))
                shield.addLine(to: pt(16.6, 10.6))
                shield.addQuadCurve(to: pt(10, 17.6), control: pt(16.2, 15.2))
                shield.addQuadCurve(to: pt(3.4, 10.6), control: pt(3.8, 15.2))
                shield.addLine(to: pt(3.4, 5.2))
                shield.closeSubpath()
                ctx.fill(shield, with: .color(accent.opacity(0.22)))
                ctx.stroke(shield, with: .color(primary), style: stroke)
                var chk = Path()
                chk.move(to: pt(6.8, 10.2)); chk.addLine(to: pt(9.2, 12.6)); chk.addLine(to: pt(13.5, 7.8))
                ctx.stroke(chk, with: .color(accent), style: stroke)

            case .boltShield:
                var bolt = Path()
                bolt.move(to: pt(11.4, 2.5))
                bolt.addLine(to: pt(5.0, 10.8))
                bolt.addLine(to: pt(9.8, 10.8))
                bolt.addLine(to: pt(8.6, 17.5))
                bolt.addLine(to: pt(15.0, 9.2))
                bolt.addLine(to: pt(10.2, 9.2))
                bolt.closeSubpath()
                ctx.fill(bolt, with: .color(primary))
            }
        }
        .frame(width: size, height: size)
    }
}
