import SwiftUI

/// Same ring design as the watch: on setup, work and rest share one ring as two
/// arcs; during a session the ring drains around the countdown.
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var timer = IntervalTimer.shared
    @AppStorage("workSeconds") private var work = 45
    @AppStorage("restSeconds") private var rest = 15
    @AppStorage(Theme.key) private var themeID = "volt"
    @State private var pickingTheme = false

    private enum Field { case work, rest }
    /// The duration that − and + change.
    @State private var selected = Field.work

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var theme: Theme { Theme.named(themeID) }
    private var isPaused: Bool { timer.hasStarted && !timer.isRunning }
    private var tint: Color { isPaused ? Color(white: 0.56) : timer.phase == .work ? theme.work : theme.rest }
    private static let grey = Color(white: 0.17)

    var body: some View {
        VStack(spacing: 20) {
            header
            if timer.hasStarted {
                session
                sessionControls
            } else {
                setup
                chips
                setupControls
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onAppear { sync() }
        .onChange(of: scenePhase) { if scenePhase == .active { Connectivity.shared.reconcile() } }
        .onChange(of: work) { sync() }
        .onChange(of: rest) { sync() }
        .onChange(of: themeID) { timer.themeChanged() }
        .sheet(isPresented: $pickingTheme) {
            ThemePicker(selection: Binding(get: { theme.id }, set: { Connectivity.shared.chooseTheme($0) }))
        }
    }

    private var header: some View {
        Text(timer.hasStarted ? "ROUND \(timer.round)" : "HOLLY WORKOUT")
            .font(condensed(24))
            .frame(maxWidth: .infinity)
            .overlay(alignment: .trailing) {
                Button { pickingTheme = true } label: {
                    Image(systemName: "paintpalette.fill").font(.title2).foregroundStyle(theme.work)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Theme")
            }
    }

    // MARK: Setup

    private func value(_ field: Field) -> Int { field == .work ? work : rest }
    private func color(_ field: Field) -> Color { field == .work ? theme.work : theme.rest }

    private func adjust(_ delta: Int) {
        let next = min(300, max(5, value(selected) + delta))
        if selected == .work { work = next } else { rest = next }
    }

    /// Share of the ring for work, kept away from the ends so both arcs stay tappable.
    private var workShare: Double { min(0.91, max(0.09, Double(work) / Double(work + rest))) }

    private var setup: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                arc(from: 0, share: workShare, field: .work, size: d)
                arc(from: workShare, share: 1 - workShare, field: .rest, size: d)
                VStack(spacing: 0) {
                    duration(value(selected), phase: value(selected), size: d * 0.38)
                    Text(selected == .work ? "WORK" : "REST")
                        .font(condensed(d * 0.1))
                        .kerning(1)
                        .foregroundStyle(color(selected))
                }
            }
            .frame(width: d, height: d)
            .contentShape(Circle())
            // The band around the stroke picks an arc; the time switches between the two.
            .onTapGesture { point in
                let dx = point.x - d / 2, dy = point.y - d / 2
                guard hypot(dx, dy) >= d * 0.32 else {
                    selected = selected == .work ? .rest : .work
                    return
                }
                var turn = atan2(dx, -dy) / (2 * .pi)
                if turn < 0 { turn += 1 }
                selected = turn < workShare ? .work : .rest
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }

    private func arc(from: Double, share: Double, field: Field, size: CGFloat) -> some View {
        let gap = 7.0 / 360
        let line = size * 0.085
        return Circle()
            .trim(from: from + gap, to: max(from + gap + 0.005, from + share - gap))
            .stroke(selected == field ? color(field) : field == .work ? theme.workDim : theme.restDim,
                    style: StrokeStyle(lineWidth: line, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .padding(line / 2)
    }

    private var chips: some View {
        HStack(spacing: 12) {
            chip("WORK", .work)
            chip("REST", .rest)
        }
    }

    private func chip(_ name: String, _ field: Field) -> some View {
        Button { selected = field } label: {
            HStack {
                Text(name).foregroundStyle(color(field))
                Spacer()
                Text("\(value(field))s").monospacedDigit()
            }
            .font(condensed(24))
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Self.grey.opacity(selected == field ? 1 : 0.5), in: Capsule())
            .overlay(Capsule().stroke(color(field), lineWidth: selected == field ? 2 : 0))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name.capitalized) duration")
        .accessibilityValue("\(value(field)) seconds")
        .accessibilityAddTraits(selected == field ? [.isButton, .isSelected] : .isButton)
        .accessibilityAdjustableAction { direction in
            selected = field
            adjust(direction == .increment ? 5 : -5)
        }
    }

    private var setupControls: some View {
        HStack(spacing: 16) {
            circle("minus", label: "Less") { adjust(-5) }
                .buttonRepeatBehavior(.enabled)
            pill("play.fill", label: "Start", background: theme.work, foreground: .black) { timer.start() }
            circle("plus", label: "More") { adjust(5) }
                .buttonRepeatBehavior(.enabled)
        }
    }

    // MARK: Session

    private var session: some View {
        // Redrawn every frame: the ring glides and the last seconds pulse in step.
        TimelineView(.animation(paused: isPaused || scenePhase != .active)) { context in
            dial(left: timer.remaining(at: context.date))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(isPaused ? "Paused" : timer.phase.title.capitalized), round \(timer.round)")
        .accessibilityValue("\(Int(timer.remaining.rounded(.up))) seconds remaining")
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func dial(left: Double) -> some View {
        let alerting = !isPaused && left <= 3
        let pulse = alerting && !reduceMotion ? Theme.pulse(left) : 0
        let color = alerting ? theme.alert : tint
        let dim = alerting ? theme.alertDim : timer.phase == .work ? theme.workDim : theme.restDim
        let seconds = Int(left.rounded(.up))
        return GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                PulseView(remaining: left, duration: timer.phaseDuration, tint: color, dim: dim,
                          paused: isPaused, filled: timer.phase == .rest && !isPaused,
                          flash: alerting ? (reduceMotion ? 0.35 : 0.7 * pulse) : 0, pulse: pulse)
                VStack(spacing: 0) {
                    duration(isPaused ? seconds : max(1, seconds), phase: Int(timer.phaseDuration), size: d * 0.46)
                        .scaleEffect(1 + 0.1 * pulse)
                    Text(isPaused ? "PAUSED" : timer.phase.title)
                        .font(condensed(d * 0.11))
                        .kerning(1)
                        .foregroundStyle(isPaused ? Color(white: 0.78) : color)
                }
            }
            .frame(width: d, height: d)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var sessionControls: some View {
        HStack(spacing: 16) {
            pill("xmark", label: "End", background: Color(white: 0.29), foreground: .white, width: 80) { timer.reset() }
            if isPaused {
                pill("play.fill", label: "Resume", background: timer.phase == .work ? theme.work : theme.rest,
                     foreground: .black) { timer.toggle() }
            } else {
                pill("pause.fill", label: "Pause", background: tint, foreground: .black) { timer.toggle() }
            }
        }
    }

    // MARK: Pieces

    private func condensed(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold).width(.condensed)
    }

    /// From 100 s on, minutes read large and seconds smaller.
    private func duration(_ seconds: Int, phase: Int, size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if phase >= 100 {
                Text("\(seconds / 60)").font(condensed(size * 0.82).monospacedDigit())
                Text(String(format: ":%02d", seconds % 60)).font(condensed(size * 0.54).monospacedDigit()).opacity(0.75)
            } else {
                Text("\(seconds)").font(condensed(size).monospacedDigit())
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    private func pill(_ icon: String, label: String, background: Color, foreground: Color,
                      width: CGFloat? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: width == nil ? 30 : 24, weight: .bold)).foregroundStyle(foreground)
                .frame(maxWidth: width ?? .infinity, minHeight: 80)
                .background(background, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func circle(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 26, weight: .bold))
                .frame(width: 80, height: 80)
                .background(Self.grey, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label) \(selected == .work ? "work" : "rest")")
    }

    private func sync() {
        timer.workSeconds = work
        timer.restSeconds = rest
        timer.applySettings()
    }
}

#Preview { ContentView().preferredColorScheme(.dark) }
