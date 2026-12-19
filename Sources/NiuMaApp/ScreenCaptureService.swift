import Foundation
import AppKit
import CoreGraphics
import ScreenCaptureKit
import NiuMaCore
import Darwin

/// Captured full-screen frame bound to the exact macOS display under the user's cursor.
struct FullScreenCaptureResult: @unchecked Sendable {
    let image: CGImage
    let screenFrame: CGRect
    let backingScaleFactor: CGFloat
    let displayID: CGDirectDisplayID
}

/// Handles native macOS 14+ ScreenCaptureKit full-screen instant capture for the in-place overlay,
/// privileged interactive region capture fallback (`screencapture -i -x`), clipboard I/O, and file loading.
@MainActor
enum ScreenCaptureService {

    /// Checks whether the app currently holds macOS Screen Recording permission without prompting.
    static var hasScreenRecordingPermission: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Prompts macOS to register the app in System Settings → Privacy & Security → Screen Recording.
    @discardableResult
    static func requestScreenRecordingPermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    /// Captures the full display currently containing the mouse cursor at exact Retina resolution
    /// using native Apple `ScreenCaptureKit` (`SCScreenshotManager`) in ~35ms with zero temp files.
    /// Calls ScreenCaptureKit directly (without gating on stale `CGPreflightScreenCaptureAccess()` cache)
    /// so freshly granted permissions work reliably.
    static func captureActiveDisplayFullScreen() async -> FullScreenCaptureResult? {
        let mouseLoc = NSEvent.mouseLocation
        let screens = NSScreen.screens
        let targetScreen = screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) })
            ?? NSScreen.main
            ?? screens.first

        guard let screen = targetScreen else { return nil }

        let displayID: CGDirectDisplayID = {
            if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                return CGDirectDisplayID(num.uint32Value)
            }
            return CGMainDisplayID()
        }()

        let screenFrame = screen.frame
        let scaleFactor = screen.backingScaleFactor

        // Primary path: Apple ScreenCaptureKit (macOS 14+, checks live TCC state directly)
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }) else { return nil }
                let filter = SCContentFilter(display: scDisplay, excludingWindows: [])
                let config = SCStreamConfiguration()
                config.width = max(1, Int(round(screenFrame.width * scaleFactor)))
                config.height = max(1, Int(round(screenFrame.height * scaleFactor)))
                config.scalesToFit = false
                config.showsCursor = false

                let cgImage = try await SCScreenshotManager.captureImage(
                    contentFilter: filter,
                    configuration: config
                )
                return FullScreenCaptureResult(
                    image: cgImage,
                    screenFrame: screenFrame,
                    backingScaleFactor: scaleFactor,
                    displayID: displayID
                )
        } catch {
            // Permission not granted yet or stale ad-hoc signature -> return nil so controller handles gracefully
            return nil
        }

    }

    /// Native macOS interactive crosshair region capture (`screencapture -i -x`).
    /// Works seamlessly even BEFORE the user grants Screen Recording permission!
    static func captureInteractiveRegion() async -> CGImage? {
        let base = NSTemporaryDirectory()
        var template = Array((base + "/niumasaike-cap-XXXXXX").utf8) + [0]
        guard let dirPtr = template.withUnsafeMutableBufferPointer({ mkdtemp($0.baseAddress) }), let dirPath = String(validatingCString: dirPtr) else { return nil }
        let privateDir = URL(fileURLWithPath: dirPath, isDirectory: true)
        let tmpFile = privateDir.appendingPathComponent("capture.png")

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                proc.arguments = ["-i", "-x", tmpFile.path]

                do {
                    try proc.run()
                    proc.waitUntilExit()
                } catch {
                    continuation.resume(returning: nil)
                    return
                }

                defer { try? FileManager.default.removeItem(at: privateDir) }

                guard proc.terminationStatus == 0,
                      FileManager.default.fileExists(atPath: tmpFile.path),
                      let cgImage = try? SafeImageLoader.loadNormalizedCGImage(from: tmpFile, rejectSymlinks: true) else {
                    continuation.resume(returning: nil)
                    return
                }

                continuation.resume(returning: cgImage)
            }
        }
    }

    /// Reads an image from the macOS system clipboard (`NSPasteboard.general`).
    static func readImageFromClipboard() -> CGImage? {
        let pb = NSPasteboard.general
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "webp", "tiff", "tif", "bmp", "gif"]
            for url in urls where imageExtensions.contains(url.pathExtension.lowercased()) && FileManager.default.fileExists(atPath: url.path) {
                if let cg = try? SafeImageLoader.loadNormalizedCGImage(from: url, rejectSymlinks: true) {
                    return cg
                }
            }
        }
        if let pngData = pb.data(forType: .png), pngData.count <= 100_000_000,
           let cg = try? SafeImageLoader.loadNormalizedCGImage(from: pngData) {
            return cg
        }
        if let tiffData = pb.data(forType: .tiff), tiffData.count <= 100_000_000,
           let cg = try? SafeImageLoader.loadNormalizedCGImage(from: tiffData) {
            return cg
        }
        if let img = NSImage(pasteboard: pb) {
            guard img.size.width * img.size.height <= 64_000_000 else { return nil }
            var rect = CGRect(origin: .zero, size: img.size)
            guard let cg = img.cgImage(forProposedRect: &rect, context: nil, hints: nil), RGBAImageBuffer(cgImage: cg) != nil else { return nil }
            return cg
        }
        return nil
    }

    /// Writes clean metadata-free PNG bytes directly to the system clipboard so pasting into WeChat/Feishu/Slack
    /// carries ZERO metadata and ZERO residual pixels.
    static func writeCleanPNGToClipboard(_ pngData: Data) {
        var cleanData = pngData
        if !CleanImageExporter.verifyCleanImageData(pngData, format: .png),
           let cg = try? SafeImageLoader.loadNormalizedCGImage(from: pngData),
           let encoded = CleanImageExporter.encodeCleanData(from: cg, format: .png, stripMetadata: true) {
            cleanData = encoded
        } else if !CleanImageExporter.verifyCleanImageData(pngData, format: .png) {
            return
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(cleanData, forType: .png)
    }

    /// Loads a CGImage from any local image file URL.
    nonisolated static func loadImage(from url: URL) -> CGImage? {
        try? SafeImageLoader.loadNormalizedCGImage(from: url, rejectSymlinks: true)
    }
}
