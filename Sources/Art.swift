import SwiftUI
import AppKit

// MARK: - Palette (graphite ramp, maple accent)

extension NSColor {
    static func dyn(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        }
    }
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }
}

enum Palette {
    // Warm neutral ramp (maple wood and paper), kept low in saturation
    static let page = Color(nsColor: .dyn(0xf7f4ee, 0x161513))
    static let card = Color(nsColor: .dyn(0xfdfbf7, 0x1c1a18))
    static let raised = Color(nsColor: .dyn(0xefe9df, 0x262421))
    static let text = Color(nsColor: .dyn(0x1f1b16, 0xefe9de))
    static let secondary = Color(nsColor: .dyn(0x5e554a, 0xaaa398))
    static let muted = Color(nsColor: .dyn(0x7b7266, 0x8a847a))
    static let hairline = Color(nsColor: .dyn(0x1f1b16, 0xefe9de)).opacity(0.08)
    // Ember orange from the grove. Dark text on the fill keeps contrast above 4.5:1
    static let accent = Color(nsColor: .dyn(0xb8501a, 0xf0903f))
    static let accentFill = Color(nsColor: NSColor(hex: 0xf0903f))
    static let onAccent = Color(nsColor: NSColor(hex: 0x1f1b16))
    static let positive = Color(nsColor: .dyn(0x16a34a, 0x4cc38a))
}

/// The one easing curve used everywhere
func ease(_ duration: Double) -> Animation { .timingCurve(0.22, 1, 0.36, 1, duration: duration) }

func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .rounded) }


// MARK: - The moment: a maple grove at golden hour, drawn in code

struct MapleLeaf: Shape {
    // Right half of the outline in a 100x100 box, from the top tip down to the stem
    static let half: [CGPoint] = [
        (50, 4), (56, 20), (63, 16), (62, 36), (73, 28), (77, 36), (89, 31), (85, 45),
        (96, 49), (81, 59), (85, 66), (68, 69), (70, 78), (56, 71), (52, 76),
    ].map { CGPoint(x: $0.0, y: $0.1) }

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 100
        func p(_ pt: CGPoint) -> CGPoint { CGPoint(x: rect.minX + pt.x * s, y: rect.minY + pt.y * s) }
        let left = Self.half.reversed().dropFirst().map { CGPoint(x: 100 - $0.x, y: $0.y) }
        var path = Path()
        path.move(to: p(Self.half[0]))
        for pt in Self.half.dropFirst() { path.addLine(to: p(pt)) }
        path.addQuadCurve(to: p(CGPoint(x: 54, y: 96)), control: p(CGPoint(x: 51, y: 88)))
        path.addLine(to: p(CGPoint(x: 51, y: 96)))
        path.addQuadCurve(to: p(CGPoint(x: 48, y: 76)), control: p(CGPoint(x: 48, y: 88)))
        for pt in left { path.addLine(to: p(pt)) }
        path.closeSubpath()
        return path
    }
}

struct LeafVeins: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 100
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * s, y: rect.minY + y * s) }
        var path = Path()
        for tip in [(50, 10), (88, 33), (94, 49), (12, 33), (6, 49), (69, 74), (31, 74)] {
            path.move(to: p(50, 74))
            path.addLine(to: p(CGFloat(tip.0), CGFloat(tip.1)))
        }
        return path
    }
}

func hex(_ h: UInt32) -> Color { Color(nsColor: NSColor(hex: h)) }

struct LeafView: View {
    var tint: [Color] = [hex(0xf6b04a), hex(0xe5702c), hex(0xb83a1c)]
    var body: some View {
        ZStack {
            MapleLeaf().fill(LinearGradient(colors: tint, startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1)))
            MapleLeaf().fill(RadialGradient(colors: [.white.opacity(0.25), .clear], center: UnitPoint(x: 0.35, y: 0.3),
                                            startRadius: 0, endRadius: 30))
            LeafVeins().stroke(hex(0x7a2610).opacity(0.45), lineWidth: 0.9).mask(MapleLeaf())
            MapleLeaf().stroke(hex(0x8a2c12).opacity(0.35), lineWidth: 0.75)
        }
    }
}

/// A smooth hill line across the width, defined by a few heights (0...1 of the rect height)
struct Hill: Shape {
    let heights: [CGFloat]
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step = rect.width / CGFloat(heights.count - 1)
        let pts = heights.enumerated().map { CGPoint(x: rect.minX + CGFloat($0.offset) * step, y: rect.minY + $0.element * rect.height) }
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: pts[0])
        for i in 1..<pts.count {
            let a = pts[i - 1], b = pts[i]
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            path.addQuadCurve(to: mid, control: a)
            if i == pts.count - 1 { path.addQuadCurve(to: b, control: b) }
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// A round-crowned maple tree silhouette
struct Tree: View {
    let crown: Color
    let size: CGFloat
    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 1).fill(hex(0x5a2e1a)).frame(width: size * 0.12, height: size * 0.45)
            ZStack {
                Circle().fill(crown).frame(width: size * 0.7).offset(x: -size * 0.16, y: size * 0.06)
                Circle().fill(crown).frame(width: size * 0.7).offset(x: size * 0.16, y: size * 0.06)
                Circle().fill(crown).frame(width: size * 0.78).offset(y: -size * 0.12)
                Circle().fill(.white.opacity(0.12)).frame(width: size * 0.36).offset(x: -size * 0.14, y: -size * 0.24)
            }
            .offset(y: -size * 0.36)
        }
        .frame(width: size, height: size)
    }
}

/// A wooden trail sign, the same object the route lines echo below
struct TrailSign: View {
    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 1.5).fill(hex(0x6b3a1f)).frame(width: 5, height: 46).offset(y: 6)
            ZStack {
                RoundedRectangle(cornerRadius: 3).fill(hex(0xb9773f))
                RoundedRectangle(cornerRadius: 3).strokeBorder(hex(0x7a4322), lineWidth: 1)
                Path { p in p.move(to: CGPoint(x: 6, y: 9)); p.addLine(to: CGPoint(x: 30, y: 9)) }
                    .stroke(hex(0x7a4322).opacity(0.5), lineWidth: 1)
            }
            .frame(width: 36, height: 18)
            .rotationEffect(.degrees(-4))
        }
        .frame(width: 40, height: 56)
    }
}

struct GroveScene: View {
    let page: Color
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                // golden-hour sky
                LinearGradient(colors: [hex(0xf9e3b4), hex(0xf6c98a), hex(0xeea86a)], startPoint: .top, endPoint: .bottom)
                // low sun behind the hills on the right
                Circle()
                    .fill(RadialGradient(colors: [hex(0xfff3d6), hex(0xfbd89a).opacity(0.0)], center: .center, startRadius: 0, endRadius: 70))
                    .frame(width: 140, height: 140)
                    .position(x: w * 0.78, y: h * 0.52)
                Circle().fill(hex(0xfff1d0)).frame(width: 36, height: 36).position(x: w * 0.78, y: h * 0.52)
                // soft clouds
                Group {
                    Capsule().fill(.white.opacity(0.55)).frame(width: 74, height: 16).position(x: w * 0.62, y: h * 0.2)
                    Capsule().fill(.white.opacity(0.55)).frame(width: 44, height: 12).position(x: w * 0.68, y: h * 0.14)
                    Capsule().fill(.white.opacity(0.4)).frame(width: 56, height: 12).position(x: w * 0.9, y: h * 0.3)
                }
                // far hills
                Hill(heights: [0.62, 0.55, 0.6, 0.5, 0.56, 0.48, 0.58])
                    .fill(hex(0xe29a63))
                // middle hills with a grove of maples
                Hill(heights: [0.74, 0.68, 0.72, 0.64, 0.7, 0.66, 0.72])
                    .fill(hex(0xc9632f))
                Group {
                    Tree(crown: hex(0xd8542a), size: 30).position(x: w * 0.56, y: h * 0.6)
                    Tree(crown: hex(0xe77a2f), size: 24).position(x: w * 0.62, y: h * 0.62)
                    Tree(crown: hex(0xc4421f), size: 34).position(x: w * 0.69, y: h * 0.58)
                    Tree(crown: hex(0xe88b35), size: 22).position(x: w * 0.92, y: h * 0.6)
                }
                // near hill and the trail sign
                Hill(heights: [0.9, 0.86, 0.84, 0.8, 0.83, 0.78, 0.82])
                    .fill(hex(0x8f4424))
                TrailSign().position(x: w * 0.86, y: h * 0.7)
                // a few leaves in the air, static
                Group {
                    LeafView().frame(width: 14, height: 14).rotationEffect(.degrees(28)).position(x: w * 0.48, y: h * 0.14)
                    LeafView(tint: [hex(0xf2c14e), hex(0xe08a2c), hex(0xb8561c)]).frame(width: 10, height: 10)
                        .rotationEffect(.degrees(-40)).position(x: w * 0.74, y: h * 0.24)
                    LeafView().frame(width: 12, height: 12).rotationEffect(.degrees(70)).position(x: w * 0.95, y: h * 0.46)
                }
                // blend the bottom edge into the window
                LinearGradient(colors: [page.opacity(0), page], startPoint: .top, endPoint: .bottom)
                    .frame(height: h * 0.32)
                    .position(x: w / 2, y: h - h * 0.16)
            }
        }
        .clipped()
    }
}

// MARK: - Signature: the trail-marker route

struct RouteLine: View {
    let stops: [String]
    let highlight: Int
    let active: Bool

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(stops.enumerated()), id: \.offset) { i, stop in
                let on = i == highlight && active
                if i > 0 {
                    Path { p in p.move(to: .init(x: 0, y: 4)); p.addLine(to: .init(x: 12, y: 4)) }
                        .stroke(Palette.muted.opacity(0.6), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1.5, 3]))
                        .frame(width: 12, height: 8)
                }
                HStack(spacing: 4) {
                    // a tiny trail post
                    RoundedRectangle(cornerRadius: 1)
                        .fill(on ? Palette.accent : Palette.muted.opacity(0.55))
                        .frame(width: 3, height: 8)
                    Text(stop)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(on ? Palette.text : Palette.muted)
                }
            }
        }
    }
}

// MARK: - Views

struct EngineRow: View {
    let engine: Engine
    let selected: Bool
    let installed: Bool
    let available: Bool
    let hover: Bool
    var fetchLabel: String? = nil
    var fetch: () -> Void = {}
    let onHover: (Bool) -> Void
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle().strokeBorder(selected ? Palette.accent : Palette.muted.opacity(0.6), lineWidth: 1.5)
                    if selected { Circle().fill(Palette.accent).padding(4) }
                }
                .frame(width: 16, height: 16)
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(engine.name).font(ui(15, .medium)).foregroundStyle(Palette.text)
                        if installed {
                            Text("installed").font(.system(size: 11, design: .monospaced)).foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    Text(engine.note)
                        .font(ui(13)).foregroundStyle(Palette.secondary)
                    RouteLine(stops: engine.route, highlight: engine.layerIndex, active: selected)
                        .padding(.top, 8)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(selected ? Palette.raised : (hover ? Palette.raised.opacity(0.5) : Palette.card)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(selected ? Palette.accent.opacity(0.5) : Palette.hairline, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(RowButtonStyle())
        .disabled(!available)
        .opacity(available ? 1 : 0.6)
        .overlay(alignment: .topTrailing) {
            if !available, let fetchLabel {
                Button(fetchLabel, action: fetch).buttonStyle(SecondaryButtonStyle()).padding(12)
            }
        }
        .onHover { onHover($0) }
        .animation(ease(0.16), value: selected)
        .animation(ease(0.16), value: hover)
    }
}

/// Draws a visible ember outline when the row has keyboard focus
struct FocusRing<Content: View>: View {
    @Environment(\.isFocused) private var focused
    let radius: CGFloat
    let content: Content
    var body: some View {
        content.overlay(
            RoundedRectangle(cornerRadius: radius + 3, style: .continuous)
                .strokeBorder(Palette.accent, lineWidth: 2)
                .padding(-3)
                .opacity(focused ? 1 : 0)
                .animation(ease(0.12), value: focused)
        )
    }
}

struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FocusRing(radius: 14, content: configuration.label
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(ease(0.12), value: configuration.isPressed))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ui(15, .medium))
            .foregroundStyle(Palette.onAccent)
            .padding(.horizontal, 20)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.accentFill))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.white.opacity(0.22), lineWidth: 1).mask(alignment: .top) { Rectangle().frame(height: 1) })
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(ease(0.12), value: configuration.isPressed)
            .modifier(FocusRingModifier(radius: 10))
    }
}

struct FocusRingModifier: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View { FocusRing(radius: radius, content: content) }
}


struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ui(13, .medium))
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.raised))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(ease(0.12), value: configuration.isPressed)
            .modifier(FocusRingModifier(radius: 8))
    }
}

/// A switch drawn in SwiftUI so it matches the palette and shows in rendered screenshots
struct LeafSwitchStyle: ToggleStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule().fill(configuration.isOn ? Palette.accentFill : Palette.raised)
                Capsule().strokeBorder(Palette.hairline, lineWidth: 1)
                Circle().fill(.white)
                    .shadow(color: .black.opacity(0.15), radius: 1, x: 0, y: 1)
                    .padding(2)
            }
            .frame(width: 36, height: 20)
            .opacity(enabled ? 1 : 0.45)
            .animation(ease(0.16), value: configuration.isOn)
        }
        .buttonStyle(.plain)
        .modifier(FocusRingModifier(radius: 10))
    }
}
