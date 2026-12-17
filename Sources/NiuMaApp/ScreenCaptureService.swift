import Foundation
import AppKit
import CoreGraphics

/// Handles interactive screen capture (`screencapture -i -x`), clipboard image reading/writing, and file loading.
@MainActor
enum ScreenCaptureService {

    /// Launches native macOS crosshair interactive screen capture (like WeChat/CleanShot X),
    /// reads the captured PNG cleanly, deletes the temporary file immediately, and returns a CGImage.
    static func captureInteractiveRegion() async -> CGImage? {
        let tmpDir = FileManager.default.temporaryDirectory
        let tmpFile = tmpDir.appendingPathComponent("niumasaike-cap-\(UUID().uuidString).png")

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                // -i interactive selection, -x mute shutter sound, -r do not add drop shadow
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
        // Try raw PNG/TIFF data first for exact Retina resolution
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
