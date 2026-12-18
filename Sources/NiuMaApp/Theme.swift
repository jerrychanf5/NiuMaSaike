import SwiftUI
import AppKit
import NiuMaCore

/// Signature Design System: "Celadon Studio & Persimmon Seal" (青瓷工坊 · 柿漆印)
/// Inspired by Song celadon glaze (影青), Kyoto print-studio cutting mats, and Braun/Teenage Engineering hardware.
/// Strict 65 / 22 / 8 / 4 / 1 chromatic hierarchy — zero black cartoon strokes, zero Tailwind rainbow soup.
enum NiuMaTheme {
    // Level 0: Committed Atmospheric Mineral Celadon Stage & Cutting Mat
    static let canvasStage      = Color(red: 0.863, green: 0.914, blue: 0.886) // #DCE9E2 Committed Song celadon stage
    static let stageHalo        = Color(red: 0.945, green: 0.973, blue: 0.957) // #F1F8F4 Soft spotlight behind 3D ox
    static let canvasWorkspace  = Color(red: 0.812, green: 0.878, blue: 0.847) // #CFE0D8 Unmistakable cutting-mat celadon
    static let canvasGridDot    = Color(red: 0.659, green: 0.749, blue: 0.710) // #A8BFB5 Drafting micro-dots

    // Level 1–3: Glazed Porcelain & Celadon-Mist Surfaces (clear 3-step luminance separation!)
    static let inspectorSurface = Color(red: 0.925, green: 0.953, blue: 0.937) // #ECF3EF Soft celadon-porcelain chrome
    static let elevatedSurface  = Color(red: 0.976, green: 0.988, blue: 0.980) // #F9FCFA Glazed porcelain cards & dock
    static let porcelainBottom  = Color(red: 0.933, green: 0.957, blue: 0.945) // #EEF4F1 Satin porcelain keycap base
    static let recessedSurface  = Color(red: 0.875, green: 0.925, blue: 0.898) // #DFECE5 Quiet celadon wells & pills
    static let hoverSurface     = Color(red: 0.831, green: 0.890, blue: 0.859) // #D4E3DB Hover state

    // Deep Lacquered Pine Ink & Mineral Hairlines
    static let inkPrimary       = Color(red: 0.086, green: 0.141, blue: 0.125) // #162420 (15.1:1 contrast)
    static let inkSecondary     = Color(red: 0.271, green: 0.361, blue: 0.333) // #455C55 (6.5:1 contrast)
    static let inkMuted         = Color(red: 0.439, green: 0.525, blue: 0.498) // #70867F
    static let borderHairline   = Color(red: 0.796, green: 0.847, blue: 0.824) // #CBD8D2 0.75pt hairline
    static let porcelainBevel   = Color(red: 0.706, green: 0.776, blue: 0.745) // #B4C6BE Self-colored underside
    static let shadowTint       = Color(red: 0.071, green: 0.149, blue: 0.125) // #122620 Pine-tinted shadow

    // Signature Hero Accent (Strictly ONE per viewport): Vermilion-Persimmon Seal (柿漆红)
    static let primaryAccent     = Color(red: 0.847, green: 0.278, blue: 0.133) // #D84722
    static let primaryAccentTop  = Color(red: 0.902, green: 0.349, blue: 0.200) // #E65933
    static let primaryAccentDeep = Color(red: 0.659, green: 0.192, blue: 0.078) // #A83114
    static let primaryAccentWash = Color(red: 0.988, green: 0.925, blue: 0.902) // #FCECE6

    // Anodized Pine-Obsidian Hardware (Echoes AppIcon titanium shell — replaces Tailwind purple!)
    static let hardwareDark      = Color(red: 0.110, green: 0.176, blue: 0.157) // #1C2D28
    static let hardwareDarkTop   = Color(red: 0.157, green: 0.243, blue: 0.220) // #283E38
    static let hardwareDarkDeep  = Color(red: 0.059, green: 0.102, blue: 0.090) // #0F1A17

    // Amber-Brass Glaze (Decoy Mosaic quotes & Relational leak alerts)
    static let alertSemantic     = Color(red: 0.780, green: 0.514, blue: 0.071) // #C78312
    static let alertButtonFill   = Color(red: 0.941, green: 0.718, blue: 0.231) // #F0B73B
    static let alertButtonTop    = Color(red: 0.969, green: 0.776, blue: 0.329) // #F7C654
    static let alertButtonDeep   = Color(red: 0.776, green: 0.557, blue: 0.094) // #C68E18
    static let alertButtonInk    = Color(red: 0.165, green: 0.106, blue: 0.008) // #2A1B02
    static let alertInk          = Color(red: 0.459, green: 0.290, blue: 0.016) // #754A04
    static let alertWash         = Color(red: 0.980, green: 0.945, blue: 0.859) // #FAF1DB
    static let alertBorder       = Color(red: 0.910, green: 0.808, blue: 0.588) // #E8CE96

    // Mineral Celadon-Jade (0.00 bit verification + global macOS .tint)
    static let safeSemantic      = Color(red: 0.086, green: 0.525, blue: 0.396) // #168665
    static let safeInk           = Color(red: 0.055, green: 0.357, blue: 0.267) // #0E5B44
    static let safeGlow          = Color(red: 0.302, green: 0.831, blue: 0.651) // #4DD4A6
    static let safeWash          = Color(red: 0.882, green: 0.949, blue: 0.922) // #E1F2EB
    static let safeBorder        = Color(red: 0.698, green: 0.859, blue: 0.788) // #B2DBC9

    // Glacier-Mineral Teal (Surgical canvas OCR overlays — echoes mascot's floating blue-glass cubes)
    static let radarOverlay      = Color(red: 0.165, green: 0.482, blue: 0.549) // #2A7B8C

    // Cinnabar Danger (Strictly tiny delete badge / peek banner)
    static let dangerSemantic    = Color(red: 0.788, green: 0.208, blue: 0.231) // #C9353B
}

/// Sculpted Ceramic & Anodized Keycap Button Style.
/// Replaces cartoon black borders with satin micro-gradients, luminous top specular rims,
/// self-colored tactile underside bevels, and dual-layer pine-tinted studio shadows.
struct SculptedKeycapStyle: ButtonStyle {
    enum Variant {
        case persimmon  // Hero primary CTA (strictly 1 per view)
        case porcelain  // Elevated glazed ceramic action
        case obsidian   // Anodized dark pine hardware (OCR Radar CTA)
        case brass      // Warm amber-brass (Relational leak fix CTA)
    }

    var variant: Variant
    var cornerRadius: CGFloat = 11
    var verticalPadding: CGFloat = 9
    var horizontalPadding: CGFloat = 15

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let spec = palette(for: variant)

        configuration.label
            .foregroundColor(spec.foreground)
            .padding(.vertical, verticalPadding)
            .padding(.horizontal, horizontalPadding)
            .background(
                ZStack {
                    // Self-colored underside tactile bevel
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(spec.bevel)
                        .offset(y: pressed ? 0.5 : 1.75)

                    // Main satin micro-gradient body
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [pressed ? spec.bottom : spec.top, spec.bottom],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    // Luminous inner top specular rim (glazed porcelain / anodized aluminum finish)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(spec.specularOpacity), Color.clear],
                                startPoint: .top,
                                endPoint: UnitPoint(x: 0.5, y: 0.58)
                            ),
                            lineWidth: 1.0
                        )

                    // Delicate self-harmonized hairline outer contour
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(spec.hairline, lineWidth: 0.75)
                }
            )
            .shadow(
                color: spec.shadow.opacity(pressed ? 0.08 : spec.contactOpacity),
                radius: pressed ? 1 : 2,
                x: 0,
                y: pressed ? 0.5 : 1.5
            )
            .shadow(
                color: spec.shadow.opacity(pressed ? 0.04 : spec.ambientOpacity),
                radius: pressed ? 4 : 11,
                x: 0,
                y: pressed ? 2 : 5
            )
            .offset(y: pressed ? 1.25 : 0)
            .animation(.spring(response: 0.16, dampingFraction: 0.78), value: pressed)
    }

    private struct Spec {
        let top: Color
        let bottom: Color
        let bevel: Color
        let hairline: Color
        let foreground: Color
        let shadow: Color
        let specularOpacity: Double
        let contactOpacity: Double
        let ambientOpacity: Double
    }

    private func palette(for v: Variant) -> Spec {
        switch v {
        case .persimmon:
            return Spec(
                top: NiuMaTheme.primaryAccentTop,
                bottom: NiuMaTheme.primaryAccent,
                bevel: NiuMaTheme.primaryAccentDeep,
                hairline: NiuMaTheme.primaryAccentDeep.opacity(0.45),
                foreground: NiuMaTheme.elevatedSurface,
                shadow: NiuMaTheme.primaryAccent,
                specularOpacity: 0.34,
                contactOpacity: 0.24,
                ambientOpacity: 0.16
            )
        case .porcelain:
            return Spec(
                top: NiuMaTheme.elevatedSurface,
                bottom: NiuMaTheme.porcelainBottom,
                bevel: NiuMaTheme.porcelainBevel,
                hairline: NiuMaTheme.borderHairline,
                foreground: NiuMaTheme.inkPrimary,
                shadow: NiuMaTheme.shadowTint,
                specularOpacity: 0.92,
                contactOpacity: 0.09,
                ambientOpacity: 0.06
            )
        case .obsidian:
            return Spec(
                top: NiuMaTheme.hardwareDarkTop,
                bottom: NiuMaTheme.hardwareDark,
                bevel: NiuMaTheme.hardwareDarkDeep,
                hairline: NiuMaTheme.hardwareDarkDeep.opacity(0.6),
                foreground: NiuMaTheme.elevatedSurface,
                shadow: NiuMaTheme.shadowTint,
                specularOpacity: 0.22,
                contactOpacity: 0.18,
                ambientOpacity: 0.12
            )
        case .brass:
            return Spec(
                top: NiuMaTheme.alertButtonTop,
                bottom: NiuMaTheme.alertButtonFill,
                bevel: NiuMaTheme.alertButtonDeep,
                hairline: NiuMaTheme.alertButtonDeep.opacity(0.4),
                foreground: NiuMaTheme.alertButtonInk,
                shadow: NiuMaTheme.alertSemantic,
                specularOpacity: 0.45,
                contactOpacity: 0.20,
                ambientOpacity: 0.12
            )
        }
    }
}

/// Quiet, recessed celadon-mist pill button for secondary & toolbar utility actions.
struct QuietCeladonButtonStyle: ButtonStyle {
    var isActive: Bool = false
    var activeFill: Color = NiuMaTheme.recessedSurface
    var activeForeground: Color = NiuMaTheme.inkPrimary
    var verticalPadding: CGFloat = 6.5
    var horizontalPadding: CGFloat = 11

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .foregroundColor(isActive ? activeForeground : NiuMaTheme.inkSecondary)
            .padding(.vertical, verticalPadding)
            .padding(.horizontal, horizontalPadding)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        pressed
                            ? NiuMaTheme.hoverSurface
                            : (isActive ? activeFill : NiuMaTheme.recessedSurface.opacity(0.78))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        isActive ? NiuMaTheme.inkPrimary.opacity(0.20) : NiuMaTheme.borderHairline.opacity(0.7),
                        lineWidth: 0.75
                    )
            )
            .scaleEffect(pressed ? 0.975 : 1.0)
            .animation(.easeOut(duration: 0.14), value: pressed)
    }
}

/// Miniature live visual swatch retinted in exact Celadon Studio & Persimmon Seal pigments.
struct StyleMiniSwatch: View {
    let style: RedactionStyle

    var body: some View {
        ZStack {
            switch style {
            case .decoyMosaic:
                VStack(spacing: 1) {
                    HStack(spacing: 1) {
                        NiuMaTheme.canvasWorkspace
                        Color(red: 0.48, green: 0.57, blue: 0.54)
                        NiuMaTheme.alertButtonFill
                        NiuMaTheme.inkSecondary
                    }
                    HStack(spacing: 1) {
                        Color(red: 0.36, green: 0.45, blue: 0.42)
                        NiuMaTheme.primaryAccent
                        NiuMaTheme.borderHairline
                        NiuMaTheme.hardwareDark
                    }
                    HStack(spacing: 1) {
                        NiuMaTheme.recessedSurface
                        Color(red: 0.40, green: 0.50, blue: 0.47)
                        NiuMaTheme.safeSemantic
                        Color(red: 0.62, green: 0.71, blue: 0.67)
                    }
                }
            case .zeroEntropyMosaic:
                VStack(spacing: 1) {
                    HStack(spacing: 1) {
                        NiuMaTheme.canvasStage
                        Color(red: 0.56, green: 0.65, blue: 0.62)
                        NiuMaTheme.borderHairline
                        NiuMaTheme.inkSecondary
                    }
                    HStack(spacing: 1) {
                        Color(red: 0.48, green: 0.57, blue: 0.54)
                        NiuMaTheme.hardwareDark
                        Color(red: 0.40, green: 0.50, blue: 0.47)
                        NiuMaTheme.canvasWorkspace
                    }
                    HStack(spacing: 1) {
                        NiuMaTheme.recessedSurface
                        Color(red: 0.58, green: 0.67, blue: 0.63)
                        NiuMaTheme.canvasStage
                        Color(red: 0.46, green: 0.56, blue: 0.52)
                    }
                }
            case .cleanMatte:
                NiuMaTheme.hardwareDark
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
                            .padding(2)
                    )
            case .niumaStamp:
                ZStack {
                    NiuMaTheme.hardwareDark
                    HStack(spacing: 0) {
                        NiuMaTheme.primaryAccent.frame(width: 3.5)
                        Spacer()
                    }
                    Text("防窥")
                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        .foregroundColor(NiuMaTheme.elevatedSurface)
                        .padding(.leading, 3)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(NiuMaTheme.alertButtonFill, lineWidth: 1.2)
                )
            }
        }
        .frame(width: 34, height: 22)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(NiuMaTheme.inkPrimary.opacity(0.14), lineWidth: 0.75)
        )
    }
}

/// Loads bundled artwork from the app bundle (`Contents/Resources`) or local `assets/` folder during SwiftPM dev runs.
enum AssetLoader {
    nonisolated(unsafe) private static let cache = NSCache<NSString, NSImage>()

    static func loadNSImage(named baseName: String) -> NSImage? {
        if let cached = cache.object(forKey: baseName as NSString) {
            return cached
        }
        if let resURL = Bundle.main.url(forResource: baseName, withExtension: "png"),
           let img = NSImage(contentsOf: resURL) {
            cache.setObject(img, forKey: baseName as NSString)
            return img
        }
        var candidates = [Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("assets/\(baseName).png")]
#if DEBUG
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        candidates.insert(cwd.appendingPathComponent("assets/\(baseName).png"), at: 0)
#endif
        for url in candidates {
            if FileManager.default.fileExists(atPath: url.path),
               let img = NSImage(contentsOf: url) {
                cache.setObject(img, forKey: baseName as NSString)
                return img
            }
        }
        return nil
    }
}
