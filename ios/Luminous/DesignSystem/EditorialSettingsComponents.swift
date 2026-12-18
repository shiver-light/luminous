import SwiftUI
import UIKit

/// Re-enables the native interactive pop gesture when the system navigation bar is hidden.
private struct InteractivePopGestureEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        PopGestureController()
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}

    private final class PopGestureController: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            navigationController?.interactivePopGestureRecognizer?.isEnabled = true
            navigationController?.interactivePopGestureRecognizer?.delegate = nil
        }
    }
}

extension View {
    func editorialNavigationBarHidden() -> some View {
        toolbar(.hidden, for: .navigationBar)
            .background(InteractivePopGestureEnabler().frame(width: 0, height: 0))
    }
}

struct EditorialPageHeader: View {
    let eyebrow: String
    let title: String?
    let subtitle: String?
    var backLabel: String = "返回"

    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 34
    @ScaledMetric(relativeTo: .caption2) private var eyebrowSize: CGFloat = 10.5

    init(eyebrow: String, title: String? = nil, subtitle: String? = nil, backLabel: String = "返回") {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.backLabel = backLabel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: LuminousSpacing.small) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(LuminousTheme.ink)
                        .frame(width: 44, height: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(backLabel)
                .accessibilityIdentifier("editorialBackButton")

                Spacer(minLength: LuminousSpacing.small)

                Text(eyebrow)
                    .font(.system(size: min(eyebrowSize, 13), weight: .medium))
                    .tracking(1.2)
                    .foregroundStyle(LuminousTheme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityHidden(true)
            }
            .padding(.bottom, title == nil ? 0 : LuminousSpacing.medium)

            if let title {
                Text(title)
                    .font(.system(size: titleSize, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }

            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(LuminousTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, LuminousSpacing.small)
            }
        }
    }
}

struct EditorialSectionHeader: View {
    let number: String
    let englishTitle: String
    let accessibilityTitle: String

    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11

    var body: some View {
        HStack(spacing: LuminousSpacing.small) {
            Text("\(number) / \(englishTitle)")
                .font(.system(size: min(labelSize, 14), weight: .medium))
                .tracking(1.2)
                .foregroundStyle(LuminousTheme.muted)
                .lineLimit(1)
            SettingsDivider(subtle: false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityAddTraits(.isHeader)
    }
}

struct EditorialSettingsSection<Content: View>: View {
    let number: String
    let englishTitle: String
    let accessibilityTitle: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                number: number,
                englishTitle: englishTitle,
                accessibilityTitle: accessibilityTitle
            )
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
        }
    }
}

struct SettingsDivider: View {
    var subtle: Bool = true

    var body: some View {
        Rectangle()
            .fill(subtle ? LuminousTheme.subtleDivider.opacity(0.65) : LuminousTheme.divider.opacity(0.85))
            .frame(height: subtle ? 0.5 : 0.75)
            .accessibilityHidden(true)
    }
}

struct SettingsNavigationRow: View {
    let title: String
    var subtitle: String? = nil
    var trailingValue: String? = nil
    var symbol: String = "chevron.right"
    var trailingValueIsSecondary: Bool = true
    var isMonospacedValue: Bool = false

    @ScaledMetric(relativeTo: .title3) private var monospacedValueSize: CGFloat = 21

    var body: some View {
        HStack(alignment: .center, spacing: LuminousSpacing.medium) {
            VStack(alignment: .leading, spacing: 4.5) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(LuminousTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(LuminousTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: LuminousSpacing.small)

            HStack(spacing: LuminousSpacing.small) {
                if let trailingValue {
                    Text(trailingValue)
                        .font(isMonospacedValue
                              ? .system(size: monospacedValueSize, weight: .regular).monospacedDigit()
                              : .subheadline.monospacedDigit())
                        .foregroundStyle(isMonospacedValue || !trailingValueIsSecondary ? LuminousTheme.ink : LuminousTheme.muted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: 160, alignment: .trailing)
                }
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(LuminousTheme.muted.opacity(0.85))
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, subtitle == nil ? 12 : 14)
        .frame(maxWidth: .infinity, minHeight: subtitle == nil ? 54 : 70, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct SettingsToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4.5) {
            HStack(alignment: .center, spacing: LuminousSpacing.medium) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(LuminousTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: LuminousSpacing.small)
                Toggle(title, isOn: $isOn)
                    .labelsHidden()
                    .tint(LuminousTheme.toggleOn)
                    .accessibilityLabel(title)
            }

            if let subtitle {
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(LuminousTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, 56)
            }
        }
        .padding(.vertical, subtitle == nil ? 10 : 12)
        .frame(maxWidth: .infinity, minHeight: subtitle == nil ? 54 : 70, alignment: .leading)
    }
}

struct SettingsValueRow: View {
    let title: String
    let value: String
    var subtitle: String? = nil

    var body: some View {
        HStack(alignment: .center, spacing: LuminousSpacing.medium) {
            VStack(alignment: .leading, spacing: 4.5) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(LuminousTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(LuminousTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: LuminousSpacing.small)
            Text(value)
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(LuminousTheme.muted)
        }
        .padding(.vertical, subtitle == nil ? 12 : 14)
        .frame(maxWidth: .infinity, minHeight: subtitle == nil ? 54 : 70, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct SettingsActionRow: View {
    let title: String
    var subtitle: String? = nil
    var symbol: String? = "chevron.right"
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: LuminousSpacing.medium) {
                VStack(alignment: .leading, spacing: 4.5) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(LuminousTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle {
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(LuminousTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: LuminousSpacing.small)
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(LuminousTheme.muted.opacity(0.85))
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, subtitle == nil ? 12 : 14)
            .frame(maxWidth: .infinity, minHeight: subtitle == nil ? 54 : 70, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SettingsSelectionRow: View {
    let title: String
    var subtitle: String? = nil
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: LuminousSpacing.medium) {
                VStack(alignment: .leading, spacing: 4.5) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(LuminousTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(LuminousTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: LuminousSpacing.small)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(LuminousTheme.forest)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, subtitle == nil ? 12 : 14)
            .frame(maxWidth: .infinity, minHeight: subtitle == nil ? 54 : 70, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

struct EditorialFooter: View {
    @ScaledMetric(relativeTo: .subheadline) private var brandSize: CGFloat = 15
    @ScaledMetric(relativeTo: .caption2) private var taglineSize: CGFloat = 10

    var body: some View {
        VStack(spacing: LuminousSpacing.unit) {
            Text("Luminous.")
                .font(.system(size: brandSize, weight: .regular, design: .serif))
                .foregroundStyle(LuminousTheme.ink)
            Text("ONE DAY. ONE FRAME.")
                .font(.system(size: min(taglineSize, 13), weight: .medium))
                .tracking(1.4)
                .foregroundStyle(LuminousTheme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, LuminousSpacing.small)
        .padding(.bottom, LuminousSpacing.large)
        .accessibilityElement(children: .combine)
    }
}
