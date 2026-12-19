import Foundation
import SwiftUI
import AppKit
import CoreGraphics
import UniformTypeIdentifiers
import NiuMaCore

// MARK: - Borderless Full-Screen Key-Capable Window

private final class CaptureOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class FloatingHUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - Selection Resize Handle

enum SelectionHandle: CaseIterable, Hashable {
    case topLeft, top, topRight
    case left, right
    case bottomLeft, bottom, bottomRight
}

// MARK: - Overlay ViewModel

@MainActor
final class CaptureOverlayViewModel: ObservableObject {
    enum Phase {
        case selecting
        case annotating
    }

    let capture: FullScreenCaptureResult
    let sideChannelConfig: SideChannelConfig

    @Published var phase: Phase = .selecting
    @Published var selectionRect: CGRect = .zero
    @Published var isDraggingSelection: Bool = false
    @Published var isResizingSelection: Bool = false
    var selectionDragStart: CGPoint?
    var resizeOriginRect: CGRect?

    // Annotation state (live inside the selected region!)
    @Published var cropImage: CGImage?
    @Published var renderedCropImage: CGImage?
    @Published var regions: [RedactionRegion] = []
    @Published var activeStyle: RedactionStyle = .decoyMosaic
    @Published var activeDecoyCategory: DecoyCategory = .auto
    @Published var dragMaskStart: CGPoint?
    @Published var dragMaskCurrent: CGPoint?

    // Background offline Apple Vision OCR on the selected crop
    @Published var detectedSensitiveBlocks: [DetectedTextBlock] = []
    @Published var isScanningOCR: Bool = false

    private var fullScreenRegions: [RedactionRegion] = []
    private var undoStack: [[RedactionRegion]] = []
    private var currentCropPixelRect: CGRect = .zero
    private var ocrTask: Task<Void, Never>?
    private var cropGeneration: UInt64 = 0

    // Callbacks wired by CaptureOverlayController
    var onCopyClean: ((CGImage, Int) -> Void)?
    var onSaveClean: ((CGImage, Int) -> Void)?
    var onOpenInStudio: ((CGImage, [RedactionRegion], RedactionStyle) -> Void)?
    var onCancel: (() -> Void)?

    init(
        capture: FullScreenCaptureResult,
        defaultStyle: RedactionStyle,
        defaultCategory: DecoyCategory,
        sideChannelConfig: SideChannelConfig
    ) {
        self.capture = capture
        self.activeStyle = defaultStyle
        self.activeDecoyCategory = defaultCategory
        self.sideChannelConfig = sideChannelConfig
    }

    var canUndo: Bool { !undoStack.isEmpty }

    var unredactedSensitiveCount: Int {
        detectedSensitiveBlocks.filter { !isBlockCovered($0) }.count
    }

    private var pixelScaleX: CGFloat {
        CGFloat(capture.image.width) / max(1, capture.screenFrame.width)
    }

    private var pixelScaleY: CGFloat {
        CGFloat(capture.image.height) / max(1, capture.screenFrame.height)
    }

    var selectionPixelSize: (w: Int, h: Int) {
        (Int(round(selectionRect.width * pixelScaleX)), Int(round(selectionRect.height * pixelScaleY)))
    }

    // MARK: - Selection Phase

    func updateSelectionDrag(from start: CGPoint, to current: CGPoint) {
        let bounds = CGRect(origin: .zero, size: capture.screenFrame.size)
        let raw = CGRect(
            x: min(start.x, current.x),
            y: min(start.y, current.y),
            width: abs(current.x - start.x),
            height: abs(current.y - start.y)
        ).intersection(bounds)

        selectionRect = raw.isNull ? .zero : raw
        isDraggingSelection = true
    }

    func finishSelectionDrag() {
        isDraggingSelection = false
        guard selectionRect.width >= 20, selectionRect.height >= 20 else {
            selectionRect = .zero
            return
        }
        rebuildCropFromSelection(preservingRegionsFrom: nil)
    }

    // MARK: - 8-Handle Interactive Selection Resizing & Keyboard Micro-Nudge

    func beginSelectionResize() {
        if resizeOriginRect == nil {
            resizeOriginRect = selectionRect
        }
        isResizingSelection = true
    }

    func updateSelectionResize(handle: SelectionHandle, translation: CGSize) {
        guard let origin = resizeOriginRect else { return }
        let bounds = CGRect(origin: .zero, size: capture.screenFrame.size)
        let minSize: CGFloat = 28

        var minX = origin.minX
        var maxX = origin.maxX
        var minY = origin.minY
        var maxY = origin.maxY

        switch handle {
        case .topLeft:
            minX = min(maxX - minSize, max(0, origin.minX + translation.width))
            minY = min(maxY - minSize, max(0, origin.minY + translation.height))
        case .top:
            minY = min(maxY - minSize, max(0, origin.minY + translation.height))
        case .topRight:
            maxX = max(minX + minSize, min(bounds.width, origin.maxX + translation.width))
            minY = min(maxY - minSize, max(0, origin.minY + translation.height))
        case .left:
            minX = min(maxX - minSize, max(0, origin.minX + translation.width))
        case .right:
            maxX = max(minX + minSize, min(bounds.width, origin.maxX + translation.width))
        case .bottomLeft:
            minX = min(maxX - minSize, max(0, origin.minX + translation.width))
            maxY = max(minY + minSize, min(bounds.height, origin.maxY + translation.height))
        case .bottom:
            maxY = max(minY + minSize, min(bounds.height, origin.maxY + translation.height))
        case .bottomRight:
            maxX = max(minX + minSize, min(bounds.width, origin.maxX + translation.width))
            maxY = max(minY + minSize, min(bounds.height, origin.maxY + translation.height))
        }

        selectionRect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    func finishSelectionResize() {
        let oldOrigin = resizeOriginRect
        resizeOriginRect = nil
        isResizingSelection = false
        rebuildCropFromSelection(preservingRegionsFrom: oldOrigin)
    }

    /// Moves the whole selection rectangle by `dx, dy` points (Arrow keys / Shift+Arrow micro-nudge).
    func nudgeSelection(dx: CGFloat, dy: CGFloat) {
        guard phase == .annotating else { return }
        let oldRect = selectionRect
        let bounds = CGRect(origin: .zero, size: capture.screenFrame.size)
        let nx = max(0, min(bounds.width - oldRect.width, oldRect.minX + dx))
        let ny = max(0, min(bounds.height - oldRect.height, oldRect.minY + dy))
        let newRect = CGRect(x: nx, y: ny, width: oldRect.width, height: oldRect.height)
        guard newRect != oldRect else { return }
        selectionRect = newRect
        rebuildCropFromSelection(preservingRegionsFrom: oldRect)
    }

    /// Crops `capture.image` to `selectionRect`, optionally shifting any already-drawn redaction regions
    /// so they stay pinned to the exact same on-screen pixels when the user adjusts the frame!
    private func rebuildCropFromSelection(preservingRegionsFrom oldSelectionRect: CGRect?) {
        let sx = pixelScaleX
        let sy = pixelScaleY
        let imgBounds = CGRect(x: 0, y: 0, width: capture.image.width, height: capture.image.height)
        let minPxX = floor(selectionRect.minX * sx)
        let minPxY = floor(selectionRect.minY * sy)
        let maxPxX = max(minPxX + 4, ceil(selectionRect.maxX * sx))
        let maxPxY = max(minPxY + 4, ceil(selectionRect.maxY * sy))
        let newPxRect = CGRect(x: minPxX, y: minPxY,
                               width: maxPxX - minPxX, height: maxPxY - minPxY)
            .intersection(imgBounds)

        guard !newPxRect.isNull, let cropped = capture.image.cropping(to: newPxRect) else {
            selectionRect = .zero
            phase = .selecting
            return
        }

        ocrTask?.cancel()
        ocrTask = nil
        cropGeneration &+= 1
        if oldSelectionRect == nil {
            fullScreenRegions = []
            undoStack = []
        }
        currentCropPixelRect = newPxRect

        self.cropImage = cropped
        self.detectedSensitiveBlocks = []
        self.phase = .annotating
        syncProjectedRegionsToCurrentCrop()
        recomputeCropRedaction()
        runOfflineCropOCR(cropped)
    }

    private func syncProjectedRegionsToCurrentCrop() {
        let cropBounds = CGRect(x: 0, y: 0, width: currentCropPixelRect.width, height: currentCropPixelRect.height)
        regions = fullScreenRegions.compactMap { region in
            let projected = region.rect.cgRect.offsetBy(dx: -currentCropPixelRect.minX, dy: -currentCropPixelRect.minY)
                .intersection(cropBounds)
            guard !projected.isNull, projected.width >= 4, projected.height >= 4 else { return nil }
            var copy = region
            copy.rect = PixelRect(x: projected.minX, y: projected.minY, width: projected.width, height: projected.height)
            return copy
        }
    }

    func resetSelection() {
        cancelPendingTasks()
        phase = .selecting
        selectionRect = .zero
        resizeOriginRect = nil
        isResizingSelection = false
        cropImage = nil
        renderedCropImage = nil
        regions = []
        fullScreenRegions = []
        undoStack = []
        currentCropPixelRect = .zero
        detectedSensitiveBlocks = []
        dragMaskStart = nil
        dragMaskCurrent = nil
        isScanningOCR = false
    }

    // MARK: - In-Place Annotation Phase

    func addMaskFromOverlayDrag(from startLocal: CGPoint, to endLocal: CGPoint) {
        guard let crop = cropImage, selectionRect.width > 1, selectionRect.height > 1 else { return }

        let x0 = max(0, min(startLocal.x, endLocal.x))
        let y0 = max(0, min(startLocal.y, endLocal.y))
        let x1 = min(selectionRect.width, max(startLocal.x, endLocal.x))
        let y1 = min(selectionRect.height, max(startLocal.y, endLocal.y))

        guard (x1 - x0) >= 6, (y1 - y0) >= 6 else { return }

        let scaleX = Double(crop.width) / Double(selectionRect.width)
        let scaleY = Double(crop.height) / Double(selectionRect.height)

        let pxRect = PixelRect(
            x: floor(Double(x0) * scaleX),
            y: floor(Double(y0) * scaleY),
            width: max(6.0, ceil(Double(x1 - x0) * scaleX)),
            height: max(6.0, ceil(Double(y1 - y0) * scaleY))
        )

        let full = RedactionRegion(
                rect: PixelRect(x: pxRect.x + Double(currentCropPixelRect.minX), y: pxRect.y + Double(currentCropPixelRect.minY), width: pxRect.width, height: pxRect.height),
                style: activeStyle,
                decoyCategory: activeDecoyCategory,
                renderSeed: CSPRNG.randomUInt64()
        )
        undoStack.append(fullScreenRegions)
        fullScreenRegions.append(full)
        syncProjectedRegionsToCurrentCrop()
        recomputeCropRedaction()
    }

    func switchStyle(_ style: RedactionStyle) {
        activeStyle = style
        guard !fullScreenRegions.isEmpty else { return }
        undoStack.append(fullScreenRegions)
        for idx in fullScreenRegions.indices {
            fullScreenRegions[idx].style = style
        }
        syncProjectedRegionsToCurrentCrop()
        recomputeCropRedaction()
    }

    func redactAllDetectedSensitive() {
        let targets = detectedSensitiveBlocks.filter { !isBlockCovered($0) }
        guard !targets.isEmpty else { return }
        undoStack.append(fullScreenRegions)
        for block in targets {
            var full = block.rect
            full.x += Double(currentCropPixelRect.minX)
            full.y += Double(currentCropPixelRect.minY)
            fullScreenRegions.append(
                RedactionRegion(
                    rect: full,
                    style: activeStyle,
                    decoyCategory: activeDecoyCategory,
                    renderSeed: CSPRNG.randomUInt64(),
                    detectedTag: block.sensitiveType?.rawValue
                )
            )
        }
        syncProjectedRegionsToCurrentCrop()
        recomputeCropRedaction()
    }

    func redactSingleBlock(_ block: DetectedTextBlock) {
        guard !isBlockCovered(block) else { return }
        undoStack.append(fullScreenRegions)
        var full = block.rect
        full.x += Double(currentCropPixelRect.minX)
        full.y += Double(currentCropPixelRect.minY)
        fullScreenRegions.append(
            RedactionRegion(
                rect: full,
                style: activeStyle,
                decoyCategory: activeDecoyCategory,
                renderSeed: CSPRNG.randomUInt64(),
                detectedTag: block.sensitiveType?.rawValue
            )
        )
        syncProjectedRegionsToCurrentCrop()
        recomputeCropRedaction()
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        fullScreenRegions = prev
        syncProjectedRegionsToCurrentCrop()
        recomputeCropRedaction()
    }

    func cancelPendingTasks() {
        ocrTask?.cancel()
        ocrTask = nil
        cropGeneration &+= 1
        isScanningOCR = false
    }

    func triggerCopy() {
        guard let finalImg = renderedCropImage ?? cropImage else { return }
        onCopyClean?(finalImg, regions.count)
    }

    func triggerSave() {
        guard let finalImg = renderedCropImage ?? cropImage else { return }
        onSaveClean?(finalImg, regions.count)
    }

    func triggerOpenInStudio() {
        guard let crop = cropImage else { return }
        onOpenInStudio?(crop, regions, activeStyle)
    }

    private func recomputeCropRedaction() {
        guard let crop = cropImage else { return }
        if regions.isEmpty {
            renderedCropImage = crop
            return
        }
        if let result = ZeroEntropyRenderer.applyRedactions(
            to: crop,
            regions: regions,
            config: sideChannelConfig
        ) {
            renderedCropImage = result.image
        } else {
            renderedCropImage = crop
        }
    }

    private func isBlockCovered(_ block: DetectedTextBlock) -> Bool {
        regions.contains { r in
            let inter = block.rect.cgRect.intersection(r.rect.cgRect)
            guard !inter.isNull, block.rect.area > 0 else { return false }
            return Double(inter.width * inter.height) / block.rect.area > 0.35
        }
    }

    private func runOfflineCropOCR(_ crop: CGImage) {
        ocrTask?.cancel()
        let gen = cropGeneration
        isScanningOCR = true
        ocrTask = Task { [weak self] in
            guard let self else { return }
            do {
                let blocks = try await VisionSensitiveRadar.scanImage(crop)
                let sensitive = blocks.filter { $0.sensitiveType != nil }
                await MainActor.run {
                    guard !Task.isCancelled, self.cropGeneration == gen, self.cropImage === crop else { return }
                    self.detectedSensitiveBlocks = sensitive
                    self.isScanningOCR = false
                }
            } catch {
                await MainActor.run {
                    guard !Task.isCancelled, self.cropGeneration == gen else { return }
                    self.isScanningOCR = false
                }
            }
        }
    }
}

// MARK: - Full-Screen Overlay SwiftUI View

private struct CaptureOverlayView: View {
    @ObservedObject var vm: CaptureOverlayViewModel

    var body: some View {
        let size = vm.capture.screenFrame.size

        ZStack(alignment: .topLeading) {
            // 1. Frozen full-screen display pixels (1:1 seamless)
            Image(decorative: vm.capture.image, scale: vm.capture.backingScaleFactor)
                .resizable()
                .interpolation(.high)
                .frame(width: size.width, height: size.height)

            // 2. Kyoto Celadon dim scrim with crystal-clear EvenOdd cutout for selection
            Canvas { ctx, canvasSize in
                var path = Path()
                path.addRect(CGRect(origin: .zero, size: canvasSize))
                if vm.selectionRect.width > 1 && vm.selectionRect.height > 1 {
                    path.addRoundedRect(in: vm.selectionRect, cornerSize: CGSize(width: 4, height: 4))
                }
                ctx.fill(
                    path,
                    with: .color(Color(red: 0.055, green: 0.098, blue: 0.086).opacity(0.42)),
                    style: FillStyle(eoFill: true)
                )
            }
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)

            // 3. Phase 1: Full-screen selection drag gesture surface + top instruction pill
            if vm.phase == .selecting {
                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: size.width, height: size.height)
                    .gesture(
                        DragGesture(minimumDistance: 2)
                            .onChanged { value in
                                if vm.selectionDragStart == nil {
                                    vm.selectionDragStart = value.startLocation
                                }
                                vm.updateSelectionDrag(from: vm.selectionDragStart ?? value.startLocation, to: value.location)
                            }
                            .onEnded { value in
                                vm.updateSelectionDrag(from: vm.selectionDragStart ?? value.startLocation, to: value.location)
                                vm.selectionDragStart = nil
                                vm.finishSelectionDrag()
                            }
                    )

                if !vm.isDraggingSelection && vm.selectionRect.width < 4 {
                    topInstructionBanner
                        .frame(maxWidth: .infinity)
                        .padding(.top, 42)
                        .allowsHitTesting(false)
                }
            }

            // 4. Live selection border + live redacted crop + 8 interactive resize handles
            if vm.selectionRect.width > 1 && vm.selectionRect.height > 1 {
                if vm.phase == .annotating && !vm.isResizingSelection,
                   let liveCrop = vm.renderedCropImage ?? vm.cropImage {
                    ZStack(alignment: .topLeading) {
                        Image(decorative: liveCrop, scale: vm.capture.backingScaleFactor)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: vm.selectionRect.width, height: vm.selectionRect.height)

                        // Clickable dashed highlights for unredacted sensitive words found by offline OCR
                        ForEach(vm.detectedSensitiveBlocks) { block in
                            if !isCoveredInView(block), let crop = vm.cropImage {
                                let sx = vm.selectionRect.width / CGFloat(max(1, crop.width))
                                let sy = vm.selectionRect.height / CGFloat(max(1, crop.height))
                                let r = CGRect(
                                    x: CGFloat(block.rect.x) * sx,
                                    y: CGFloat(block.rect.y) * sy,
                                    width: max(12, CGFloat(block.rect.width) * sx),
                                    height: max(10, CGFloat(block.rect.height) * sy)
                                )
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(
                                        NiuMaTheme.primaryAccent.opacity(0.85),
                                        style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])
                                    )
                                    .background(
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(NiuMaTheme.primaryAccent.opacity(0.10))
                                    )
                                    .frame(width: r.width, height: r.height)
                                    .offset(x: r.minX, y: r.minY)
                                    .onTapGesture {
                                        vm.redactSingleBlock(block)
                                    }
                            }
                        }

                        // Live in-progress redaction marquee while dragging inside the crop
                        if let s = vm.dragMaskStart, let c = vm.dragMaskCurrent {
                            let mr = CGRect(
                                x: min(s.x, c.x),
                                y: min(s.y, c.y),
                                width: abs(c.x - s.x),
                                height: abs(c.y - s.y)
                            )
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(NiuMaTheme.primaryAccent.opacity(0.18))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(NiuMaTheme.primaryAccent, lineWidth: 1.75)
                                )
                                .frame(width: mr.width, height: mr.height)
                                .offset(x: mr.minX, y: mr.minY)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(width: vm.selectionRect.width, height: vm.selectionRect.height)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .onChanged { value in
                                vm.dragMaskStart = value.startLocation
                                vm.dragMaskCurrent = value.location
                            }
                            .onEnded { value in
                                vm.addMaskFromOverlayDrag(from: value.startLocation, to: value.location)
                                vm.dragMaskStart = nil
                                vm.dragMaskCurrent = nil
                            }
                    )
                    .simultaneousGesture(
                        TapGesture(count: 2)
                            .onEnded {
                                vm.triggerCopy()
                            }
                    )
                    .offset(x: vm.selectionRect.minX, y: vm.selectionRect.minY)
                }

                // Crisp selection outline (Persimmon-celadon rim)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(Color.white.opacity(0.95), lineWidth: 2)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(NiuMaTheme.primaryAccent, lineWidth: 1.2)
                    )
                    .frame(width: vm.selectionRect.width, height: vm.selectionRect.height)
                    .offset(x: vm.selectionRect.minX, y: vm.selectionRect.minY)
                    .allowsHitTesting(false)

                // 8 Interactive Edge & Corner Resize Handles (drag any corner/edge to fine-tune selection!)
                if vm.phase == .annotating {
                    ForEach(SelectionHandle.allCases, id: \.self) { handle in
                        resizeHandleView(for: handle)
                    }
                }

                // Dimension & live guidance badge floating at top-left of selection
                selectionSizeBadge
                    .offset(
                        x: max(12, min(vm.selectionRect.minX, size.width - 330)),
                        y: vm.selectionRect.minY > 38 ? vm.selectionRect.minY - 32 : vm.selectionRect.minY + 10
                    )
                    .allowsHitTesting(false)
            }

            // 5. Phase 2: Floating Celadon Redaction Toolbar anchored cleanly below selection!
            if vm.phase == .annotating && !vm.isResizingSelection {
                floatingToolbar
                    .position(toolbarPosition(canvasSize: size))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func resizeHandlePoint(for handle: SelectionHandle) -> CGPoint {
        let r = vm.selectionRect
        switch handle {
        case .topLeft:     return CGPoint(x: r.minX, y: r.minY)
        case .top:         return CGPoint(x: r.midX, y: r.minY)
        case .topRight:    return CGPoint(x: r.maxX, y: r.minY)
        case .left:        return CGPoint(x: r.minX, y: r.midY)
        case .right:       return CGPoint(x: r.maxX, y: r.midY)
        case .bottomLeft:  return CGPoint(x: r.minX, y: r.maxY)
        case .bottom:      return CGPoint(x: r.midX, y: r.maxY)
        case .bottomRight: return CGPoint(x: r.maxX, y: r.maxY)
        }
    }

    private func resizeHandleView(for handle: SelectionHandle) -> some View {
        let pt = resizeHandlePoint(for: handle)
        let isCorner = (handle == .topLeft || handle == .topRight || handle == .bottomLeft || handle == .bottomRight)
        return ZStack {
            // Generous 24x24 invisible grab target so edges/corners are effortless to catch
            Color.clear.frame(width: 24, height: 24)
            Circle()
                .fill(Color.white)
                .frame(width: isCorner ? 11 : 9, height: isCorner ? 11 : 9)
                .overlay(
                    Circle()
                        .stroke(NiuMaTheme.primaryAccent, lineWidth: 2)
                )
                .shadow(color: Color.black.opacity(0.28), radius: 3, y: 1)
        }
        .contentShape(Rectangle())
        .position(pt)
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    vm.beginSelectionResize()
                    vm.updateSelectionResize(handle: handle, translation: value.translation)
                }
                .onEnded { value in
                    vm.updateSelectionResize(handle: handle, translation: value.translation)
                    vm.finishSelectionResize()
                }
        )
    }

    private func isCoveredInView(_ block: DetectedTextBlock) -> Bool {
        vm.regions.contains { r in
            let inter = block.rect.cgRect.intersection(r.rect.cgRect)
            guard !inter.isNull, block.rect.area > 0 else { return false }
            return Double(inter.width * inter.height) / block.rect.area > 0.35
        }
    }

    private var topInstructionBanner: some View {
        HStack(spacing: 10) {
            if let icon = AssetLoader.loadNSImage(named: "AppIcon-1024") {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 22, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            Text("拖动框选区域 · 松手可拖边角微调或直接涂码")
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundColor(NiuMaTheme.inkPrimary)
            Text("ESC 退出")
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundColor(NiuMaTheme.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(NiuMaTheme.recessedSurface)
                .clipShape(Capsule())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(NiuMaTheme.elevatedSurface.opacity(0.96))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(NiuMaTheme.borderHairline, lineWidth: 1))
        .shadow(color: NiuMaTheme.shadowTint.opacity(0.24), radius: 18, y: 8)
    }

    private var selectionSizeBadge: some View {
        let px = vm.selectionPixelSize
        return HStack(spacing: 8) {
            Text("\(px.w) × \(px.h)")
                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
            if vm.phase == .annotating {
                Text(
                    vm.isResizingSelection
                        ? "松手确认选区微调"
                        : (vm.regions.isEmpty ? "拖边角可微调 · 框内拖动即涂码" : "已保护 \(vm.regions.count) 处 · 0% 残留")
                )
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(vm.regions.isEmpty ? Color.white.opacity(0.88) : NiuMaTheme.safeGlow)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(NiuMaTheme.hardwareDark.opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .shadow(color: Color.black.opacity(0.24), radius: 6, y: 2)
    }

    private func toolbarPosition(canvasSize: CGSize) -> CGPoint {
        let approxToolbarWidth: CGFloat = 696
        let approxToolbarHeight: CGFloat = 52
        let margin: CGFloat = 16

        var centerX = vm.selectionRect.midX
        centerX = max(approxToolbarWidth / 2 + margin, min(canvasSize.width - approxToolbarWidth / 2 - margin, centerX))

        let belowY = vm.selectionRect.maxY + 16 + approxToolbarHeight / 2
        let aboveY = vm.selectionRect.minY - 16 - approxToolbarHeight / 2
        let insideBottomY = vm.selectionRect.maxY - 16 - approxToolbarHeight / 2

        let centerY: CGFloat
        if belowY + approxToolbarHeight / 2 + margin <= canvasSize.height {
            centerY = belowY
        } else if aboveY - approxToolbarHeight / 2 - margin >= 0 {
            centerY = aboveY
        } else {
            centerY = min(canvasSize.height - approxToolbarHeight / 2 - margin, max(approxToolbarHeight / 2 + margin, insideBottomY))
        }

        return CGPoint(x: centerX, y: centerY)
    }

    private var floatingToolbar: some View {
        HStack(spacing: 6) {
            // 4 Zero-Entropy Style Quick Pills
            HStack(spacing: 3) {
                styleChip(.decoyMosaic, label: "诱饵码")
                styleChip(.zeroEntropyMosaic, label: "零熵码")
                styleChip(.cleanMatte, label: "纯色")
                styleChip(.niumaStamp, label: "封条")
            }
            .padding(3)
            .background(NiuMaTheme.recessedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            divider

            // One-click Offline Apple Vision Smart Radar Redact!
            Button {
                vm.redactAllDetectedSensitive()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .bold))
                    if vm.isScanningOCR {
                        Text("识图中")
                            .font(.system(size: 12, weight: .semibold))
                    } else if vm.unredactedSensitiveCount > 0 {
                        Text("智能码 \(vm.unredactedSensitiveCount)")
                            .font(.system(size: 12, weight: .bold))
                    } else {
                        Text("智能码")
                            .font(.system(size: 12, weight: .semibold))
                    }
                }
                .foregroundColor(vm.unredactedSensitiveCount > 0 ? .white : NiuMaTheme.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    vm.unredactedSensitiveCount > 0
                        ? NiuMaTheme.hardwareDark
                        : NiuMaTheme.recessedSurface
                )
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(vm.unredactedSensitiveCount == 0)
            .help("离线自动揪出手机号、金额、邮箱与地址并一键打码")

            // Undo
            iconButton(systemName: "arrow.uturn.backward", help: "撤销 (⌘Z)", disabled: !vm.canUndo) {
                vm.undo()
            }

            // Reselect
            iconButton(systemName: "crop", help: "重新框选") {
                vm.resetSelection()
            }

            // Open in full main window for detailed editing (crystal-clear naming!)
            Button {
                vm.triggerOpenInStudio()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text("精细编辑")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(NiuMaTheme.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(NiuMaTheme.recessedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("在主窗口中打开，支持自定义诱饵词、关联预警与防窥体检")

            // Save clean file
            iconButton(systemName: "square.and.arrow.down", help: "保存纯净图 (⌘S)") {
                vm.triggerSave()
            }

            divider

            // Primary Persimmon CTA: Copy Zero-Entropy Clean PNG & Dismiss!
            Button {
                vm.triggerCopy()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .black))
                    Text("复制防窥图")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 7.5)
                .background(
                    LinearGradient(
                        colors: [NiuMaTheme.primaryAccentTop, NiuMaTheme.primaryAccent],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: NiuMaTheme.primaryAccent.opacity(0.32), radius: 8, y: 3)
            }
            .buttonStyle(.plain)
            .help("复制零残留纯净图到剪贴板并退出 (Enter / ⌘C)")

            // Cancel
            iconButton(systemName: "xmark", help: "退出 (ESC)") {
                vm.onCancel?()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(NiuMaTheme.elevatedSurface.opacity(0.98))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(NiuMaTheme.borderHairline, lineWidth: 1)
        )
        .shadow(color: NiuMaTheme.shadowTint.opacity(0.28), radius: 22, y: 10)
    }

    private func styleChip(_ style: RedactionStyle, label: String) -> some View {
        let isActive = vm.activeStyle == style
        return Button {
            vm.switchStyle(style)
        } label: {
            Text(label)
                .font(.system(size: 12, weight: isActive ? .bold : .medium))
                .foregroundColor(isActive ? .white : NiuMaTheme.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5.5)
                .background(isActive ? NiuMaTheme.safeSemantic : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func iconButton(
        systemName: String,
        help: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(disabled ? NiuMaTheme.inkMuted.opacity(0.45) : NiuMaTheme.inkPrimary)
                .frame(width: 30, height: 30)
                .background(NiuMaTheme.recessedSurface.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    private var divider: some View {
        Rectangle()
            .fill(NiuMaTheme.borderHairline)
            .frame(width: 1, height: 22)
            .padding(.horizontal, 2)
    }
}

// MARK: - Top-Screen Floating Confirmation HUD (Non-Activating)

@MainActor
final class FloatingConfirmationHUD {
    static let shared = FloatingConfirmationHUD()

    private var panel: FloatingHUDPanel?
    private var dismissTask: Task<Void, Never>?

    private init() {}

    func show(message: String, on screenFrame: CGRect, isError: Bool = false) {
        dismissTask?.cancel()
        panel?.orderOut(nil)

        let hudWidth: CGFloat = 410
        let hudHeight: CGFloat = 48
        let rect = CGRect(
            x: screenFrame.midX - hudWidth / 2,
            y: screenFrame.maxY - 96,
            width: hudWidth,
            height: hudHeight
        )

        let p = FloatingHUDPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isReleasedWhenClosed = false
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let view = HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(isError ? NiuMaTheme.primaryAccent : NiuMaTheme.safeGlow)
            Text(message)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .background(NiuMaTheme.hardwareDark.opacity(0.95))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.28), radius: 16, y: 6)

        p.contentView = NSHostingView(rootView: view)
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            p.animator().alphaValue = 1
        }
        self.panel = p

        dismissTask = Task {
            try? await Task.sleep(for: .seconds(1.9))
            guard !Task.isCancelled, let activePanel = self.panel else { return }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.25
                activePanel.animator().alphaValue = 0
            } completionHandler: {
                Task { @MainActor in
                    activePanel.orderOut(nil)
                }
            }
        }
    }
}

// MARK: - Capture Overlay Controller (Coordinates Full-Screen In-Place Flow)

@MainActor
final class CaptureOverlayController {
    static let shared = CaptureOverlayController()

    private var overlayWindow: CaptureOverlayWindow?
    private var viewModel: CaptureOverlayViewModel?
    private var keyMonitor: Any?
    private var rightClickMonitor: Any?
    private var previousFrontmostApp: NSRunningApplication?
    private var isStarting: Bool = false

    private init() {}

    var isPresented: Bool { overlayWindow != nil }

    /// Launches the WeChat/Snipaste-grade full-screen in-place capture & redaction overlay.
    func startCaptureOverlay(appState: AppState) {
        if isPresented {
            dismiss(restorePreviousApp: true)
            return
        }
        guard !isStarting else { return }
        isStarting = true

        let front = NSWorkspace.shared.frontmostApplication
        let wasOwnAppFrontmost = (front?.bundleIdentifier == Bundle.main.bundleIdentifier)
        self.previousFrontmostApp = wasOwnAppFrontmost ? nil : front

        if wasOwnAppFrontmost {
            NSApp.hide(nil)
        }

        Task { @MainActor in
            if wasOwnAppFrontmost {
                try? await Task.sleep(for: .milliseconds(180))
            }

            if let capture = await ScreenCaptureService.captureActiveDisplayFullScreen() {
                self.presentOverlay(capture: capture, appState: appState)
                self.isStarting = false
                return
            }

            // Permission not granted (or stale ad-hoc signature after upgrade):
            // Show a clear one-click System Settings alert instead of silently failing or looping!
            self.isStarting = false
            NSApp.unhide(nil)
            NSApp.activate(ignoringOtherApps: true)

            let alert = NSAlert()
            alert.messageText = "需要刷新「屏幕录制」权限以启用全屏原位打码"
            alert.informativeText = """
            如您刚刚升级了新版牛马赛克，macOS 会沿用旧版签名缓存导致开关失效。

            解决步骤（10 秒搞定）：
            1. 点击下方「打开屏幕录制设置」；
            2. 选中列表里的「牛马赛克」，点击左下角「-」减号删除旧记录；
            3. 点「+」重新添加本版「牛马赛克.app」并重启即可秒开全屏原位涂码！
            """
            alert.addButton(withTitle: "打开屏幕录制设置")
            alert.addButton(withTitle: "暂不开启（用系统截屏导入）")
            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                ScreenCaptureService.requestScreenRecordingPermission()
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            } else {
                NSApp.hide(nil)
                try? await Task.sleep(for: .milliseconds(200))
                let fallbackImage = await ScreenCaptureService.captureInteractiveRegion()
                if let img = fallbackImage {
                    appState.loadCapturedImageInStudio(img, regions: [], style: appState.activeStyle)
                } else {
                    NSApp.unhide(nil)
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
        }
    }

    private func presentOverlay(capture: FullScreenCaptureResult, appState: AppState) {
        let vm = CaptureOverlayViewModel(
            capture: capture,
            defaultStyle: appState.activeStyle,
            defaultCategory: appState.activeDecoyCategory,
            sideChannelConfig: appState.sideChannelConfig
        )

        vm.onCancel = { [weak self] in
            self?.dismiss(restorePreviousApp: true)
        }

        vm.onCopyClean = { [weak self] finalImg, maskCount in
            guard let self else { return }
            if let cleanPNG = CleanImageExporter.encodeCleanData(from: finalImg, format: .png) {
                ScreenCaptureService.writeCleanPNGToClipboard(cleanPNG)
                appState.totalProtectedCount += 1
                let screenFrame = capture.screenFrame
                self.dismiss(restorePreviousApp: true)
                let tip = maskCount > 0
                    ? "已复制防窥图（\(maskCount) 处 0% 残留）· 直接 ⌘V 发微信"
                    : "已复制纯净无 EXIF 截图 · 直接 ⌘V 粘贴"
                FloatingConfirmationHUD.shared.show(message: tip, on: screenFrame)
            }
        }

        vm.onSaveClean = { [weak self] finalImg, _ in
            guard let self else { return }
            let screenFrame = capture.screenFrame
            self.dismiss(restorePreviousApp: false) {
                NSApp.activate(ignoringOtherApps: true)
                let panel = NSSavePanel()
                panel.allowedContentTypes = [.png, .jpeg]
                panel.nameFieldStringValue = "牛马截屏防窥_\(Int(Date().timeIntervalSince1970)).png"
                panel.title = "导出零源熵纯净防窥图"
                if panel.runModal() == .OK, let url = panel.url {
                    let ext = url.pathExtension.lowercased()
                    let format: CleanExportFormat = (ext == "jpg" || ext == "jpeg") ? .jpeg : .png
                    do {
                        try CleanImageExporter.writeCleanFile(image: finalImg, to: url, format: format)
                        appState.totalProtectedCount += 1
                        FloatingConfirmationHUD.shared.show(
                            message: "已纯净保存至 \(url.lastPathComponent)",
                            on: screenFrame
                        )
                    } catch {
                        FloatingConfirmationHUD.shared.show(
                            message: "保存失败：\(error.localizedDescription)",
                            on: screenFrame,
                            isError: true
                        )
                    }
                }
            }
        }

        vm.onOpenInStudio = { [weak self] cropImg, regions, style in
            guard let self else { return }
            // Defer window open cleanly until AFTER the overlay hides safely on the next RunLoop tick!
            self.dismiss(restorePreviousApp: false) {
                appState.loadCapturedImageInStudio(cropImg, regions: regions, style: style)
            }
        }

        self.viewModel = vm

        let window = CaptureOverlayWindow(
            contentRect: capture.screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        // CRITICAL: Prevent AppKit double-free crash under ARC!
        window.isReleasedWhenClosed = false
        window.setFrame(capture.screenFrame, display: true)
        window.level = .screenSaver
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.contentView = NSHostingView(rootView: CaptureOverlayView(vm: vm))

        self.overlayWindow = window
        installEventMonitors()

        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func installEventMonitors() {
        removeEventMonitors()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let vm = self.viewModel else { return event }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // ESC -> cancel overlay
            if event.keyCode == 53 {
                self.dismiss(restorePreviousApp: true)
                return nil
            }

            guard vm.phase == .annotating else { return event }

            // Return / Enter -> copy clean redacted PNG & dismiss immediately
            if event.keyCode == 36 || event.keyCode == 76 {
                vm.triggerCopy()
                return nil
            }

            // Cmd+C -> copy clean redacted PNG & dismiss immediately
            if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "c" {
                vm.triggerCopy()
                return nil
            }

            // Cmd+Z -> undo last mask stroke inside overlay
            if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "z" {
                vm.undo()
                return nil
            }

            // Cmd+S -> save clean PNG
            if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "s" {
                vm.triggerSave()
                return nil
            }

            // Arrow keys -> 1pt (or Shift+Arrow = 10pt) surgical micro-nudge of selection box!
            let step: CGFloat = flags.contains(.shift) ? 10 : 1
            switch event.keyCode {
            case 123: vm.nudgeSelection(dx: -step, dy: 0); return nil // Left
            case 124: vm.nudgeSelection(dx: step, dy: 0); return nil  // Right
            case 125: vm.nudgeSelection(dx: 0, dy: step); return nil  // Down
            case 126: vm.nudgeSelection(dx: 0, dy: -step); return nil // Up
            default: break
            }

            return event
        }

        // Right-click -> undo last mask or cancel overlay cleanly
        rightClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
            guard let self, let vm = self.viewModel else { return event }
            if vm.phase == .annotating && !vm.regions.isEmpty {
                vm.undo()
            } else {
                self.dismiss(restorePreviousApp: true)
            }
            return nil
        }
    }

    private func removeEventMonitors() {
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
        if let m = rightClickMonitor {
            NSEvent.removeMonitor(m)
            rightClickMonitor = nil
        }
    }

    /// Safely hides the overlay immediately and tears down AppKit/SwiftUI views asynchronously
    /// on the next RunLoop turn to guarantee ZERO use-after-free / double-release crashes.
    func dismiss(restorePreviousApp: Bool, afterDismiss: (@MainActor () -> Void)? = nil) {
        removeEventMonitors()

        let windowToTearDown = overlayWindow
        let prevApp = previousFrontmostApp
        overlayWindow = nil
        viewModel = nil
        previousFrontmostApp = nil

        // 0ms visual hide immediately
        windowToTearDown?.orderOut(nil)

        DispatchQueue.main.async {
            // Safe teardown after SwiftUI button action & autorelease pool unwind
            windowToTearDown?.contentView = nil
            windowToTearDown?.close()

            if restorePreviousApp, let prev = prevApp {
                prev.activate(options: [])
            }
            afterDismiss?()
        }
    }
}
