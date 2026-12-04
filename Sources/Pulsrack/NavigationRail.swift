import SwiftUI

/// Every page, with its name, at the left edge of the window.
struct NavigationRail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Space.xs) {
            ForEach(SidebarItem.allCases) { item in
                entry(item.title, symbol: item.symbol, isOn: (model.sidebar ?? .kit) == item,
                      help: "\(item.title) (⌘\(String(item.shortcutKey.character).uppercased()))") { model.sidebar = item }
            }
            Spacer(minLength: Space.xs)
            entry("KI", symbol: "sparkles", isOn: model.showAICoPilot, help: "KI-Co-Pilot (⌘K)") {
                withAnimation(Motion.quick) { model.showAICoPilot.toggle() }
            }
            entry("Hell/Dunkel", symbol: "circle.lefthalf.filled", isOn: false, help: "Dunkelmodus umschalten (⇧⌘D)") {
                ThemeStore.shared.toggleDarkMode()
            }
        }
        .padding(Space.xs)
        .frame(width: 80)
        .frame(maxHeight: .infinity)
        .background(StudioSurface.cardHeader)
        .overlay(alignment: .trailing) {
            Rectangle().fill(StudioSurface.hairline).frame(width: 1)
        }
    }

    private func entry(_ title: String, symbol: String, isOn: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.body).frame(height: 20)
                Text(title).font(.studioSmall.weight(isOn ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 48)
            .background(RoundedRectangle(cornerRadius: Radius.sm).fill(isOn ? StudioSurface.tileDark : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(verbatim: help))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
