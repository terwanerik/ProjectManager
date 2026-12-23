import SwiftUI

/// The menu bar icon: the usage ring once usage is known, else the app
/// glyph.
public struct MenuBarLabel<Model: MenuBarViewModel>: View {
    private let viewModel: Model

    public init(viewModel: Model) {
        self.viewModel = viewModel
    }

    public var body: some View {
        icon.accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var icon: some View {
        if let fraction = viewModel.usageFraction {
            Image(
                nsImage: UsageRingImage.image(
                    fraction: fraction,
                    limit: viewModel.limitFraction,
                    isOver: viewModel.isOverLimit
                )
            )
        } else {
            Image(glyph: .app)
        }
    }

    private var accessibilityText: String {
        let name = String(
            localized: "Shell.MenuBar.Label",
            defaultValue: "Project Manager"
        )
        guard let fraction = viewModel.usageFraction else { return name }
        let percentText = fraction.formatted(.percent)
        return String(
            localized: "Shell.MenuBar.LabelUsage",
            defaultValue: "Project Manager, \(percentText) of Claude usage"
        )
    }
}

#Preview("No usage") {
    MenuBarLabel(viewModel: MockMenuBarViewModel())
        .padding(Padding.m)
}

#Preview("Usage") {
    HStack(spacing: Padding.m) {
        MenuBarLabel(viewModel: MockMenuBarViewModel(usageFraction: 0.5))
        MenuBarLabel(
            viewModel: MockMenuBarViewModel(
                usageFraction: 0.86,
                isOverLimit: true
            )
        )
    }
    .padding(Padding.m)
}

#Preview("Usage, dark") {
    MenuBarLabel(viewModel: MockMenuBarViewModel(usageFraction: 0.5))
        .padding(Padding.m)
        .background(Palette.windowBackground)
        .preferredColorScheme(.dark)
}
