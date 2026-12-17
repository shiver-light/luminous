import SwiftUI

struct TimeMarksView: View {
    let count: Int
    var color: Color = LuminousTheme.ink
    var opacity: Double = 0.25
    var scale: CGFloat = 1.0
    var isToday: Bool = true
    var isExportContext: Bool = false

    var body: some View {
        let clamped = min(max(count, 0), TimeExceptionPolicy.maximumDailyUsage)
        if TimeExceptionPolicy.shouldShowTimeMarks,
           isToday,
           !isExportContext,
           clamped > 0 {
            let dotSize = 1.75 * scale
            let spacing = (clamped > 5 ? 2.5 : 3.5) * scale
            HStack(spacing: spacing) {
                ForEach(0..<clamped, id: \.self) { _ in
                    Circle()
                        .fill(color.opacity(min(max(opacity, 0.20), 0.35)))
                        .frame(width: dotSize, height: dotSize)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
