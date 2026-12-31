import SwiftUI

/// The session dial: a thick ring that drains with the phase, its centre filled
/// during rest. Same drawing as the watch.
struct PulseView: View {
    let remaining: Double
    let duration: Double
    let tint: Color
    let dim: Color
    /// Grey track and no fill while paused.
    let paused: Bool
    let filled: Bool
    /// Last seconds: the whole ring flashes in `tint`, as strong as `flash`.
    var flash = 0.0
    var pulse = 0.0

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            let line = d * 0.085
            let drawn = line * (1 + 0.27 * pulse)
            ZStack {
                if filled {
                    Circle().fill(dim).padding(line * 1.4)
                }
                Circle().stroke(paused ? Color(white: 0.17) : dim, lineWidth: drawn)
                    .padding(line / 2)
                if flash > 0 {
                    Circle().stroke(tint.opacity(flash), lineWidth: drawn)
                        .padding(line / 2)
                }
                Circle().trim(from: 0, to: max(0, min(1, remaining / duration)))
                    .stroke(tint, style: StrokeStyle(lineWidth: drawn, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(line / 2)
            }
            .frame(width: d, height: d)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}
