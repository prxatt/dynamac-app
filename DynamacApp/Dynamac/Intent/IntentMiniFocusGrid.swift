//
//  IntentMiniFocusGrid.swift
//  Adaptive focus grid — complete cells light solid; the in-progress cell blinks.
//  Timer math stays in IntentPlanBoard — this file is visual only.
//

import SwiftUI

enum IntentMiniFocusGridSize {
    case idle, running, expanded, strip
}

enum IntentFocusCellMode: Equatable {
    case off
    case on
    case blink
}

struct IntentMiniFocusGrid: View {
    let progress: Double
    let active: Bool
    var fillColor: Color = Color(red: 72 / 255, green: 168 / 255, blue: 250 / 255)
    var mutedColor: Color = Color.black.opacity(0.12)
    var size: IntentMiniFocusGridSize = .idle
    var matrix: Bool = false
    var cellCount: Int = 60
    var fitHeight: CGFloat = 72
    var completedCells: Int? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let legacyTotalCells = 60

    var body: some View {
        if size == .strip {
            stripGrid
        } else if matrix {
            adaptiveMatrix
        } else {
            fullGrid
        }
    }

    private var resolvedCount: Int {
        max(1, min(cellCount, 4 * 60))
    }

    /// Whole cells completed + optional blinking cell for the open minute/second.
    private var cellProgress: (completed: Int, blinking: Int?) {
        guard active, resolvedCount > 0 else { return (0, nil) }
        let exact = min(1, max(0, progress)) * Double(resolvedCount)
        let completed = min(resolvedCount, Int(exact.rounded(.down)))
        let fraction = exact - Double(completed)
        if completed >= resolvedCount {
            return (resolvedCount, nil)
        }
        // Any time into the current unit → blink that cell (including first second).
        if active && (fraction > 0.0001 || (completed == 0 && progress > 0)) {
            return (completed, completed)
        }
        // Exactly on a boundary with progress > 0: last completed stays solid, next waits.
        if progress > 0, completed < resolvedCount, fraction <= 0.0001 {
            return (completed, nil)
        }
        return (completed, nil)
    }

    private func mode(for index: Int) -> IntentFocusCellMode {
        let p = cellProgress
        if index < p.completed { return .on }
        if let blink = p.blinking, index == blink { return .blink }
        return .off
    }

    private var stripGrid: some View {
        let stripCells = resolvedCount
        let exact = active ? min(1, max(0, progress)) * Double(stripCells) : 0
        let completed = completedCells ?? Int(exact.rounded(.down))
        return HStack(spacing: 1) {
            ForEach(0..<stripCells, id: \.self) { i in
                let m: IntentFocusCellMode = {
                    if i < completed { return .on }
                    return .off
                }()
                IntentFocusGridCell(
                    mode: m,
                    fillColor: fillColor,
                    mutedColor: mutedColor,
                    cornerRadius: 2,
                    height: 10,
                    staggerIndex: i,
                    staggerStep: 0.02,
                    reduceMotion: reduceMotion
                )
            }
        }
        .accessibilityHidden(true)
    }

    private var adaptiveMatrix: some View {
        GeometryReader { geo in
            let layout = Self.fitLayout(cellCount: resolvedCount, in: geo.size)
            let radius = max(0.8, min(layout.cellW, layout.cellH) * 0.22)
            VStack(spacing: layout.gap) {
                ForEach(0..<layout.rows, id: \.self) { row in
                    let start = row * layout.cols
                    let cellsInRow = min(layout.cols, max(0, resolvedCount - start))
                    // Stretch the last (possibly short) row across the full width — no side gap.
                    let rowCellW: CGFloat = {
                        guard cellsInRow > 0 else { return layout.cellW }
                        if cellsInRow == layout.cols { return layout.cellW }
                        let gaps = layout.gap * CGFloat(cellsInRow - 1)
                        return max(2, (geo.size.width - gaps) / CGFloat(cellsInRow))
                    }()
                    HStack(spacing: layout.gap) {
                        ForEach(0..<cellsInRow, id: \.self) { col in
                            let i = start + col
                            IntentFocusGridCell(
                                mode: mode(for: i),
                                fillColor: fillColor,
                                mutedColor: mutedColor,
                                cornerRadius: radius,
                                height: layout.cellH,
                                width: rowCellW,
                                staggerIndex: i,
                                staggerStep: staggerStep(for: resolvedCount),
                                reduceMotion: reduceMotion
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity)
        .frame(height: fitHeight)
        .accessibilityLabel(
            active
                ? "Focus progress \(cellProgress.completed) of \(resolvedCount)"
                : "Focus grid \(resolvedCount) cells"
        )
    }

    private func staggerStep(for count: Int) -> Double {
        if count > 120 { return 0.001 }
        if count > 60 { return 0.002 }
        return 0.004
    }

    /// Full-bleed layout: cells always consume the available width × height (may be slightly rectangular).
    static func fitLayout(cellCount: Int, in size: CGSize) -> (cols: Int, rows: Int, cellW: CGFloat, cellH: CGFloat, gap: CGFloat) {
        let n = max(1, cellCount)
        let w = max(size.width, 1)
        let h = max(size.height, 1)
        var bestCols = min(12, n)
        var bestRows = Int(ceil(Double(n) / Double(bestCols)))
        var bestScore = -Double.infinity
        var bestGap: CGFloat = 1.5
        var bestCellW: CGFloat = 2
        var bestCellH: CGFloat = 2

        let maxCols = min(n, 36)
        for cols in 1...maxCols {
            let rows = Int(ceil(Double(n) / Double(cols)))
            let gap: CGFloat = n > 120 ? 0.55 : (n > 60 ? 0.9 : 1.35)
            let cellW = (w - gap * CGFloat(max(0, cols - 1))) / CGFloat(cols)
            let cellH = (h - gap * CGFloat(max(0, rows - 1))) / CGFloat(rows)
            guard cellW >= 2, cellH >= 2 else { continue }

            let ratio = Double(max(cellW / cellH, cellH / cellW))
            let empty = Double(rows * cols - n)
            // Prefer near-square cells, few empty slots, and a stable mid-range column count.
            let score = -ratio * 8 - empty * 0.65 + Double(min(cellW, cellH))
            if score > bestScore {
                bestScore = score
                bestCols = cols
                bestRows = rows
                bestGap = gap
                bestCellW = cellW
                bestCellH = cellH
            }
        }

        return (bestCols, bestRows, bestCellW, bestCellH, bestGap)
    }

    private var fullGrid: some View {
        let height: CGFloat = {
            switch size {
            case .expanded: return 18
            case .running: return 14
            case .idle: return 12
            case .strip: return 10
            }
        }()
        let exact = active ? min(1, max(0, progress)) * Double(Self.legacyTotalCells) : 0
        let completed = Int(exact.rounded(.down))
        let blink = active && exact > Double(completed) && completed < Self.legacyTotalCells ? completed : nil

        return HStack(spacing: 1.5) {
            ForEach(0..<Self.legacyTotalCells, id: \.self) { i in
                let m: IntentFocusCellMode = {
                    if i < completed { return .on }
                    return .off
                }()
                IntentFocusGridCell(
                    mode: m,
                    fillColor: fillColor,
                    mutedColor: mutedColor,
                    cornerRadius: 1.5,
                    height: height,
                    staggerIndex: i,
                    staggerStep: 0.004,
                    reduceMotion: reduceMotion
                )
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel(active ? "Focus progress \(completed) of \(Self.legacyTotalCells) minutes" : "60-minute focus grid")
    }

    static func formatFocusTime(totalSeconds: Int) -> String {
        let total = max(0, totalSeconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    static func formatDurationLabel(minutes: Int) -> String {
        if minutes >= 60 {
            let h = minutes / 60
            let m = minutes % 60
            return m == 0 ? "\(h)h" : "\(h)h \(m)m"
        }
        return "\(minutes) min"
    }
}

struct IntentFocusStripGrid: View {
    let progress: Double
    var active: Bool = true
    var mutedOpacity: Double = 0.28
    @ObservedObject private var board = IntentPlanBoard.shared

    private var minutes: Int { board.focusPhase == .break ? 5 : board.configuredFocusMinutes }

    var body: some View {
        IntentMiniFocusGrid(
            progress: progress,
            active: active,
            fillColor: .white,
            mutedColor: Color.black.opacity(mutedOpacity),
            size: .strip,
            cellCount: minutes,
            completedCells: active ? FocusMinuteBlocks(minutes: minutes).completed(secondsRemaining: board.focusPhase == .break ? board.breakSecondsLeft : board.secondsLeft) : 0
        )
    }
}

private struct IntentFocusGridCell: View {
    let mode: IntentFocusCellMode
    let fillColor: Color
    let mutedColor: Color
    let cornerRadius: CGFloat
    let height: CGFloat
    var width: CGFloat? = nil
    let staggerIndex: Int
    let staggerStep: Double
    let reduceMotion: Bool

    @State private var litVisual = false
    @State private var blinkBright = true

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(fill)
            .modifier(IntentFocusCellFrame(width: width, height: height))
            .scaleEffect(x: 1, y: scaleY, anchor: .center)
            .opacity(displayOpacity)
            .onAppear {
                applyMode(mode, animated: false)
            }
            .onChange(of: mode) { _, newValue in
                applyMode(newValue, animated: !reduceMotion)
            }
    }

    private var fill: Color {
        switch mode {
        case .off: return mutedColor
        case .on, .blink: return fillColor
        }
    }

    private var scaleY: CGFloat {
        if reduceMotion || mode == .off { return 1 }
        if mode == .on { return litVisual ? 1 : 0.75 }
        return blinkBright ? 1 : 0.88
    }

    private var displayOpacity: Double {
        switch mode {
        case .off:
            return 1
        case .on:
            if reduceMotion { return 1 }
            return litVisual ? 1 : 0.55
        case .blink:
            if reduceMotion { return 0.7 }
            return blinkBright ? 1.0 : 0.28
        }
    }

    private func applyMode(_ value: IntentFocusCellMode, animated: Bool) {
        switch value {
        case .off:
            withAnimation(nil) {
                litVisual = false
                blinkBright = true
            }
        case .on:
            withAnimation(nil) { blinkBright = true }
            if !animated {
                litVisual = true
                return
            }
            litVisual = false
            let delay = Double(staggerIndex) * staggerStep
            withAnimation(.easeOut(duration: 0.22).delay(delay)) {
                litVisual = true
            }
        case .blink:
            litVisual = true
            guard !reduceMotion else {
                blinkBright = true
                return
            }
            // Restart calm pulse for the open minute/second.
            blinkBright = true
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                blinkBright = false
            }
        }
    }
}

private struct IntentFocusCellFrame: ViewModifier {
    let width: CGFloat?
    let height: CGFloat

    func body(content: Content) -> some View {
        if let width {
            content.frame(width: width, height: height)
        } else {
            content
                .frame(maxWidth: .infinity)
                .frame(height: height)
        }
    }
}
