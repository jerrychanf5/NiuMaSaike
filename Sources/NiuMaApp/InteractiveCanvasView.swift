import SwiftUI
import AppKit
import UniformTypeIdentifiers
import NiuMaCore

/// Precision Celadon Cutting-Mat Canvas with full direct manipulation:
///   - Drag anywhere to create new zero-entropy redaction boxes
///   - Drag selected box interior to reposition
///   - Drag ANY of the 4 tactile corner handles to resize smoothly!
///   - Surgical Glacier-Mineral Teal OCR overlays & warm Amber-Brass relational alerts
struct InteractiveCanvasView: View {
    @ObservedObject var state: AppState

    enum ResizeCorner {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Level 0: Japanese Designer Cutting-Mat Celadon (#DCE6E1)
                NiuMaTheme.canvasWorkspace

                Canvas { context, size in
                    let step: CGFloat = 22
                    var path = Path()
                    var x: CGFloat = 11
                    while x < size.width {
                        var y: CGFloat = 11
                        while y < size.height {
                            path.addEllipse(in: CGRect(x: x, y: y, width: 1.4, height: 1.4))
                            y += step
                        }
                        x += step
                    }
                    context.fill(path, with: .color(NiuMaTheme.canvasGridDot.opacity(0.65)))
                }

                if let displayImage = (state.isPeekingOriginal ? state.sourceImage : state.renderedImage) {
                    let imgW = CGFloat(displayImage.width)
                    let imgH = CGFloat(displayImage.height)
                    let padX: CGFloat = 42
                    let padTop: CGFloat = 30
                    let padBottom: CGFloat = 96
                    let fitScale = min(
                        max(0.1, (geo.size.width - padX * 2) / max(1, imgW)),
                        max(0.1, (geo.size.height - padTop - padBottom) / max(1, imgH)),
                        1.0
                    )
                    let scale = fitScale * state.zoomScale
                    let renderW = imgW * scale
                    let renderH = imgH * scale

                    ScrollView([.horizontal, .vertical], showsIndicators: true) {
                        ZStack(alignment: .topLeading) {
                            // User screenshot elevated gracefully above the celadon cutting mat
                            Image(decorative: displayImage, scale: 1.0)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: renderW, height: renderH)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(NiuMaTheme.inkPrimary.opacity(0.08), lineWidth: 0.75)
                                )
                                .shadow(color: NiuMaTheme.shadowTint.opacity(0.12), radius: 22, y: 10)
                                .onTapGesture { state.selectedRegionID = nil }

                            // Overlay 1: Surgical Glacier-Mineral Teal OCR boxes
                            if state.showOCROverlays && !state.isPeekingOriginal {
                                ForEach(state.sensitiveUnredactedBlocks) { block in
                                    let isRelational = state.relationalWarnings.contains { $0.block.id == block.id }
                                    if !isRelational {
                                        ocrSuggestionOverlay(block: block, scale: scale)
                                    }
                                }

                                // Overlay 2: Warm Amber-Brass Relational Warnings
                                ForEach(state.relationalWarnings) { warn in
                                    relationalWarningOverlay(warning: warn, scale: scale)
                                }
                            }

                            // Overlay 3: Interactive Redaction Boxes with 4-Corner Resize Handles!
                            if !state.isPeekingOriginal {
                                ForEach(state.regions) { region in
                                    let record = state.lastRecords.first { $0.regionID == region.id }
                                    let effective = (state.movingRegionID == region.id || state.resizingRegionID == region.id) ? region.rect : (record?.effectiveRect ?? region.rect)
                                    let isSelected = state.selectedRegionID == region.id
                                    let hasEdgeBleed = record?.edgeBleedDetected ?? false

                                    let boxW = max(14, CGFloat(effective.width) * scale)
                                    let boxH = max(14, CGFloat(effective.height) * scale)

                                    ZStack {
                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            .strokeBorder(
                                                hasEdgeBleed
                                                    ? NiuMaTheme.dangerSemantic
                                                    : (isSelected ? NiuMaTheme.primaryAccent : NiuMaTheme.inkPrimary.opacity(0.18)),
                                                style: StrokeStyle(
                                                    lineWidth: isSelected ? 1.8 : 0.9,
                                                    dash: isSelected ? [] : [4, 3]
                                                )
                                            )
                                            .background(Color.clear)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                state.selectedRegionID = region.id
                                            }
                                            .highPriorityGesture(
                                                DragGesture(minimumDistance: 3)
                                                    .onChanged { value in
                                                        if state.movingRegionID != region.id {
                                                            state.beginInteractiveRegionTransform()
                                                            state.movingRegionID = region.id
                                                            state.movingOriginRect = region.rect
                                                            state.selectedRegionID = region.id
                                                        }
                                                        if let origin = state.movingOriginRect {
                                                            let dx = Double(value.translation.width / scale)
                                                            let dy = Double(value.translation.height / scale)
                                                            let moved = PixelRect(
                                                                x: max(0, min(Double(imgW) - origin.width, origin.x + dx)),
                                                                y: max(0, min(Double(imgH) - origin.height, origin.y + dy)),
                                                                width: origin.width,
                                                                height: origin.height
                                                            )
                                                            state.updateRegionRect(id: region.id, newRect: moved, recordUndo: false, deferRender: true)
                                                        }
                                                    }
                                                    .onEnded { _ in
                                                        state.movingRegionID = nil
                                                        state.movingOriginRect = nil
                                                        state.commitInteractiveRegionTransform()
                                                    }
                                            )

                                        // Direct manipulation handles when selected
                                        if isSelected {
                                            // 4 Porcelain-rimmed corner resize knobs
                                            resizeHandle(region: region, corner: .topLeft, imgW: imgW, imgH: imgH, scale: scale)
                                                .position(x: 0, y: 0)
                                            resizeHandle(region: region, corner: .topRight, imgW: imgW, imgH: imgH, scale: scale)
                                                .position(x: boxW, y: 0)
                                            resizeHandle(region: region, corner: .bottomLeft, imgW: imgW, imgH: imgH, scale: scale)
                                                .position(x: 0, y: boxH)
                                            resizeHandle(region: region, corner: .bottomRight, imgW: imgW, imgH: imgH, scale: scale)
                                                .position(x: boxW, y: boxH)

                                            // Sleek cinnabar delete button at top-right corner
                                            Button {
                                                state.deleteSelectedRegion()
                                            } label: {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 8.5, weight: .bold))
                                                    .foregroundColor(.white)
                                                    .frame(width: 17, height: 17)
                                                    .background(Circle().fill(NiuMaTheme.dangerSemantic))
                                                    .overlay(Circle().stroke(NiuMaTheme.elevatedSurface, lineWidth: 1.5))
                                                    .shadow(color: NiuMaTheme.shadowTint.opacity(0.22), radius: 3, y: 1)
                                            }
                                            .buttonStyle(.plain)
                                            .position(x: max(10, boxW - 14), y: -13)
                                        }
                                    }
                                    .frame(width: boxW, height: boxH)
                                    .position(
                                        x: CGFloat(effective.midX) * scale,
                                        y: CGFloat(effective.midY) * scale
                                    )
                                }
                            }

                            // Overlay 4: Vermilion-Persimmon Marquee Preview
                            if let start = state.dragStartImagePoint, let cur = state.dragCurrentImagePoint {
                                let x = min(start.x, cur.x)
                                let y = min(start.y, cur.y)
                                let w = abs(cur.x - start.x)
                                let h = abs(cur.y - start.y)

                                ZStack(alignment: .bottomTrailing) {
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(NiuMaTheme.primaryAccent.opacity(0.14))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .strokeBorder(
                                                    NiuMaTheme.primaryAccent,
                                                    style: StrokeStyle(lineWidth: 1.6, dash: [5, 4])
                                                )
                                        )

                                    if w > 40 && h > 18 {
                                        Text("\(Int(w))×\(Int(h))")
                                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                            .foregroundColor(NiuMaTheme.elevatedSurface)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(NiuMaTheme.hardwareDark)
                                            .clipShape(Capsule())
                                            .padding(4)
                                    }
                                }
                                .frame(width: w * scale, height: h * scale)
                                .position(x: (x + w / 2) * scale, y: (y + h / 2) * scale)
                                .allowsHitTesting(false)
                            }

                            if state.regions.isEmpty && !state.isPeekingOriginal {
                                Text("拖框手动打码 · 或点下方「✨ 智能码」一键全灭")
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundColor(NiuMaTheme.inkSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(NiuMaTheme.inkPrimary.opacity(0.10))
                                    .clipShape(Capsule())
                                    .allowsHitTesting(false)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .padding(.top, 12)
                            }

                            // Peek Original Ribbon
                            if state.isPeekingOriginal {
                                HStack(spacing: 6) {
                                    Image(systemName: "eye.fill")
                                    Text("偷看原图中（再点一次恢复防窥）")
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 6)
                                .background(NiuMaTheme.dangerSemantic)
                                .clipShape(Capsule())
                                .shadow(color: NiuMaTheme.shadowTint.opacity(0.18), radius: 8, y: 3)
                                .padding(12)
                            }
                        }
                        .frame(width: renderW, height: renderH)
                        .padding(.bottom, 76)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 4, coordinateSpace: .local)
                                .onChanged { value in
                                    guard !state.isPeekingOriginal,
                                          state.movingRegionID == nil,
                                          state.resizingRegionID == nil else { return }
                                    let clampedStart = CGPoint(
                                        x: max(0, min(imgW, value.startLocation.x / scale)),
                                        y: max(0, min(imgH, value.startLocation.y / scale))
                                    )
                                    let clampedCur = CGPoint(
                                        x: max(0, min(imgW, value.location.x / scale)),
                                        y: max(0, min(imgH, value.location.y / scale))
                                    )
                                    state.dragStartImagePoint = clampedStart
                                    state.dragCurrentImagePoint = clampedCur
                                }
                                .onEnded { value in
                                    defer {
                                        state.dragStartImagePoint = nil
                                        state.dragCurrentImagePoint = nil
                                    }
                                    guard !state.isPeekingOriginal,
                                          state.movingRegionID == nil,
                                          state.resizingRegionID == nil else { return }
                                    let s = CGPoint(
                                        x: max(0, min(imgW, value.startLocation.x / scale)),
                                        y: max(0, min(imgH, value.startLocation.y / scale))
                                    )
                                    let e = CGPoint(
                                        x: max(0, min(imgW, value.location.x / scale)),
                                        y: max(0, min(imgH, value.location.y / scale))
                                    )
                                    let rect = PixelRect(
                                        x: Double(min(s.x, e.x)),
                                        y: Double(min(s.y, e.y)),
                                        width: Double(abs(e.x - s.x)),
                                        height: Double(abs(e.y - s.y))
                                    )
                                    if rect.width >= 8 && rect.height >= 8 {
                                        state.addRegion(rect: rect)
                                    }
                                }
                        )
                        .frame(
                            minWidth: geo.size.width,
                            minHeight: geo.size.height,
                            alignment: .center
                        )
                    }
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(state.isCanvasDropTargeted ? NiuMaTheme.primaryAccent : Color.clear, lineWidth: 3)
            )
            .onDrop(of: [UTType.fileURL, UTType.image], isTargeted: $state.isCanvasDropTargeted) { providers in
                state.handleDrop(providers: providers)
            }
        }
    }

    private func resizeHandle(
        region: RedactionRegion,
        corner: ResizeCorner,
        imgW: CGFloat,
        imgH: CGFloat,
        scale: CGFloat
    ) -> some View {
        Circle()
            .fill(NiuMaTheme.elevatedSurface)
            .frame(width: 10, height: 10)
            .overlay(Circle().stroke(NiuMaTheme.primaryAccent, lineWidth: 1.8))
            .shadow(color: NiuMaTheme.shadowTint.opacity(0.20), radius: 2, y: 1)
            .padding(4)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        if state.resizingRegionID != region.id {
                            state.beginInteractiveRegionTransform()
                            state.resizingRegionID = region.id
                            state.resizingOriginRect = region.rect
                        }
                        guard let orig = state.resizingOriginRect else { return }
                        let dx = Double(value.translation.width / scale)
                        let dy = Double(value.translation.height / scale)
                        let minSize = 12.0

                        var x = orig.x
                        var y = orig.y
                        var w = orig.width
                        var h = orig.height

                        switch corner {
                        case .topLeft:
                            let newX = max(0, min(orig.maxX - minSize, orig.x + dx))
                            let newY = max(0, min(orig.maxY - minSize, orig.y + dy))
                            w = orig.maxX - newX
                            h = orig.maxY - newY
                            x = newX
                            y = newY
                        case .topRight:
                            let newY = max(0, min(orig.maxY - minSize, orig.y + dy))
                            w = max(minSize, min(Double(imgW) - orig.x, orig.width + dx))
                            h = orig.maxY - newY
                            y = newY
                        case .bottomLeft:
                            let newX = max(0, min(orig.maxX - minSize, orig.x + dx))
                            w = orig.maxX - newX
                            x = newX
                            h = max(minSize, min(Double(imgH) - orig.y, orig.height + dy))
                        case .bottomRight:
                            w = max(minSize, min(Double(imgW) - orig.x, orig.width + dx))
                            h = max(minSize, min(Double(imgH) - orig.y, orig.height + dy))
                        }

                        state.updateRegionRect(
                            id: region.id,
                            newRect: PixelRect(x: x, y: y, width: w, height: h),
                            recordUndo: false,
                            deferRender: true
                        )
                    }
                    .onEnded { _ in
                        state.resizingRegionID = nil
                        state.resizingOriginRect = nil
                        state.commitInteractiveRegionTransform()
                    }
            )
    }

    private func ocrSuggestionOverlay(block: DetectedTextBlock, scale: CGFloat) -> some View {
        Button {
            state.redactDetectedBlock(block)
        } label: {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(NiuMaTheme.radarOverlay.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(
                            NiuMaTheme.radarOverlay.opacity(0.75),
                            style: StrokeStyle(lineWidth: 1.25, dash: [4, 3])
                        )
                )
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(NiuMaTheme.radarOverlay)
                        .frame(width: 7.5, height: 7.5)
                        .overlay(Circle().stroke(NiuMaTheme.elevatedSurface, lineWidth: 1.2))
                        .offset(x: 3.5, y: -3.5)
                }
                .frame(
                    width: max(18, CGFloat(block.rect.width) * scale + 6),
                    height: max(14, CGFloat(block.rect.height) * scale + 4)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(
            x: CGFloat(block.rect.midX) * scale,
            y: CGFloat(block.rect.midY) * scale
        )
        .help("离线雷达识别为「\(block.sensitiveType?.rawValue ?? "敏感信息")」（点击立即零源熵打码）")
    }

    private func relationalWarningOverlay(warning: RelationalLeakWarning, scale: CGFloat) -> some View {
        Button {
            state.redactDetectedBlock(warning.block)
        } label: {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(NiuMaTheme.alertButtonFill.opacity(0.24))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(
                            NiuMaTheme.alertSemantic,
                            style: StrokeStyle(lineWidth: 1.4, dash: [4, 3])
                        )
                )
                .overlay(alignment: .topLeading) {
                    Text("👀 露馅")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundColor(NiuMaTheme.alertButtonInk)
                        .fixedSize()
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(NiuMaTheme.alertButtonFill)
                        .clipShape(Capsule())
                        .overlay(Capsule().strokeBorder(NiuMaTheme.alertButtonDeep.opacity(0.5), lineWidth: 0.75))
                        .shadow(color: NiuMaTheme.shadowTint.opacity(0.12), radius: 3, y: 1)
                        .offset(y: -18)
                }
                .frame(
                    width: max(22, CGFloat(warning.block.rect.width) * scale + 6),
                    height: max(14, CGFloat(warning.block.rect.height) * scale + 4)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(
            x: CGFloat(warning.block.rect.midX) * scale,
            y: CGFloat(warning.block.rect.midY) * scale
        )
        .help("检测到关联数值/字段未打码，AI 可能交叉反推已隐藏项（点击立即打码）")
    }
}
