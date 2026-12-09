import SwiftUI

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
                        Rectangle().fill(LuminousTheme.filmSurface)
                        VStack(spacing: LuminousSpacing.medium) {
                            Image(systemName: "film")
                                .font(.system(size: 34, weight: .ultraLight))
                            Text("灵光正在显影")
                                .font(LuminousTypography.section)
                            if let revealAt {
                                Text("预计 \(revealAt.formatted(date: .omitted, time: .shortened)) 显影")
                                    .font(LuminousTypography.supporting)
                            }
                        }
                        .foregroundStyle(.white)
                    case .revealed:
                        if let imageData, let image = UIImage(data: imageData) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: geometry.size.width, height: geometry.size.height)
                                .background(LuminousTheme.filmSurface)
                                .accessibilityLabel("今日拍摄的照片")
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
