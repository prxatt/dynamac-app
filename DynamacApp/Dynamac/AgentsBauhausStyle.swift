//
//  AgentsBauhausStyle.swift
//  Bauhaus geometry — primary shapes, tool brand colors, restrained motion.
//

import SwiftUI

enum AgentsBauhausStyle {
    // MARK: - Bauhaus primaries

    static let signalRed = Color(red: 0.92, green: 0.18, blue: 0.22)
    static let primaryYellow = Color(red: 0.98, green: 0.82, blue: 0.12)
    static let structureBlue = Color(red: 0.12, green: 0.28, blue: 0.62)
    /// Reserved for future local AI / Hermes / Ollama integrations.
    static let localAIPurple = Color(red: 0.62, green: 0.38, blue: 0.92)

    // MARK: - Tool brand colors (closed wing + open glyphs)

    static func brandColor(for tool: AgentTool) -> Color {
        switch tool {
        case .cursor: return Color(red: 0.20, green: 0.80, blue: 0.45)
        case .claude: return Color(red: 0.96, green: 0.52, blue: 0.18)   // orange
        case .codex: return DynamacPalette.cobalt
        }
    }

    static let panelRadius: CGFloat = 2
    static let glyphSize: CGFloat = 20
    static let closedGlyphSize: CGFloat = 14
    static let labelTracking: CGFloat = 1.1

    static func labelFont(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func bodyFont(size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
}

// MARK: - Bauhaus shape per agent

enum BauhausAgentShape {
    case circle
    case triangle
    case square

    static func forTool(_ tool: AgentTool) -> BauhausAgentShape {
        switch tool {
        case .cursor: return .circle
        case .claude: return .triangle
        case .codex: return .square
        }
    }
}

struct BauhausAgentGlyph: View {
    let tool: AgentTool
    var size: CGFloat = AgentsBauhausStyle.glyphSize
    var filled: Bool = true
    var pulse: Bool = false

    private var color: Color { AgentsBauhausStyle.brandColor(for: tool) }
    private var shape: BauhausAgentShape { BauhausAgentShape.forTool(tool) }

    var body: some View {
        ZStack {
            if pulse {
                outlineShape
                    .stroke(color.opacity(0.45), lineWidth: 1)
                    .frame(width: size, height: size)
                    .scaleEffect(1.22)
            }
            glyphShape
        }
        .frame(width: size, height: size)
    }

    private var outlineShape: AnyShape {
        switch shape {
        case .circle: AnyShape(Circle())
        case .triangle: AnyShape(BauhausTriangle())
        case .square: AnyShape(Rectangle())
        }
    }

    @ViewBuilder
    private var glyphShape: some View {
        switch shape {
        case .circle:
            Circle()
                .fill(filled ? color : .clear)
                .overlay(Circle().strokeBorder(color, lineWidth: filled ? 0 : 1.5))
        case .triangle:
            BauhausTriangle()
                .fill(filled ? color : .clear)
                .overlay(BauhausTriangle().stroke(color, lineWidth: filled ? 0 : 1.5))
        case .square:
            Rectangle()
                .fill(filled ? color : .clear)
                .overlay(Rectangle().strokeBorder(color, lineWidth: filled ? 0 : 1.5))
        }
    }
}

private struct BauhausTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct AnyShape: Shape {
    private let pathBuilder: (CGRect) -> Path

    init<S: Shape>(_ shape: S) {
        pathBuilder = { rect in shape.path(in: rect) }
    }

    func path(in rect: CGRect) -> Path {
        pathBuilder(rect)
    }
}
