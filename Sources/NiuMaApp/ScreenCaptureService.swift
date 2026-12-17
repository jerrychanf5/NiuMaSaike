import Foundation
import AppKit
import CoreGraphics
import ScreenCaptureKit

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
            if let scDisplay = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first {
                let filter = SCContentFilter(display: scDisplay, excludingWindows: [])
                let config = SCStreamConfiguration()
                config.width = Int(round(screenFrame.width * scaleFactor))
                config.height = Int(round(screenFrame.height * scaleFactor))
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
            }
        } catch {
            // Permission not granted yet or stale ad-hoc signature -> return nil so controller handles gracefully
            return nil
        }

        return nil
    }

    /// Native macOS interactive crosshair region capture (`screencapture -i -x`).
    /// Works seamlessly even BEFORE the user grants Screen Recording permission!
    static func captureInteractiveRegion() async -> CGImage? {
        let tmpDir = FileManager.default.temporaryDirectory
        let tmpFile = tmpDir.appendingPathComponent("niumasaike-cap-\(UUID().uuidString).png")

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

                defer {
                    try? FileManager.default.removeItem(at: tmpFile)
                }

                guard proc.terminationStatus == 0,
                      FileManager.default.fileExists(atPath: tmpFile.path),
                      let src = CGImageSourceCreateWithURL(tmpFile as CFURL, nil),
                      let cgImage = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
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
        if let pngData = pb.data(forType: .png),
           let src = CGImageSourceCreateWithData(pngData as CFData, nil),
           let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            return cg
        }
        if let tiffData = pb.data(forType: .tiff),
           let src = CGImageSourceCreateWithData(tiffData as CFData, nil),
           let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            return cg
        }
        if let img = NSImage(pasteboard: pb) {
            var rect = CGRect(origin: .zero, size: img.size)
            return img.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        }
        return nil
    }

    /// Writes clean metadata-free PNG bytes directly to the system clipboard so pasting into WeChat/Feishu/Slack
    /// carries ZERO metadata and ZERO residual pixels.
    static func writeCleanPNGToClipboard(_ pngData: Data) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(pngData, forType: .png)
    }

    /// Loads a CGImage from any local image file URL.
    nonisolated static func loadImage(from url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }
}
