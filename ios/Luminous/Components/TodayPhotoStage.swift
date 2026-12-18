import SwiftUI
import UIKit

struct TodayPhotoStage: View {
    let state: ShutterState?
    let statusKnown: Bool
    let imageData: Data?
    let revealAt: Date?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if !statusKnown {
                    quietState("今日状态暂时无法读取", symbol: "exclamationmark.circle")
                } else {
                    switch state {
                    case nil:
                        Rectangle()
                            .strokeBorder(LuminousTheme.divider, lineWidth: 1)
                        VStack(spacing: LuminousSpacing.medium) {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 34, weight: .ultraLight))
                            Text("等待今天的画面")
                                .font(LuminousTypography.supporting)
                        }
                        .foregroundStyle(LuminousTheme.muted)
                    case .capturing, .processing:
                        quietState("正在收藏这一刻", symbol: "hourglass")
                    case .pendingReveal:
                        pendingRevealPlaceholder
                    case .revealed:
                        if let imageData, let image = UIImage(data: imageData) {
                            AdaptiveRevealedPhotoView(
                                image: image,
                                availableWidth: geometry.size.width,
                                maxHeight: geometry.size.height
                            )
                        } else {
                            quietState("今日照片暂时无法读取", symbol: "photo.badge.exclamationmark")
                        }
                    case .failedConsumed:
                        quietState("快门已按下，作品未能保存", symbol: "exclamationmark.triangle")
                    case .deleted:
                        quietState("今日作品已删除", symbol: "rectangle.on.rectangle.slash")
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("todayPhotoStage")
    }

    private var pendingRevealPlaceholder: some View {
        ZStack {
            Rectangle()
                .fill(LuminousTheme.paper)
            Rectangle()
                .strokeBorder(LuminousTheme.divider, lineWidth: 0.8)
            VStack(spacing: LuminousSpacing.medium) {
                Image(systemName: "film")
                    .font(.system(size: 32, weight: .ultraLight))
                    .foregroundStyle(LuminousTheme.muted)
                Text("灵光正在显影")
                    .font(LuminousTypography.section)
                    .foregroundStyle(LuminousTheme.ink)
                if let revealAt {
                    Text("预计 \(revealAt.formatted(date: .omitted, time: .shortened)) 显影")
                        .font(LuminousTypography.supporting.monospacedDigit())
                        .foregroundStyle(LuminousTheme.muted)
                }
            }
            .padding(LuminousSpacing.large)
        }
    }

    private func quietState(_ title: String, symbol: String) -> some View {
        ZStack {
            Rectangle().strokeBorder(LuminousTheme.divider, lineWidth: 1)
            VStack(spacing: LuminousSpacing.medium) {
                Image(systemName: symbol).font(.system(size: 32, weight: .ultraLight))
                Text(title).font(LuminousTypography.supporting).multilineTextAlignment(.center)
            }
            .foregroundStyle(LuminousTheme.muted)
            .padding(LuminousSpacing.large)
        }
    }
}

struct AdaptiveRevealedPhotoView: View {
    let image: UIImage
    let availableWidth: CGFloat
    let maxHeight: CGFloat
    var timeMarksCount: Int = 0

    var body: some View {
        let size = Self.fittedSize(
            for: image.size,
            availableWidth: availableWidth,
            maxHeight: maxHeight
        )
        Image(uiImage: image)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .bottomTrailing) {
                TimeMarksView(count: timeMarksCount)
                    .padding(.trailing, 14)
                    .padding(.bottom, 10)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .accessibilityLabel("今日拍摄的照片")
            .accessibilityIdentifier("todayRevealedPhoto")
    }

    /// Computes exact proportional display size without cropping, stretching, or adding pillarbox padding.
    static func fittedSize(for imageSize: CGSize, availableWidth: CGFloat, maxHeight: CGFloat) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0,
              availableWidth > 0, maxHeight > 0 else {
            return CGSize(width: max(availableWidth, 0), height: max(maxHeight, 0))
        }
        let aspect = imageSize.width / imageSize.height
        if aspect >= 1.0 {
            var width = availableWidth
            var height = width / aspect
            if height > maxHeight {
                height = maxHeight
                width = height * aspect
            }
            return CGSize(width: width, height: height)
        } else {
            let height = min(availableWidth / aspect, maxHeight)
            let width = height * aspect
            return CGSize(width: width, height: height)
        }
    }
}
