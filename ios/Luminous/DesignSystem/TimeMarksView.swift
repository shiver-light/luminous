import SwiftUI

struct TimeMarksView: View {
    let count: Int
    var color: Color = .black
    var opacity: Double = 0.80
    var scale: CGFloat = 1.0
    var isToday: Bool = true
    var isExportContext: Bool = false

    var body: some View {
        let clamped = min(max(count, 0), TimeExceptionPolicy.maximumDailyUsage)
        if TimeExceptionPolicy.shouldShowTimeMarks,
           isToday,
           !isExportContext,
           clamped > 0 {
            let dotSize = 3.5 * scale
            let spacing = (clamped > 5 ? 2.5 : 3.5) * scale
            HStack(spacing: spacing) {
                ForEach(0..<clamped, id: \.self) { _ in
                    Circle()
                        .fill(color.opacity(opacity))
                        .frame(width: dotSize, height: dotSize)
                        .overlay {
                            Circle()
                                .stroke(Color.white.opacity(0.85), lineWidth: 0.8 * scale)
                        }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
