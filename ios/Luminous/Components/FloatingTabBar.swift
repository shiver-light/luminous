import SwiftUI
import UIKit

struct FloatingTabBar: View {
    @Binding var selection: Int
    var onReselect: (Int) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .center, spacing: LuminousSpacing.small) {
            tabButton("灵光", symbol: "sparkles", tag: 0)
            Button { select(1) } label: {
                Image(systemName: "camera.fill")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(LuminousTheme.paper)
                    .frame(width: 58, height: 58)
                    .background(LuminousTheme.forest, in: Circle())
                    .overlay(Circle().strokeBorder(LuminousTheme.paper.opacity(0.8), lineWidth: 2))
                    .scaleEffect(selection == 1 && !reduceMotion ? 1.06 : 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("快门")
            .accessibilityAddTraits(selection == 1 ? [.isSelected] : [])
            .frame(maxWidth: .infinity)
            tabButton("时光", symbol: "calendar", tag: 2)
        }
        .padding(.horizontal, LuminousSpacing.medium)
        .padding(.vertical, LuminousSpacing.small)
        .frame(maxWidth: 360)
        .background(LuminousTheme.paper, in: Capsule())
        .overlay(Capsule().strokeBorder(LuminousTheme.divider, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("floatingTabBar")
    }

    private func tabButton(_ title: String, symbol: String, tag: Int) -> some View {
        Button { select(tag) } label: {
            VStack(spacing: LuminousSpacing.unit) {
                Image(systemName: symbol).font(.system(size: 19, weight: .regular))
                Text(title)
                    .font(LuminousTypography.eyebrow)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(selection == tag ? LuminousTheme.ink : LuminousTheme.muted)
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
