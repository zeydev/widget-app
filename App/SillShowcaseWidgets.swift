import DesignKit
import SwiftUI

/// The six example widgets on the intro and the demo, drawn as in the approved
/// design. Pictures, not live widgets: fixed text, fixed sizes, and the same in
/// light and dark mode, like a photo of a Home Screen.
struct SillShowcaseWidget: View {
    enum Kind { case moon, kyoto, air, mountain, focus, nextClass }

    let kind: Kind
    var side: CGFloat = Self.base

    static let base: CGFloat = 170

    var body: some View {
        content
            .frame(width: Self.base, height: Self.base)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            // One flat picture first, or the words get a shadow of their own.
            .compositingGroup()
            .shadow(color: Color(hex: 0x0F172A).opacity(0.22), radius: 10, x: 0, y: 8)
            .scaleEffect(side / Self.base)
            .frame(width: side, height: side)
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .moon: moon
        case .kyoto: kyoto
        case .air: air
        case .mountain: mountain
        case .focus: focus
        case .nextClass: nextClass
        }
    }

    private func text(_ string: String, _ size: CGFloat, _ weight: Font.Weight) -> some View {
        Text(verbatim: string).font(.system(size: size, weight: weight)).lineLimit(1)
    }

    private func card<Content: View>(
        _ alignment: Alignment, @ViewBuilder _ content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }

    private var moon: some View {
        card(.bottomLeading) {
            text("Moon tonight", 14, .semibold)
            text("78% lit", 30, .bold)
            text("Rises 9:42 PM", 14, .medium).opacity(0.72)
        }
        .foregroundStyle(.white)
        .background(alignment: .topTrailing) {
            Circle()
                .fill(RadialGradient(
                    colors: [Color(hex: 0xF1F1EE), Color(hex: 0xC9C9C4), Color(hex: 0x7B7C80)],
                    center: UnitPoint(x: 0.38, y: 0.38), startRadius: 0, endRadius: 56
                ))
                .frame(width: 92, height: 92)
                .offset(x: 12, y: -10)
        }
        .background(Color(hex: 0x0C1424))
    }

    private var kyoto: some View {
        card(.topLeading) {
            text("Kyoto", 18, .bold)
            text("12", 60, .bold).frame(height: 62)
            text("days to go", 15, .semibold)
        }
        .foregroundStyle(Color(hex: 0x4A1230))
        .background {
            ZStack(alignment: .topTrailing) {
                gradient(0xFDEAEA, 0xF8C6C8)
                Circle().fill(Color(hex: 0xE2412F)).frame(width: 48, height: 48).padding([.top, .trailing], 17)
                Hills(points: [0.82, 0.76, 0.78, 0.66]).fill(Color(hex: 0xDC8F9F))
                Hills(points: [0.94, 0.90, 0.87, 0.81]).fill(Color(hex: 0x9C4763))
            }
        }
    }

    private var air: some View {
        card(.topLeading) {
            text("Air quality", 14, .bold)
            text("24", 50, .bold).frame(height: 52).padding(.top, 8)
            text("Good", 17, .bold)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Color(hex: 0x30A85A)
                Color(hex: 0xF2D34A)
                Color(hex: 0xF2A03A)
                Color(hex: 0xEF6A5F)
            }
            .frame(height: 10)
            .clipShape(Capsule())
            .overlay(alignment: .leading) {
                Circle().fill(.white).frame(width: 8, height: 8).padding(.leading, 10)
            }
        }
        .foregroundStyle(Color(hex: 0x0F5A2A))
        .background(Color(hex: 0xD8F1DC))
    }

    private var mountain: some View {
        card(.topLeading) {
            text("Mount Tam", 15, .bold)
            text("48°", 46, .bold).frame(height: 48).padding(.top, 10)
            text("Clear", 15, .semibold)
            Spacer(minLength: 0)
            text("Sunrise 6:42 AM", 12, .semibold)
        }
        .foregroundStyle(Color(hex: 0x0D1B3A))
        .background {
            ZStack(alignment: .topTrailing) {
                gradient(0x9DBDF8, 0xF3DCC6)
                Circle().fill(Color(hex: 0xFFD25A)).frame(width: 26, height: 26)
                    .background { Circle().fill(Color(hex: 0xFFD25A).opacity(0.28)).padding(-7) }
                    .padding([.top, .trailing], 18)
                Hills(points: [0.79, 0.68, 0.70, 0.72]).fill(Color(hex: 0x788ED6).opacity(0.42))
                Hills(points: [0.88, 0.82, 0.84, 0.80]).fill(Color(hex: 0x6076C4).opacity(0.55))
            }
        }
    }

    private var focus: some View {
        card(.topLeading) {
            text("Focus", 15, .bold)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                text("42", 40, .bold)
                text("min", 24, .bold)
            }
        }
        .foregroundStyle(.white)
        .overlay(alignment: .topTrailing) {
            ZStack {
                Circle().stroke(.white.opacity(0.22), lineWidth: 5)
                Circle().trim(from: 0, to: 0.7)
                    .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 48, height: 48)
            .padding(18)
        }
        .background(Color(hex: 0x1D43E6))
    }

    private var nextClass: some View {
        card(.topLeading) {
            text("Next class", 14, .semibold)
            Spacer(minLength: 0)
            text("Chemistry", 23, .bold)
            text("8:30 AM", 18, .bold).foregroundStyle(Color(hex: 0xE8620C))
            text("Room 214", 14, .medium).padding(.top, 2)
        }
        .foregroundStyle(Color(hex: 0x111111))
        .background {
            LinearGradient(
                stops: [
                    .init(color: .white, location: 0.38),
                    .init(color: Color(hex: 0xFDE2CC), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        }
    }

    private func gradient(_ top: UInt32, _ bottom: UInt32) -> some View {
        LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .top, endPoint: .bottom)
    }
}

/// A soft ridge line. `points` are heights from the top, left to right.
private struct Hills: Shape {
    let points: [CGFloat]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }
        let step = rect.width / CGFloat(points.count - 1)
        func point(_ index: Int) -> CGPoint {
            CGPoint(x: rect.minX + CGFloat(index) * step, y: rect.minY + points[index] * rect.height)
        }
        path.move(to: point(0))
        for index in 1..<points.count {
            let (from, to) = (point(index - 1), point(index))
            path.addCurve(
                to: to,
                control1: CGPoint(x: from.x + step / 2, y: from.y),
                control2: CGPoint(x: to.x - step / 2, y: to.y)
            )
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Two columns of widgets drifting past each other. Constant, slow, and still
/// under Reduce Motion.
struct SillShowcaseColumns: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drifting = false

    private static let gap: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            let side = max(1, (proxy.size.width - Self.gap * 3) / 2)
            // One full set of three. Moving by exactly this much loops unseen.
            let period = (side + Self.gap) * 3
            HStack(alignment: .top, spacing: Self.gap) {
                column([.moon, .kyoto, .air], side: side)
                    .offset(y: -60 - (drifting ? period : 0))
                    .animation(drift(40), value: drifting)
                column([.mountain, .focus, .nextClass], side: side)
                    .offset(y: -20 - (drifting ? 0 : period))
                    .animation(drift(46), value: drifting)
            }
            .padding(.horizontal, Self.gap)
        }
        .clipped()
        .onAppear { drifting = !reduceMotion }
        .onChange(of: reduceMotion) { _, reduced in drifting = !reduced }
        // Hiding alone still left every word readable on an iPhone.
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(true)
    }

    private func drift(_ seconds: Double) -> Animation? {
        reduceMotion ? nil : .linear(duration: seconds).repeatForever(autoreverses: false)
    }

    private func column(_ kinds: [SillShowcaseWidget.Kind], side: CGFloat) -> some View {
        VStack(spacing: Self.gap) {
            ForEach(0..<(kinds.count * 3), id: \.self) { index in
                SillShowcaseWidget(kind: kinds[index % kinds.count], side: side)
            }
        }
        // One flat picture per column, so the drift only moves a layer. The
        // padding keeps the shadows inside it.
        .padding(20)
        .drawingGroup()
        .padding(-20)
    }
}

/// Three sentences and the widgets they make, one after the other.
struct SillShowcaseDemo: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var index = 0
    @State private var showsSentence = true
    @State private var showsWidget = true

    private static let pairs: [(String, SillShowcaseWidget.Kind)] = [
        ("My next class, with the room", .nextClass),
        ("The moon tonight", .moon),
        ("Air quality before a run", .air),
    ]

    var body: some View {
        VStack(spacing: 50) {
            Text(Self.pairs[index].0)
                .font(theme.body(size: 17))
                .foregroundStyle(theme.text)
                .padding(.horizontal, 15)
                .padding(.vertical, 10)
                .background(SillTheme().chatFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .opacity(showsSentence ? 1 : 0)
                .offset(y: showsSentence ? 0 : 12)
                .frame(maxWidth: .infinity, alignment: .trailing)
            SillShowcaseWidget(kind: Self.pairs[index].1, side: 255)
                .opacity(showsWidget ? 1 : 0)
                .scaleEffect(showsWidget ? 1 : 0.92)
                .blur(radius: showsWidget ? 0 : 10)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example: My next class, with the room. Sill makes a widget with Chemistry, 8:30 AM, Room 214.")
        .task(id: reduceMotion) { await play() }
    }

    /// The first pair is on screen from the start and stays under Reduce Motion.
    private func play() async {
        index = 0
        showsSentence = true
        showsWidget = true
        guard !reduceMotion else { return }
        do {
            try await Task.sleep(for: .seconds(2.6))
            while true {
                withAnimation(Motion.out(Motion.Duration.standard, reduceMotion: false)) {
                    showsSentence = false
                    showsWidget = false
                }
                try await Task.sleep(for: .seconds(0.3))
                index = (index + 1) % Self.pairs.count
                withAnimation(Motion.out(0.3, reduceMotion: false)) { showsSentence = true }
                // A beat, as if Sill were building it.
                try await Task.sleep(for: .seconds(0.6))
                withAnimation(Motion.out(0.5, reduceMotion: false)) { showsWidget = true }
                try await Task.sleep(for: .seconds(2.6))
            }
        } catch {
            // The screen went away.
        }
    }
}
