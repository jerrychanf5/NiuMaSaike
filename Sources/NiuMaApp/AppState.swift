import Foundation
import SwiftUI
import AppKit
import CoreGraphics
import UniformTypeIdentifiers
import NiuMaCore

/// Central observable state for 牛马赛克 Studio & Menu Bar app.
@MainActor
final class AppState: ObservableObject {
    // Source & rendered images
    @Published var sourceImage: CGImage?
    @Published var renderedImage: CGImage?
    @Published var sourceFilename: String = "未命名截图"

    // Redaction regions & selection
    @Published var regions: [RedactionRegion] = []
    @Published var selectedRegionID: UUID?

    // Undo / Redo stacks
    private var undoStack: [[RedactionRegion]] = []
    private var redoStack: [[RedactionRegion]] = []

    // Active tool defaults
    @Published var activeStyle: RedactionStyle = .decoyMosaic
    @Published var activeDecoyCategory: DecoyCategory = .auto
    @Published var customDecoyText: String = ""
    @Published var customStampLabel: String = ""
    @Published var sideChannelConfig: SideChannelConfig = SideChannelConfig()

    // Offline Apple Vision OCR Radar
    @Published var detectedBlocks: [DetectedTextBlock] = []
    @Published var relationalWarnings: [RelationalLeakWarning] = []
    @Published var isScanningOCR: Bool = false
    @Published var showOCROverlays: Bool = true

    // Live Security Audit
    @Published var auditReport: SecurityAuditReport?
    @Published var lastRecords: [AppliedRedactionRecord] = []

    // Canvas UX state
    @Published var isPeekingOriginal: Bool = false
    @Published var zoomScale: CGFloat = 1.0
    @Published var showInspector: Bool = true
    @Published var isWelcomeDropTargeted: Bool = false
    @Published var isCanvasDropTargeted: Bool = false
    @Published var dragStartImagePoint: CGPoint?
    @Published var dragCurrentImagePoint: CGPoint?
    var movingRegionID: UUID?
    var movingOriginRect: PixelRect?
    var resizingRegionID: UUID?
    var resizingOriginRect: PixelRect?

    // Session metrics & toast feedback
    @Published var totalProtectedCount: Int = 0
    @Published var toastMessage: String?
    @Published var toastIsError: Bool = false
    private var toastDismissTask: Task<Void, Never>?

    /// Closure wired by `NiuMaSaikeApp` to reliably open & focus the main studio window
    /// even when the app is resident only in the Menu Bar.
    var openMainStudioWindow: (() -> Void)?

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var selectedRegion: RedactionRegion? {
        guard let id = selectedRegionID else { return nil }
        return regions.first { $0.id == id }
    }

    var selectedRecord: AppliedRedactionRecord? {
        guard let id = selectedRegionID else { return nil }
        return lastRecords.first { $0.regionID == id }
    }

    var sensitiveUnredactedBlocks: [DetectedTextBlock] {
        detectedBlocks.filter { block in
            guard block.sensitiveType != nil else { return false }
            return !isBlockCovered(block)
        }
    }

    // MARK: - Image Ingestion

    func loadImage(_ cgImage: CGImage, title: String) {
        self.sourceImage = cgImage
        self.sourceFilename = title
        self.regions = []
        self.selectedRegionID = nil
        self.undoStack = []
        self.redoStack = []
        self.detectedBlocks = []
        self.relationalWarnings = []
        self.zoomScale = 1.0
        self.isPeekingOriginal = false
        recomputeRedaction()
        // Automatically kick off 100% offline Apple Vision scan in background
        runOfflineOCRScan()
    }

    func loadDemoSample() {
        guard let demo = DemoSampleGenerator.makeDemoScreenshot() else {
            showToast("样图生成失败", isError: true)
            return
        }
        loadImage(demo, title: "模拟持仓与聊天样图")
        showToast("样图已就位！离线雷达正在揪出敏感词")
    }

    func captureFromScreen() {
        CaptureOverlayController.shared.startCaptureOverlay(appState: self)
    }

    /// Loads an image (and any already-drawn in-place redactions) from the full-screen capture overlay
    /// directly into the full Studio window, automatically opening & focusing the window.
    func loadCapturedImageInStudio(
        _ cgImage: CGImage,
        regions initialRegions: [RedactionRegion],
        style: RedactionStyle
    ) {
        self.activeStyle = style
        self.sourceImage = cgImage
        self.sourceFilename = "截屏_\(Self.timestampString())"
        self.regions = initialRegions
        self.selectedRegionID = initialRegions.last?.id
        self.undoStack = []
        self.redoStack = []
        self.detectedBlocks = []
        self.relationalWarnings = []
        self.zoomScale = 1.0
        self.isPeekingOriginal = false
        recomputeRedaction()
        runOfflineOCRScan()

        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        openMainStudioWindow?()
        showToast(
            initialRegions.isEmpty
                ? "截屏已导入 · 框选或点离线雷达一键全灭"
                : "已带入 \(initialRegions.count) 处遮罩，可继续精细编辑"
        )
    }

    func importFromClipboard() {
        if let img = ScreenCaptureService.readImageFromClipboard() {
            loadImage(img, title: "剪贴板_\(Self.timestampString())")
            NSApp.unhide(nil)
            NSApp.activate(ignoringOtherApps: true)
            openMainStudioWindow?()
            showToast("已从剪贴板导入图片")
        } else {
            showToast("剪贴板里没有检测到图片", isError: true)
        }
    }

    func openImagePanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .heic, .bmp, .gif, .webP]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "选择需要防 AI 打码的图片"
        if panel.runModal() == .OK, let url = panel.url {
            if let img = ScreenCaptureService.loadImage(from: url) {
                loadImage(img, title: url.deletingPathExtension().lastPathComponent)
                showToast("已打开 \(url.lastPathComponent)")
            } else {
                showToast("无法读取图片文件", isError: true)
            }
        }
    }

    func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    var fileURL: URL?
                    if let data = item as? Data {
                        fileURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        fileURL = url
                    }
                    if let url = fileURL, let img = ScreenCaptureService.loadImage(from: url) {
                        Task { @MainActor in
                            self.loadImage(img, title: url.deletingPathExtension().lastPathComponent)
                            self.showToast("已拖入 \(url.lastPathComponent)")
                        }
                    }
                }
                return true
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    if let data,
                       let src = CGImageSourceCreateWithData(data as CFData, nil),
                       let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                        Task { @MainActor in
                            self.loadImage(cg, title: "拖入图片_\(Self.timestampString())")
                            self.showToast("已拖入图片")
                        }
                    }
                }
                return true
            }
        }
        return false
    }

    // MARK: - Region Editing & Undo/Redo

    private func pushUndoSnapshot() {
        undoStack.append(regions)
        if undoStack.count > 40 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    func addRegion(rect: PixelRect, detectedTag: String? = nil) {
        guard rect.width >= 6, rect.height >= 6 else { return }
        pushUndoSnapshot()
        let newRegion = RedactionRegion(
            rect: rect,
            style: activeStyle,
            decoyCategory: activeDecoyCategory,
            customDecoyText: activeDecoyCategory == .custom ? customDecoyText : nil,
            customStampLabel: customStampLabel.isEmpty ? nil : customStampLabel,
            renderSeed: CSPRNG.randomUInt64(),
            detectedTag: detectedTag
        )
        regions.append(newRegion)
        selectedRegionID = newRegion.id
        recomputeRedaction()
    }

    func updateRegionRect(id: UUID, newRect: PixelRect, recordUndo: Bool = false) {
        guard let idx = regions.firstIndex(where: { $0.id == id }) else { return }
        if recordUndo { pushUndoSnapshot() }
        regions[idx].rect = newRect
        recomputeRedaction()
    }

    func applyStyleToSelectedOrDefault(_ style: RedactionStyle) {
        activeStyle = style
        if let id = selectedRegionID, let idx = regions.firstIndex(where: { $0.id == id }) {
            pushUndoSnapshot()
            regions[idx].style = style
            recomputeRedaction()
        }
    }

    func applyStyleToAll(_ style: RedactionStyle) {
        activeStyle = style
        guard !regions.isEmpty else { return }
        pushUndoSnapshot()
        for i in regions.indices {
            regions[i].style = style
        }
        recomputeRedaction()
        showToast("已将全部 \(regions.count) 处遮罩切换为「\(style.displayName)」")
    }

    func rerollSelectedDecoy() {
        if let id = selectedRegionID, let idx = regions.firstIndex(where: { $0.id == id }) {
            pushUndoSnapshot()
            regions[idx].renderSeed = CSPRNG.randomUInt64()
            regions[idx].decoyCategory = activeDecoyCategory
            regions[idx].customDecoyText = activeDecoyCategory == .custom ? customDecoyText : nil
            recomputeRedaction()
        } else if !regions.isEmpty {
            pushUndoSnapshot()
            for i in regions.indices {
                regions[i].renderSeed = CSPRNG.randomUInt64()
                regions[i].decoyCategory = activeDecoyCategory
                regions[i].customDecoyText = activeDecoyCategory == .custom ? customDecoyText : nil
            }
            recomputeRedaction()
        }
    }

    func updateCustomDecoy(_ text: String) {
        customDecoyText = text
        activeDecoyCategory = .custom
        if let id = selectedRegionID, let idx = regions.firstIndex(where: { $0.id == id }) {
            regions[idx].decoyCategory = .custom
            regions[idx].customDecoyText = text
            recomputeRedaction()
        }
    }

    func deleteSelectedRegion() {
        guard let id = selectedRegionID else { return }
        pushUndoSnapshot()
        regions.removeAll { $0.id == id }
        selectedRegionID = regions.last?.id
        recomputeRedaction()
    }

    func clearAllRegions() {
        guard !regions.isEmpty else { return }
        pushUndoSnapshot()
        regions.removeAll()
        selectedRegionID = nil
        recomputeRedaction()
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(regions)
        regions = prev
        selectedRegionID = regions.last?.id
        recomputeRedaction()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(regions)
        regions = next
        selectedRegionID = regions.last?.id
        recomputeRedaction()
    }

    // MARK: - Offline Apple Vision Radar

    func runOfflineOCRScan() {
        guard let img = sourceImage else { return }
        isScanningOCR = true
        Task {
            do {
                let blocks = try await VisionSensitiveRadar.scanImage(img)
                await MainActor.run {
                    self.detectedBlocks = blocks
                    self.isScanningOCR = false
                    self.refreshRelationalWarnings()
                }
            } catch {
                await MainActor.run {
                    self.isScanningOCR = false
                    self.showToast("离线 OCR 扫描遇到问题", isError: true)
                }
            }
        }
    }

    func redactDetectedBlock(_ block: DetectedTextBlock) {
        addRegion(rect: block.rect, detectedTag: block.sensitiveType?.rawValue ?? "文本")
    }

    func redactAllSensitiveBlocks() {
        let targets = sensitiveUnredactedBlocks
        guard !targets.isEmpty else {
            showToast("所有检测到的敏感项都已打码")
            return
        }
        pushUndoSnapshot()
        for block in targets {
            regions.append(
                RedactionRegion(
                    rect: block.rect,
                    style: activeStyle,
                    decoyCategory: activeDecoyCategory,
                    customDecoyText: activeDecoyCategory == .custom ? customDecoyText : nil,
                    renderSeed: CSPRNG.randomUInt64(),
                    detectedTag: block.sensitiveType?.rawValue
                )
            )
        }
        selectedRegionID = regions.last?.id
        recomputeRedaction()
        showToast("已一键灭掉 \(targets.count) 处敏感词，0 bit 残留")
    }

    func redactAllRelationalWarnings() {
        let targets = relationalWarnings
        guard !targets.isEmpty else { return }
        pushUndoSnapshot()
        for warn in targets {
            regions.append(
                RedactionRegion(
                    rect: warn.block.rect,
                    style: activeStyle,
                    decoyCategory: activeDecoyCategory,
                    customDecoyText: activeDecoyCategory == .custom ? customDecoyText : nil,
                    renderSeed: CSPRNG.randomUInt64(),
                    detectedTag: "关联数值"
                )
            )
        }
        selectedRegionID = regions.last?.id
        recomputeRedaction()
        showToast("漏网数值已全部堵上，AI 没辙了")
    }

    func isBlockCovered(_ block: DetectedTextBlock) -> Bool {
        regions.contains { r in
            let inter = block.rect.cgRect.intersection(r.rect.cgRect)
            guard !inter.isNull, block.rect.area > 0 else { return false }
            return Double(inter.width * inter.height) / block.rect.area > 0.35
        }
    }

    // MARK: - Core Rendering & Live Security Audit

    func recomputeRedaction() {
        guard let src = sourceImage else {
            renderedImage = nil
            auditReport = nil
            lastRecords = []
            relationalWarnings = []
            return
        }

        guard let result = ZeroEntropyRenderer.applyRedactions(
            to: src,
            regions: regions,
            config: sideChannelConfig
        ) else {
            renderedImage = src
            return
        }

        renderedImage = result.image
        lastRecords = result.records
        relationalWarnings = VisionSensitiveRadar.detectRelationalLeaks(
            detectedBlocks: detectedBlocks,
            redactionRegions: regions
        )
        auditReport = SecurityAuditor.audit(
            result: result,
            config: sideChannelConfig,
            relationalWarnings: relationalWarnings
        )
    }

    private func refreshRelationalWarnings() {
        guard let src = sourceImage else { return }
        relationalWarnings = VisionSensitiveRadar.detectRelationalLeaks(
            detectedBlocks: detectedBlocks,
            redactionRegions: regions
        )
        if let result = ZeroEntropyRenderer.applyRedactions(to: src, regions: regions, config: sideChannelConfig) {
            auditReport = SecurityAuditor.audit(
                result: result,
                config: sideChannelConfig,
                relationalWarnings: relationalWarnings
            )
        }
    }

    // MARK: - Clean Metadata-Free Export & Clipboard Copy

    func copyCleanImageToClipboard() {
        guard let img = renderedImage,
              let cleanPNG = CleanImageExporter.encodeCleanData(from: img, format: .png) else {
            showToast("当前没有可复制的图片", isError: true)
            return
        }
        ScreenCaptureService.writeCleanPNGToClipboard(cleanPNG)
        totalProtectedCount += 1
        showToast("已复制防窥图！EXIF 全扒光，放心发朋友圈")
    }

    func exportCleanImagePanel() {
        guard let img = renderedImage else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png, .jpeg]
        panel.nameFieldStringValue = "\(sourceFilename)_牛马安全打码.png"
        panel.title = "导出零源熵纯净图片（自动剥离全部元数据）"
        if panel.runModal() == .OK, let url = panel.url {
            let ext = url.pathExtension.lowercased()
            let format: CleanExportFormat = (ext == "jpg" || ext == "jpeg") ? .jpeg : .png
            do {
                try CleanImageExporter.writeCleanFile(image: img, to: url, format: format)
                totalProtectedCount += 1
                showToast("已纯净导出至 \(url.lastPathComponent)")
            } catch {
                showToast("导出失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    // MARK: - Toast Helper

    func showToast(_ message: String, isError: Bool = false) {
        toastDismissTask?.cancel()
        toastMessage = message
        toastIsError = isError
        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(3.0))
            if !Task.isCancelled {
                withAnimation(.easeOut(duration: 0.25)) {
                    self.toastMessage = nil
                }
            }
        }
    }

    private static func timestampString() -> String {
        let f = DateFormatter()
        f.dateFormat = "HHmmss"
        return f.string(from: Date())
    }
}
