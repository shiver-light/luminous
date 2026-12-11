import SwiftUI
import UIKit

struct FloatingTabBar: View {
    @Binding var selection: Int
    var onReselect: (Int) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppearanceStore.self) private var appearanceStore

    var body: some View {
        let appearance = appearanceStore.current
        let isDarkroom = appearance == .darkroom
        let isBotanical = appearance == .botanical
        let barBackground = isBotanical ? LuminousTheme.surface : (isDarkroom ? LuminousTheme.surface : LuminousTheme.paper)

        HStack(alignment: .center, spacing: LuminousSpacing.small) {
            tabButton("灵光", symbol: "sparkles", tag: 0, isDarkroom: isDarkroom)
            Button { select(1) } label: {
                Image(systemName: "camera.fill")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(isDarkroom ? LuminousTheme.forest : LuminousTheme.onPrimary)
                    .frame(width: 58, height: 58)
                    .background(isDarkroom ? LuminousTheme.surface : LuminousTheme.forest, in: Circle())
                    .overlay(
                        Circle().strokeBorder(
                            isDarkroom ? LuminousTheme.forest : LuminousTheme.paper.opacity(0.8),
                            lineWidth: isDarkroom ? 1.5 : 2
                        )
                    )
                    .scaleEffect(selection == 1 && !reduceMotion ? 1.06 : 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("快门")
            .accessibilityAddTraits(selection == 1 ? [.isSelected] : [])
            .frame(maxWidth: .infinity)
            tabButton("时光", symbol: "calendar", tag: 2, isDarkroom: isDarkroom)
        }
        .padding(.horizontal, LuminousSpacing.medium)
        .padding(.vertical, LuminousSpacing.small)
        .frame(maxWidth: 360)
        .background(barBackground, in: Capsule())
        .overlay(
            Capsule().strokeBorder(
                isBotanical ? LuminousTheme.divider.opacity(0.35) : LuminousTheme.divider,
                lineWidth: isBotanical ? 0.5 : 1
            )
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("floatingTabBar")
    }

    private func tabButton(_ title: String, symbol: String, tag: Int, isDarkroom: Bool) -> some View {
        Button { select(tag) } label: {
            VStack(spacing: LuminousSpacing.unit) {
                Image(systemName: symbol).font(.system(size: 19, weight: .regular))
                Text(title)
                    .font(LuminousTypography.eyebrow)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(
                selection == tag
                    ? (isDarkroom ? LuminousTheme.forest : LuminousTheme.ink)
                    : LuminousTheme.muted
            )
            .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selection == tag ? [.isSelected] : [])
    }

    private func select(_ tag: Int) {
        if selection == tag {
            UISelectionFeedbackGenerator().selectionChanged()
            onReselect(tag)
            return
        }
        UISelectionFeedbackGenerator().selectionChanged()
        if reduceMotion {
            selection = tag
        } else {
            withAnimation(.easeInOut(duration: 0.18)) { selection = tag }
        }
    }
}

struct NativeTabBarHider: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> TabBarHidingController {
        let controller = TabBarHidingController()
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = false
        return controller
    }

    func updateUIViewController(_ controller: TabBarHidingController, context: Context) {
        controller.hideSystemTabBar()
    }
}

final class TabBarHidingController: UIViewController {
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        hideSystemTabBar()
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        hideSystemTabBar()
    }

    func hideSystemTabBar() {
        var ancestor: UIViewController? = self
        while let current = ancestor {
            if let tabController = current as? UITabBarController {
                tabController.tabBar.isHidden = true
                return
            }
            ancestor = current.parent
        }
    }
}
