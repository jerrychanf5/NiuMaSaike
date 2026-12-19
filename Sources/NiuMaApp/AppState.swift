import Foundation
import SwiftUI
import AppKit
import CoreGraphics
import UniformTypeIdentifiers
import NiuMaCore

/// Central observable state for 牛马赛克 Studio & Menu Bar app.
@MainActor
final class AppState: ObservableObject {
    @Published private(set) var documentSessionID = UUID()
    @Published var hasUnsavedChanges: Bool = false
    @Published var isBatchRedacting: Bool = false
    @Published var isRenderingRedaction: Bool = false
    @Published var lastVerifiedExportClean: Bool? = nil
    private var ocrTask: Task<Void, Never>?
    private var renderTask: Task<Void, Never>?
    private var customDecoyDebounceTask: Task<Void, Never>?
    private var pendingAutoRedactOnOCRComplete: Bool = false
    private var renderGeneration: UInt64 = 0
    private var interactiveTransformSnapshot: [RedactionRegion]?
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
    @Published var totalProtectedCount: Int = 0 {
        didSet {
            UserDefaults.standard.set(totalProtectedCount, forKey: Self.protectedCountKey)
        }
    }
    @Published var hasScreenRecordingPermission: Bool = ScreenCaptureService.hasScreenRecordingPermission
    @Published var toastMessage: String?
    @Published var toastIsError: Bool = false
    private var toastDismissTask: Task<Void, Never>?
    private static let protectedCountKey = "com.niumasaike.totalProtectedCount"
    nonisolated(unsafe) private var appActiveObserver: NSObjectProtocol?

    /// Closure wired by `NiuMaSaikeApp` to reliably open & focus the main studio window
    /// even when the app is resident only in the Menu Bar.
    var openMainStudioWindow: (() -> Void)?

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    deinit {
        if let observer = appActiveObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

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
        ocrTask?.cancel(); renderTask?.cancel(); documentSessionID = UUID()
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
        self.hasUnsavedChanges = false; self.lastVerifiedExportClean = nil
        pendingAutoRedactOnOCRComplete = false
        recomputeRedaction()
        // Automatically kick off 100% offline Apple Vision scan in background
        runOfflineOCRScan()
    }

    func loadDemoSample() {
        guard let demo = DemoSampleGenerator.makeDemoScreenshot() else {
            showToast("样图生成失败", isError: true)
            return
        }
        ocrTask?.cancel(); renderTask?.cancel(); documentSessionID = UUID(); sourceImage = demo; sourceFilename = "模拟持仓与聊天样图"; regions = []; selectedRegionID = nil; undoStack = []; redoStack = []; detectedBlocks = []; relationalWarnings = []; hasUnsavedChanges = false; pendingAutoRedactOnOCRComplete = false; recomputeRedaction(); runOfflineOCRScan(autoPopulateDemoShowcase: true)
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
        ocrTask?.cancel(); renderTask?.cancel(); documentSessionID = UUID()
        self.activeStyle = style
        self.sourceImage = cgImage
        self.sourceFilename = "截屏_\(Self.timestampString())"
        self.regions = initialRegions.compactMap { guard let clamped = clampRegionRect($0.rect, to: cgImage) else { return nil }; var r = $0; r.rect = clamped; return r }
        self.selectedRegionID = initialRegions.last?.id
        self.undoStack = []
        self.redoStack = []
        self.detectedBlocks = []
        self.relationalWarnings = []
        self.zoomScale = 1.0
        self.isPeekingOriginal = false
        self.hasUnsavedChanges = false; self.lastVerifiedExportClean = nil
        pendingAutoRedactOnOCRComplete = false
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
            Task.detached { [weak self] in
                let accessing = url.startAccessingSecurityScopedResource(); defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do { let img = try SafeImageLoader.loadNormalizedCGImage(from: url); await MainActor.run { self?.loadImage(img, title: url.deletingPathExtension().lastPathComponent); self?.showToast("已打开 \(url.lastPathComponent)") } }
                catch { await MainActor.run { self?.showToast("图片读取失败：\(error.localizedDescription)", isError: true) } }
            }
        }
    }

    func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { [weak self] item, _ in
                    var fileURL: URL?
                    if let data = item as? Data {
                        fileURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        fileURL = url
                    }
                    if let url = fileURL { Task.detached { [weak self] in
                        let accessing = url.startAccessingSecurityScopedResource(); defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                        do { let img = try SafeImageLoader.loadNormalizedCGImage(from: url); await MainActor.run { self?.loadImage(img, title: url.deletingPathExtension().lastPathComponent); self?.showToast("已拖入 \(url.lastPathComponent)") } }
                        catch { await MainActor.run { self?.showToast("图片读取失败：\(error.localizedDescription)", isError: true) } }
                    } }
                }
                return true
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] data, _ in
                    if let data { Task.detached { [weak self] in
                        do { let cg = try SafeImageLoader.loadNormalizedCGImage(from: data); await MainActor.run { self?.loadImage(cg, title: "拖入图片_\(Self.timestampString())"); self?.showToast("已拖入图片") } }
                        catch { await MainActor.run { self?.showToast("图片读取失败：\(error.localizedDescription)", isError: true) } }
                    } }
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
        guard let rect = clampRegionRect(rect) else { return }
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
        hasUnsavedChanges = true
        selectedRegionID = newRegion.id
        recomputeRedaction()
    }

    func updateRegionRect(id: UUID, newRect: PixelRect, recordUndo: Bool = false, deferRender: Bool = false) {
        guard let idx = regions.firstIndex(where: { $0.id == id }) else { return }
        guard let rect = clampRegionRect(newRect) else { return }
        if recordUndo { pushUndoSnapshot() }
        regions[idx].rect = rect; hasUnsavedChanges = true
        if !deferRender { recomputeRedaction() }
    }

    func applyStyleToSelectedOrDefault(_ style: RedactionStyle) {
        activeStyle = style
        if let id = selectedRegionID, let idx = regions.firstIndex(where: { $0.id == id }) {
            pushUndoSnapshot()
            regions[idx].style = style
            hasUnsavedChanges = true
            recomputeRedaction()
        } else if !regions.isEmpty { pushUndoSnapshot(); for i in regions.indices { regions[i].style = style }; hasUnsavedChanges = true; recomputeRedaction()
        } else if !sensitiveUnredactedBlocks.isEmpty { redactAllSensitiveBlocks()
        } else if isScanningOCR { pendingAutoRedactOnOCRComplete = true; showToast("正在离线识图，完成后自动按「\(style.displayName)」打码")
        } else { showToast("请先在图片上按住鼠标拖动，框选要打码的位置")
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

    func selectDecoyCategory(_ category: DecoyCategory) { activeDecoyCategory = category; activeStyle = .decoyMosaic; if category != .custom { rerollSelectedDecoy() } else if !customDecoyText.isEmpty { updateCustomDecoy(customDecoyText) } }

    func rerollSelectedDecoy() {
        activeStyle = .decoyMosaic
        if let id = selectedRegionID, let idx = regions.firstIndex(where: { $0.id == id }) {
            pushUndoSnapshot()
            regions[idx].style = .decoyMosaic
            regions[idx].renderSeed = CSPRNG.randomUInt64()
            regions[idx].decoyCategory = activeDecoyCategory
            regions[idx].customDecoyText = activeDecoyCategory == .custom ? customDecoyText : nil
            recomputeRedaction()
        } else if !regions.isEmpty {
            pushUndoSnapshot()
            for i in regions.indices {
                regions[i].style = .decoyMosaic
                regions[i].renderSeed = CSPRNG.randomUInt64()
                regions[i].decoyCategory = activeDecoyCategory
                regions[i].customDecoyText = activeDecoyCategory == .custom ? customDecoyText : nil
            }
            recomputeRedaction()
        } else if !sensitiveUnredactedBlocks.isEmpty { redactAllSensitiveBlocks() } else { showToast("请先在图片上按住鼠标拖动，框选要打码的位置")
        }
    }

    func updateCustomDecoy(_ text: String) {
        customDecoyDebounceTask?.cancel(); customDecoyText = String(text.filter { ch in !ch.isNewline && !ch.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) }).prefix(80).description
        activeDecoyCategory = .custom
        activeStyle = .decoyMosaic
        if let id = selectedRegionID, let idx = regions.firstIndex(where: { $0.id == id }) {
            regions[idx].decoyCategory = .custom
            regions[idx].style = .decoyMosaic
            regions[idx].customDecoyText = customDecoyText; hasUnsavedChanges = true
            customDecoyDebounceTask = Task { try? await Task.sleep(for: .milliseconds(120)); if !Task.isCancelled { self.recomputeRedaction(preferAsync: true) } }
        } else if !regions.isEmpty {
            if regions.contains(where: { $0.decoyCategory != .custom }) { pushUndoSnapshot() }
            for i in regions.indices { regions[i].style = .decoyMosaic; regions[i].decoyCategory = .custom; regions[i].customDecoyText = customDecoyText }; hasUnsavedChanges = true; customDecoyDebounceTask = Task { try? await Task.sleep(for: .milliseconds(120)); if !Task.isCancelled { self.recomputeRedaction(preferAsync: true) } }
        }
    }

    func togglePeekOriginal() { if regions.isEmpty && !isPeekingOriginal { showToast("当前还没有打码遮罩，先点「智能码」或在图上拖框试试"); return }; isPeekingOriginal.toggle() }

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

    func runOfflineOCRScan(autoPopulateDemoShowcase: Bool = false) {
        guard let img = sourceImage else { return }
        isScanningOCR = true
        ocrTask?.cancel(); let sessionID = documentSessionID
        ocrTask = Task {
            do {
                let blocks = try await VisionSensitiveRadar.scanImage(img)
                await MainActor.run { guard !Task.isCancelled, self.documentSessionID == sessionID else { return }
                    self.detectedBlocks = blocks
                    self.isScanningOCR = false
                    if autoPopulateDemoShowcase && self.regions.isEmpty { let targets = blocks.filter { [.phone, .address, .email, .bankCard].contains($0.sensitiveType) } + blocks.filter { $0.sensitiveType == .stockOrCode }.prefix(2); self.pushUndoSnapshot(); for block in targets { if let rect = self.clampRegionRect(block.rect) { self.regions.append(RedactionRegion(rect: rect, style: self.activeStyle, decoyCategory: self.activeDecoyCategory, customDecoyText: nil, renderSeed: CSPRNG.randomUInt64(), detectedTag: block.sensitiveType?.rawValue)) } }; self.selectedRegionID = nil; self.hasUnsavedChanges = false; self.recomputeRedaction(); self.showToast("试玩样图已预打码！直接点下方风格键、换句骚话或智能码体验") } else { self.refreshRelationalWarnings() }; if self.pendingAutoRedactOnOCRComplete && self.regions.isEmpty { self.pendingAutoRedactOnOCRComplete = false; if !self.sensitiveUnredactedBlocks.isEmpty { self.redactAllSensitiveBlocks() } }
                }
            } catch {
                await MainActor.run { guard !Task.isCancelled, self.documentSessionID == sessionID else { return }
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
            if let rect = clampRegionRect(block.rect) { regions.append(
                RedactionRegion(
                    rect: rect,
                    style: activeStyle,
                    decoyCategory: activeDecoyCategory,
                    customDecoyText: activeDecoyCategory == .custom ? customDecoyText : nil,
                    renderSeed: CSPRNG.randomUInt64(),
                    detectedTag: block.sensitiveType?.rawValue
                ) ) }
        }
        selectedRegionID = nil
        hasUnsavedChanges = true
        recomputeRedaction()
        showToast("已一键灭掉 \(targets.count) 处敏感词，0 bit 残留")
    }

    func redactAllRelationalWarnings() {
        let targets = relationalWarnings
        guard !targets.isEmpty else { return }
        pushUndoSnapshot()
        for warn in targets {
            if let rect = clampRegionRect(warn.block.rect) { regions.append(
                RedactionRegion(
                    rect: rect,
                    style: activeStyle,
                    decoyCategory: activeDecoyCategory,
                    customDecoyText: activeDecoyCategory == .custom ? customDecoyText : nil,
                    renderSeed: CSPRNG.randomUInt64(),
                    detectedTag: "关联数值"
                ) ) }
        }
        selectedRegionID = nil
        hasUnsavedChanges = true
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

    func recomputeRedaction(preferAsync: Bool = false) {
        guard let src = sourceImage else {
            renderedImage = nil
            auditReport = nil
            lastRecords = []
            relationalWarnings = []
            return
        }

        renderGeneration &+= 1; let gen = renderGeneration; renderTask?.cancel(); let sessionID = documentSessionID
        let large = src.width * src.height > 1_600_000
        if (preferAsync || large) && renderedImage != nil {
            isRenderingRedaction = true
            let regionsSnap = self.regions
            let blocksSnap = self.detectedBlocks
            let cfgSnap = self.sideChannelConfig
            let verifiedSnap = self.lastVerifiedExportClean
            renderTask = Task { [weak self] in
                guard let self else { return }
                let output = await Task.detached(priority: .userInitiated) { () -> (RedactionResult?, [RelationalLeakWarning], SecurityAuditReport?) in
                    guard let result = ZeroEntropyRenderer.applyRedactions(to: src, regions: regionsSnap, config: cfgSnap) else { return (nil, [], nil) }
                    let warns = VisionSensitiveRadar.detectRelationalLeaks(detectedBlocks: blocksSnap, redactionRegions: regionsSnap)
                    let audit = SecurityAuditor.audit(result: result, config: cfgSnap, relationalWarnings: warns, exportedDataVerifiedClean: verifiedSnap)
                    return (result, warns, audit)
                }.value
                guard !Task.isCancelled, self.documentSessionID == sessionID, self.renderGeneration == gen else { return }
                if let result = output.0 { self.renderedImage = result.image; self.lastRecords = result.records }
                self.relationalWarnings = output.1; self.auditReport = output.2; self.isRenderingRedaction = false
            }; return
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
            relationalWarnings: relationalWarnings, exportedDataVerifiedClean: lastVerifiedExportClean
        )
    }

    func beginInteractiveRegionTransform() { if interactiveTransformSnapshot == nil { interactiveTransformSnapshot = regions } }
    func commitInteractiveRegionTransform() { defer { interactiveTransformSnapshot = nil }; guard let snap = interactiveTransformSnapshot, snap != regions else { return }; undoStack.append(snap); redoStack.removeAll(); hasUnsavedChanges = true; recomputeRedaction(preferAsync: true) }
    func clampRegionRect(_ rect: PixelRect, to img: CGImage? = nil) -> PixelRect? { let image = img ?? sourceImage; guard let image, rect.x.isFinite, rect.y.isFinite, rect.width.isFinite, rect.height.isFinite else { return nil }; let x=max(0,min(rect.x,Double(image.width))); let y=max(0,min(rect.y,Double(image.height))); let w=max(0,min(rect.width,Double(image.width)-x)); let h=max(0,min(rect.height,Double(image.height)-y)); return w >= 6 && h >= 6 ? PixelRect(x:x,y:y,width:w,height:h) : nil }
    func setZoom(_ value: CGFloat) { guard value.isFinite else { return }; zoomScale = min(4, max(0.25, value)) }
    func resetEditorSession() { ocrTask?.cancel(); renderTask?.cancel(); documentSessionID = UUID(); sourceImage=nil; renderedImage=nil; regions=[]; selectedRegionID=nil; undoStack=[]; redoStack=[]; detectedBlocks=[]; relationalWarnings=[]; auditReport=nil; lastRecords=[]; lastVerifiedExportClean=nil; hasUnsavedChanges=false; isBatchRedacting=false; isRenderingRedaction=false; isPeekingOriginal=false; zoomScale=1; dragStartImagePoint=nil; dragCurrentImagePoint=nil; movingRegionID=nil; movingOriginRect=nil; resizingRegionID=nil; resizingOriginRect=nil; interactiveTransformSnapshot=nil }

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
              let cleanPNG = CleanImageExporter.encodeCleanData(from: img, format: .png, stripMetadata: sideChannelConfig.stripAllMetadata) else {
            showToast("当前没有可复制的图片", isError: true)
            return
        }
        ScreenCaptureService.writeCleanPNGToClipboard(cleanPNG)
        let verified = CleanImageExporter.verifyCleanImageData(cleanPNG, format: .png); lastVerifiedExportClean = verified; hasUnsavedChanges = false
        totalProtectedCount += 1
        showToast("已复制防窥图！EXIF 全扒光，放心发朋友圈")
    }

    func exportCleanImagePanel() {
        guard let img = renderedImage else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png, .jpeg]
        panel.nameFieldStringValue = "\(sourceFilename)_牛马安全打码.png"
        panel.title = "导出零源熵纯净图片（自动剥离全部元数据）"
        let formatSelector = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 260, height: 24), pullsDown: false)
        formatSelector.addItems(withTitles: ["PNG（无损纯净）", "JPEG（更小体积·零元数据）"])
        panel.accessoryView = formatSelector
        if panel.runModal() == .OK, let url = panel.url {
            let requestedJPEG = formatSelector.indexOfSelectedItem == 1 || ["jpg", "jpeg"].contains(url.pathExtension.lowercased())
            let format: CleanExportFormat = requestedJPEG ? .jpeg : .png
            let desiredExtension = requestedJPEG ? "jpg" : "png"
            let outputURL: URL = url.pathExtension.isEmpty || (requestedJPEG && !["jpg", "jpeg"].contains(url.pathExtension.lowercased())) || (!requestedJPEG && url.pathExtension.lowercased() != "png")
                ? url.deletingPathExtension().appendingPathExtension(desiredExtension)
                : url
            do {
                try CleanImageExporter.writeCleanFile(image: img, to: outputURL, format: format, stripMetadata: sideChannelConfig.stripAllMetadata)
                let data = try Data(contentsOf: outputURL); let verified = CleanImageExporter.verifyCleanImageData(data, format: format); lastVerifiedExportClean = verified; hasUnsavedChanges = false
                totalProtectedCount += 1
                showToast("已纯净导出至 \(outputURL.lastPathComponent)")
            } catch {
                showToast("导出失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    func refreshPermissions() {
        hasScreenRecordingPermission = ScreenCaptureService.hasScreenRecordingPermission
    }

    // MARK: - Toast Helper

    func showToast(_ message: String, isError: Bool = false) {
        toastDismissTask?.cancel()
        let sanitized = String(message.replacingOccurrences(of: "/Users/", with: "~/").prefix(120)); toastMessage = sanitized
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

    func requestQuitApplication() { guard sourceImage != nil && hasUnsavedChanges && !regions.isEmpty else { NSApp.terminate(nil); return }; let alert = NSAlert(); alert.messageText = "当前已打码图片尚未复制或导出，确定直接退出吗？"; alert.addButton(withTitle: "取消"); alert.addButton(withTitle: "直接退出"); if alert.runModal() == .alertSecondButtonReturn { hasUnsavedChanges = false; NSApp.terminate(nil) } }

    private static func timestampString() -> String {
        let f = DateFormatter()
        f.dateFormat = "HHmmss"
        return f.string(from: Date())
    }
}
