import SwiftUI

/// A colour pair for work and rest, tuned on the watch first. Each pair stays within
/// neighbouring hues and differs in lightness. The main colours are
/// light enough to carry black text and to read as text on black. The dim ones are
/// for inactive arcs and tracks: plain transparency turns muddy on the watch.
struct Theme: Identifiable, Equatable {
    let id: String
    let name: String
    let work: Color
    let rest: Color
    let workDim: Color
    let restDim: Color

    /// UserDefaults keys. Either device can choose; the newest choice wins.
    static let key = "theme"
    static let stampKey = "theme.stamp"

    static let all: [Theme] = [
        Theme("volt", "Volt", (0.77, 0.97, 0.13), (0.12, 0.79, 0.49), (0.20, 0.27, 0.02), (0.00, 0.29, 0.17)),
        Theme("ocean", "Ocean", (0.20, 0.93, 0.90), (0.20, 0.63, 0.93), (0.00, 0.28, 0.27), (0.05, 0.25, 0.40)),
        Theme("classic", "Forest", (0.28, 0.88, 0.43), (0.66, 0.96, 0.83), (0.09, 0.29, 0.13), (0.13, 0.27, 0.21)),
        Theme("ember", "Ember", (1.00, 0.44, 0.19), (1.00, 0.77, 0.58), (0.38, 0.17, 0.08), (0.33, 0.21, 0.10)),
        Theme("tangerine", "Sunset", (1.00, 0.70, 0.21), (0.97, 0.34, 0.24), (0.33, 0.21, 0.00), (0.38, 0.16, 0.12)),
        Theme("neon", "Blossom", (1.00, 0.35, 0.58), (1.00, 0.73, 0.83), (0.38, 0.15, 0.23), (0.32, 0.20, 0.24)),
        Theme("ruby", "Ruby", (0.98, 0.25, 0.28), (1.00, 0.69, 0.64), (0.39, 0.16, 0.15), (0.34, 0.19, 0.17)),
        Theme("lagoon", "Sky", (0.48, 0.83, 1.00), (0.33, 0.54, 0.96), (0.04, 0.26, 0.35), (0.14, 0.23, 0.41)),
        Theme("mint", "Mint", (0.58, 0.98, 0.83), (0.21, 0.72, 0.77), (0.08, 0.28, 0.22), (0.01, 0.27, 0.30)),
        Theme("ice", "Mono", (1.00, 1.00, 1.00), (0.62, 0.68, 0.74), (0.25, 0.26, 0.28), (0.21, 0.24, 0.27)),
    ]

    /// Warm themes warn in ice cyan, where red would not stand out; the rest in red.
    private var isWarm: Bool { ["ember", "tangerine", "neon", "ruby"].contains(id) }
    /// The last seconds of a phase.
    var alert: Color { isWarm ? Color(red: 0.35, green: 0.90, blue: 1.00) : Color(red: 1.00, green: 0.27, blue: 0.23) }
    var alertDim: Color { isWarm ? Color(red: 0.00, green: 0.27, blue: 0.33) : Color(red: 0.36, green: 0.09, blue: 0.07) }

    /// Strength of the beat at a moment of the last seconds: quick rise, soft fall, then still.
    static func pulse(_ left: Double) -> Double {
        let p = left.rounded(.up) - left
        return p < 0.08 ? p / 0.08 : pow(1 - min(1, (p - 0.08) / 0.52), 2)
    }

    static func named(_ id: String) -> Theme { all.first { $0.id == id } ?? all[0] }
    static var current: Theme { named(UserDefaults.standard.string(forKey: key) ?? "") }

    private typealias RGB = (Double, Double, Double)

    private init(_ id: String, _ name: String, _ work: RGB, _ rest: RGB, _ workDim: RGB, _ restDim: RGB) {
        func color(_ c: RGB) -> Color {
            #if os(watchOS)
            // The watch panel looks flatter than the iPhone's: push every channel
            // away from the brightest one. Hue and brightness stay; greys barely move.
            let top = max(c.0, c.1, c.2)
            func vivid(_ v: Double) -> Double { max(0, top - (top - v) * 1.3) }
            return Color(red: vivid(c.0), green: vivid(c.1), blue: vivid(c.2))
            #else
            return Color(red: c.0, green: c.1, blue: c.2)
            #endif
        }
        self.id = id
        self.name = name
        self.work = color(work)
        self.rest = color(rest)
        self.workDim = color(workDim)
        self.restDim = color(restDim)
    }
}

/// The setup dial exactly as the app draws it, for the theme previews.
struct ThemeDial: View {
    let theme: Theme
    /// Lettering at a given size; each platform passes its own.
    let font: (CGFloat) -> Font

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            let style = StrokeStyle(lineWidth: d * 0.09, lineCap: .round)
            ZStack {
                Circle().trim(from: 0.025, to: 0.725).stroke(theme.work, style: style).rotationEffect(.degrees(-90))
                Circle().trim(from: 0.775, to: 0.975).stroke(theme.restDim, style: style).rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("45").font(font(d * 0.42)).foregroundStyle(.white)
                    Text("WORK").font(font(d * 0.14)).foregroundStyle(theme.work)
                }
            }
            .padding(d * 0.045)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
