import SwiftUI

struct YearlyChromaView: View {
    let year: Int
    let entries: [String: ChromaSignature]
    let yearlyChroma: ChromaSignature?
    let daysCount: Int
    let todayKey: String
    let onSelectDayKey: (String) -> Void

    @State private var inspectedDayKey: String?
    private let rowTicks: Set<Int> = [1, 5, 10, 15, 20, 25, 31]

    var body: some View {
        VStack(alignment: .leading, spacing: LuminousSpacing.medium) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(year))
                    .font(.system(size: 32, weight: .light, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(LuminousTheme.ink)
                Text("IN COLOR")
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(1.4)
                    .foregroundStyle(LuminousTheme.muted)
            }

            GeometryReader { geo in
                let labelWidth: CGFloat = 22
                let spacing: CGFloat = 2
                let totalCols: CGFloat = 12
                let availableW = max(geo.size.width - labelWidth - spacing * totalCols, 120)
                let cellSize = max(floor(availableW / totalCols), 8)

                VStack(alignment: .leading, spacing: spacing) {
                    HStack(spacing: spacing) {
                        Color.clear.frame(width: labelWidth, height: 14)
                        ForEach(1...12, id: \.self) { m in
                            Text(String(format: "%02d", m))
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(LuminousTheme.muted)
                                .frame(width: cellSize, height: 14)
                        }
                    }

                    ForEach(1...31, id: \.self) { day in
                        HStack(spacing: spacing) {
                            Text(rowTicks.contains(day) ? String(format: "%02d", day) : "")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(LuminousTheme.muted)
                                .frame(width: labelWidth, height: cellSize, alignment: .leading)

                            ForEach(1...12, id: \.self) { month in
                                let key = String(format: "%04d-%02d-%02d", year, month, day)
                                if isValidDate(year: year, month: month, day: day) {
                                    let sig = key <= todayKey ? entries[key] : nil
                                    Button {
                                        if sig != nil {
                                            inspectedDayKey = key
                                        }
                                    } label: {
                                        Rectangle()
                                            .fill(sig?.swiftUIColor ?? LuminousTheme.surface.opacity(0.45))
                                            .frame(width: cellSize, height: cellSize)
                                            .overlay(
                                                Rectangle()
                                                    .strokeBorder(
                                                        inspectedDayKey == key ? LuminousTheme.ink : Color.clear,
                                                        lineWidth: 1
                                                    )
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(sig == nil)
                                    .accessibilityLabel(sig != nil ? "\(key)，\(sig!.colorNameZh)" : "\(key)，无记录")
                                } else {
                                    Color.clear.frame(width: cellSize, height: cellSize)
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: 31 * 18 + 20)

            if let inspectedDayKey, let sig = entries[inspectedDayKey] {
                Button {
                    onSelectDayKey(inspectedDayKey)
                } label: {
                    HStack(spacing: 12) {
                        Rectangle()
                            .fill(sig.swiftUIColor)
                            .frame(width: 28, height: 28)
                            .overlay(Rectangle().strokeBorder(LuminousTheme.divider.opacity(0.6), lineWidth: 0.5))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(inspectedDayKey.replacingOccurrences(of: "-", with: ".")) · \(sig.colorNameZh)")
                                .font(.subheadline)
                                .foregroundStyle(LuminousTheme.ink)
                            Text("\(sig.colorNameEn) · \(sig.representativeHex)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(LuminousTheme.muted)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 14))
                            .foregroundStyle(LuminousTheme.muted)
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }

            if let yearlyChroma, daysCount > 0 {
                Rectangle()
                    .fill(LuminousTheme.divider)
                    .frame(height: 0.8)
                    .padding(.top, 4)

                Text("COLOR OF THE YEAR")
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(1.3)
                    .foregroundStyle(LuminousTheme.muted)

                ChromaArchiveCard(signature: yearlyChroma)

                Text("\(daysCount) DAYS IN COLOR")
                    .font(.system(size: 10, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(LuminousTheme.muted)
            }
        }
    }

    private func isValidDate(year: Int, month: Int, day: Int) -> Bool {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        return Calendar(identifier: .gregorian).date(from: comps) != nil
    }
}
