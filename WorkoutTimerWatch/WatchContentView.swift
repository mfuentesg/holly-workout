import SwiftUI

/// Ring design: on the setup screen two arcs share one ring (work and rest, in
/// proportion); during a session the ring drains with the phase. Positions are
/// in the points of a 40 mm screen and scale up on larger watches.
struct WatchContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) private var dimmed
    @State private var timer = WatchIntervalTimer.shared
    @AppStorage("workSeconds") private var work = 45
    @AppStorage("restSeconds") private var rest = 15
    @AppStorage(Theme.key) private var themeID = "volt"

    private enum Field { case work, rest }
    /// The arc the crown and − / + change; work to begin with, so the ring reads as editable.
    @State private var selected = Field.work
    @State private var crown = 45.0
    @State private var pickingTheme = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var theme: Theme { Theme.named(themeID) }
    private var isPaused: Bool { timer.isActive && !timer.isRunning }
    private var isWork: Bool { timer.phase == .work }
    private var tint: Color { isWork ? theme.work : theme.rest }

    private static let size = CGSize(width: 162, height: 197)
    /// Shared by setup and session, so both screens read the same.
    private static let ring: CGFloat = 11
    private static let grey = Color(red: 0.17, green: 0.17, blue: 0.18)

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / Self.size.width, geo.size.height / Self.size.height)
            ZStack {
                if timer.isActive { session } else { setup }
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .scaleEffect(scale)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .ignoresSafeArea()
        .task { await timer.restoreIfNeeded() }
        .onChange(of: scenePhase) { if scenePhase == .active { Connectivity.shared.reconcile() } }
    }

    // MARK: Setup

    private func value(_ field: Field) -> Int { field == .work ? work : rest }
    private func color(_ field: Field) -> Color { field == .work ? theme.work : theme.rest }

    private func set(_ field: Field, to seconds: Int) {
        let clamped = min(300, max(5, seconds))
        if field == .work { work = clamped } else { rest = clamped }
    }

    private func select(_ field: Field) {
        selected = field
        crown = Double(value(field))
    }

    private func adjust(_ delta: Int) {
        set(selected, to: value(selected) + delta)
        select(selected)
    }

    private func begin() {
        timer.workSeconds = work
        timer.restSeconds = rest
        Task { await timer.begin() }
    }

    /// Share of the ring for work, kept away from the ends so both arcs stay tappable.
    private var workShare: Double { min(0.91, max(0.09, Double(work) / Double(work + rest))) }

    private var setup: some View {
        let center = CGPoint(x: 81, y: 89)
        return ZStack {
            // Touch and hold anywhere outside the buttons to change the theme.
            Color.clear
                .contentShape(Rectangle())
                .onLongPressGesture { pickingTheme = true }

            arc(from: 0, share: workShare, field: .work)
            arc(from: workShare, share: 1 - workShare, field: .rest)

            duration(value(selected), big: 62, mid: 50, small: 42)
                .foregroundStyle(.white)
                .position(x: 81, y: 81)
            label(selected == .work ? "WORK" : "REST", size: 19, color: color(selected))
                .position(x: 81, y: 115)

            // A wide band around the stroke picks an arc; the time switches between the two.
            Color.clear
                .frame(width: 140, height: 122)
                .contentShape(Rectangle())
                .onTapGesture { point in
                    let dx = point.x - 70, dy = point.y - 61
                    guard hypot(dx, dy) >= 40 else { return select(selected == .work ? .rest : .work) }
                    var turn = atan2(dx, -dy) / (2 * .pi)
                    if turn < 0 { turn += 1 }
                    select(turn < workShare ? .work : .rest)
                }
                .onLongPressGesture { pickingTheme = true }
                .position(center)

            round("minus", at: CGPoint(x: 27, y: 176)) { adjust(-5) }
                .buttonRepeatBehavior(.enabled)
            Button(action: begin) {
                Image(systemName: "play.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.black)
                    .frame(width: 50, height: 34)
                    .background(theme.work, in: Capsule())
            }
            .buttonStyle(.plain)
            .primaryGesture()
            .position(x: 81, y: 176)
            round("plus", at: CGPoint(x: 135, y: 176)) { adjust(5) }
                .buttonRepeatBehavior(.enabled)
        }
        .focusable()
        .digitalCrownRotation($crown, from: 5, through: 300, by: 5, sensitivity: .low,
                              isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: crown) {
            let seconds = Int((crown / 5).rounded()) * 5
            guard seconds != value(selected) else { return }
            set(selected, to: seconds)
        }
        .onAppear { crown = Double(value(selected)) }
        .sheet(isPresented: $pickingTheme) { WatchThemePicker(current: theme.id) }
        .accessibilityRepresentation {
            VStack {
                adjustable("Work duration", .work)
                adjustable("Rest duration", .rest)
                Button("Theme") { pickingTheme = true }
                Button("Start", action: begin)
            }
        }
    }

    private func arc(from: Double, share: Double, field: Field) -> some View {
        let gap = 9.0 / 360
        return Circle()
            .trim(from: from + gap, to: max(from + gap + 0.005, from + share - gap))
            .stroke(selected == field ? color(field) : field == .work ? theme.workDim : theme.restDim,
                    style: StrokeStyle(lineWidth: Self.ring, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .frame(width: 112, height: 112)
            .position(x: 81, y: 89)
    }

    private func adjustable(_ name: String, _ field: Field) -> some View {
        Text(name)
            .accessibilityValue("\(value(field)) seconds")
            .accessibilityAdjustableAction { set(field, to: value(field) + ($0 == .increment ? 5 : -5)) }
    }

    // MARK: Session

    /// Ring, rest disc, time and phase name, all from the same instant.
    private func dial(left: Double) -> some View {
        let alerting = !isPaused && left <= 3
        let pulse = alerting && !dimmed && !reduceMotion ? Theme.pulse(left) : 0
        let color = isPaused ? Color(red: 0.56, green: 0.56, blue: 0.58) : alerting ? theme.alert : tint
        let dim = alerting ? theme.alertDim : isWork ? theme.workDim : theme.restDim
        let line = Self.ring + 3 * pulse
        let seconds = Int(left.rounded(.up))
        let shown = isPaused ? seconds : max(1, seconds)
        return ZStack {
            if !isWork && !isPaused && !dimmed {
                Circle().fill(dim)
                    .frame(width: 111, height: 111)
                    .position(x: 81, y: 104)
            }
            ZStack {
                Circle().stroke(isPaused ? Self.grey : dim, lineWidth: line)
                // The arc is tiny by now, so the whole ring flashes with it.
                if alerting && !dimmed {
                    Circle().stroke(color.opacity(reduceMotion ? 0.35 : 0.7 * pulse), lineWidth: line)
                }
                Circle()
                    .trim(from: 0, to: max(0, min(1, left / timer.phaseDuration)))
                    .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 130, height: 130)
            .position(x: 81, y: 104)

            ZStack {
                duration(shown, of: timer.phaseDuration, big: 76, mid: 62, small: 62)
                    .foregroundStyle(.white)
                    .scaleEffect(1 + 0.1 * pulse)
                    .position(x: 81, y: 92)
                label(isPaused ? "PAUSED" : timer.phase.title, size: 19,
                      color: isPaused ? Color(white: 0.78) : color)
                    .position(x: 81, y: 140)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(isPaused ? "Paused" : timer.phase.title.capitalized), \(shown) seconds remaining")
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private var session: some View {
        ZStack {
            // Redrawn every frame: the ring glides and the last seconds pulse in step.
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isPaused || dimmed)) { context in
                dial(left: dimmed ? timer.remaining : timer.remaining(at: context.date))
            }

            label("ROUND \(timer.round)", size: 17, color: .white)
                .frame(width: 80, alignment: .leading)
                .position(x: 54, y: 17)
                .accessibilityLabel("Round \(timer.round)")

            if !dimmed {
                if isPaused {
                    corner("xmark", at: CGPoint(x: 22, y: 175), background: Color(white: 0.29), foreground: .white) { timer.end() }
                        .accessibilityLabel("End workout")
                    corner("play.fill", at: CGPoint(x: 140, y: 175), background: tint, foreground: .black) { timer.toggle() }
                        .accessibilityLabel("Resume")
                        .primaryGesture()
                } else {
                    corner("pause.fill", at: CGPoint(x: 140, y: 175), background: tint, foreground: .black) { timer.toggle() }
                        .accessibilityLabel("Pause")
                }
            }
        }
    }

    // MARK: Pieces

    /// Barlow Condensed (bundled, OFL): the watch font has no condensed width.
    private func lettering(_ size: CGFloat) -> Font {
        Font.custom("BarlowCondensed-Bold", fixedSize: size).monospacedDigit()
    }

    /// From 100 s on, minutes read large and seconds smaller.
    private func duration(_ seconds: Int, of phase: Double? = nil, big: CGFloat, mid: CGFloat, small: CGFloat) -> some View {
        let long = (phase ?? Double(seconds)) >= 100
        let size = !long ? big : seconds >= 600 ? small : mid
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            if long {
                Text("\(seconds / 60)").font(lettering(size))
                Text(String(format: ":%02d", seconds % 60)).font(lettering(size * 0.66)).opacity(0.75)
            } else {
                Text("\(seconds)").font(lettering(size))
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    private func label(_ text: String, size: CGFloat, color: Color) -> some View {
        Text(text)
            .font(lettering(size))
            .kerning(1)
            .foregroundStyle(color)
            .lineLimit(1)
    }

    private func round(_ icon: String, at point: CGPoint, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 34, height: 34)
                .background(Self.grey, in: Circle())
                .frame(width: 40, height: 40) // touch area stays comfortable
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(point)
    }

    /// Small on screen, with a larger touch area.
    private func corner(_ icon: String, at point: CGPoint, background: Color, foreground: Color,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(foreground)
                .frame(width: 36, height: 36)
                .background(background, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(point)
    }
}

/// A carousel of previews, like choosing a watch face: swipe or turn the crown,
/// then tap one to use it.
private struct WatchThemePicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var shown: String
    @State private var crown: Double
    @FocusState private var focused: Bool

    init(current: String) {
        _shown = State(initialValue: current)
        _crown = State(initialValue: Double(Self.index(current)))
    }

    private static func index(_ id: String) -> Int { Theme.all.firstIndex { $0.id == id } ?? 0 }

    var body: some View {
        TabView(selection: $shown) {
            ForEach(Theme.all) { theme in
                Button {
                    Connectivity.shared.chooseTheme(theme.id)
                    dismiss()
                } label: {
                    VStack(spacing: 6) {
                        ThemeDial(theme: theme) { .custom("BarlowCondensed-Bold", fixedSize: $0) }
                            .frame(width: 112, height: 112)
                        HStack(spacing: 8) {
                            Circle().fill(theme.work).frame(width: 10, height: 10)
                            Text(theme.name)
                                .font(.custom("BarlowCondensed-Bold", fixedSize: 20))
                            Circle().fill(theme.rest).frame(width: 10, height: 10)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Use \(theme.name) theme")
                .tag(theme.id)
            }
        }
        .tabViewStyle(.page)
        .focusable()
        .focused($focused)
        .digitalCrownRotation($crown, from: 0, through: Double(Theme.all.count - 1), by: 1,
                              sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: crown) {
            let id = Theme.all[min(Theme.all.count - 1, max(0, Int(crown.rounded())))].id
            if id != shown { withAnimation { shown = id } }
        }
        .onChange(of: shown) {
            // Keep the crown in step after a swipe.
            if Int(crown.rounded()) != Self.index(shown) { crown = Double(Self.index(shown)) }
        }
        .onAppear { focused = true }
    }
}

private extension View {
    /// Double tap (pinch) triggers this button, where the watch supports it.
    @ViewBuilder func primaryGesture() -> some View {
        if #available(watchOS 11, *) {
            handGestureShortcut(.primaryAction)
        } else {
            self
        }
    }
}
