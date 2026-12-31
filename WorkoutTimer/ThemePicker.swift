import SwiftUI

/// Swipe between watch previews, like choosing a watch face; the choice applies at once.
struct ThemePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: String

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Text("Theme").font(.title2.weight(.bold))
                Spacer()
                Button("Done") { dismiss() }.font(.headline)
            }
            .padding(.horizontal, 24)

            TabView(selection: $selection) {
                ForEach(Theme.all) { theme in
                    VStack(spacing: 16) {
                        preview(theme)
                        HStack(spacing: 10) {
                            Circle().fill(theme.work).frame(width: 14, height: 14)
                            Text(theme.name).font(.title3.weight(.semibold))
                            Circle().fill(theme.rest).frame(width: 14, height: 14)
                        }
                    }
                    .tag(theme.id)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(theme.name) theme")
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 14) {
                ForEach(Theme.all) { theme in
                    Button { withAnimation { selection = theme.id } } label: { swatch(theme) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(theme.name)
                        .accessibilityAddTraits(theme.id == selection ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.vertical, 20)
        .preferredColorScheme(.dark)
    }

    /// The watch's setup screen.
    private func preview(_ theme: Theme) -> some View {
        VStack(spacing: 10) {
            ThemeDial(theme: theme) { .system(size: $0, weight: .bold).width(.condensed) }
                .frame(width: 140, height: 140)
            HStack(spacing: 12) {
                button("minus", width: 34, fill: Color(white: 0.17), icon: .white)
                button("play.fill", width: 58, fill: theme.work, icon: .black)
                button("plus", width: 34, fill: Color(white: 0.17), icon: .white)
            }
        }
        .frame(width: 190, height: 232)
        .background(.black)
        .clipShape(RoundedRectangle(cornerRadius: 46))
        .overlay(RoundedRectangle(cornerRadius: 46).stroke(Color(white: 0.28), lineWidth: 6))
    }

    private func button(_ symbol: String, width: CGFloat, fill: Color, icon: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(icon)
            .frame(width: width, height: 34)
            .background(fill, in: Capsule())
    }

    private func swatch(_ theme: Theme) -> some View {
        HStack(spacing: 0) {
            theme.work
            theme.rest
        }
        .frame(width: 48, height: 48)
        .clipShape(Circle())
        .padding(4)
        .overlay(Circle().stroke(.white, lineWidth: theme.id == selection ? 3 : 0))
    }
}

#Preview { ThemePicker(selection: .constant("volt")) }
