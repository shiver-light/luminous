#if DEBUG
import SwiftUI
import UIKit

struct ChromaDebugPreviewView: View {
    private enum TestScene: String, CaseIterable, Identifiable {
        case blueSky = "蓝天白云"
        case forest = "森林"
        case autumn = "秋日落叶"
        case night = "夜晚街道"
        case snow = "高亮雪景"
        case monochrome = "黑白灰阶"
        case greyWithAccent = "大面积灰+少量红"

        var id: String { rawValue }
    }

    @State private var selectedScene: TestScene = .autumn
    @State private var result: ChromaAnalysisDebugResult?
    @State private var previewImage: UIImage?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.medium) {
                Text("CHROMA DEBUG PREVIEW")
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(LuminousTheme.muted)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(TestScene.allCases) { scene in
                            Button(scene.rawValue) {
                                selectedScene = scene
                                runAnalysis(for: scene)
                            }
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(selectedScene == scene ? LuminousTheme.forest : LuminousTheme.surface)
                            .foregroundStyle(selectedScene == scene ? LuminousTheme.onPrimary : LuminousTheme.ink)
                            .clipShape(Capsule())
                        }
                    }
                }

                if let previewImage {
                    Image(uiImage: previewImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                if let result {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(format: "Clusters: %d · Samples: %d · %.2f ms",
                                    result.initialClusterCount, result.sampleCount, result.durationMs))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(LuminousTheme.muted)

                        ChromaArchiveCard(signature: result.signature)

                        HStack(spacing: 8) {
                            Text("POLAROID 600")
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(LuminousTheme.muted)
                            ChromaMicroSwatch(signature: result.signature)
                        }

                        Text("INTERNAL CANDIDATES (DEBUG ONLY)")
                            .font(LuminousTypography.eyebrow)
                            .foregroundStyle(LuminousTheme.muted)
                            .padding(.top, 8)

                        ForEach(result.mergedCandidates) { c in
                            HStack(spacing: 10) {
                                Rectangle()
                                    .fill(Color(red: Double(c.red)/255, green: Double(c.green)/255, blue: Double(c.blue)/255))
                                    .frame(width: 24, height: 24)
                                Text(c.hex)
                                    .font(.system(size: 11, design: .monospaced))
                                Text(String(format: "%.1f%% · A:%.2f C:%.2f S:%.2f L:%.2f → %.3f",
                                            c.pixelRatio * 100, c.areaScore, c.chromaScore, c.saliencyScore, c.lightnessScore, c.totalScore))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(LuminousTheme.muted)
                            }
                        }
                    }
                }
            }
            .padding(LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .navigationTitle("CHROMA 调试预览")
        .task { runAnalysis(for: selectedScene) }
    }

    private func runAnalysis(for scene: TestScene) {
        let img = makeTestImage(scene: scene)
        previewImage = img
        result = ChromaAnalyzer.analyze(image: img, sourceImageID: "debug_\(scene.rawValue)")
    }

    private func makeTestImage(scene: TestScene) -> UIImage {
        let size = CGSize(width: 256, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            switch scene {
            case .blueSky:
                UIColor(red: 0.34, green: 0.58, blue: 0.80, alpha: 1).setFill()
                ctx.fill(rect)
                UIColor(white: 0.96, alpha: 0.85).setFill()
                ctx.fill(CGRect(x: 40, y: 150, width: 160, height: 45))
            case .forest:
                UIColor(red: 0.22, green: 0.35, blue: 0.24, alpha: 1).setFill()
                ctx.fill(rect)
                UIColor(red: 0.42, green: 0.55, blue: 0.32, alpha: 1).setFill()
                ctx.fill(CGRect(x: 30, y: 30, width: 110, height: 110))
            case .autumn:
                UIColor(red: 0.72, green: 0.47, blue: 0.27, alpha: 1).setFill()
                ctx.fill(rect)
                UIColor(red: 0.56, green: 0.31, blue: 0.21, alpha: 1).setFill()
                ctx.fill(CGRect(x: 40, y: 140, width: 170, height: 80))
            case .night:
                UIColor(red: 0.08, green: 0.11, blue: 0.18, alpha: 1).setFill()
                ctx.fill(rect)
                UIColor(red: 0.95, green: 0.78, blue: 0.42, alpha: 1).setFill()
                ctx.fill(CGRect(x: 115, y: 100, width: 20, height: 20))
            case .snow:
                UIColor(red: 0.96, green: 0.96, blue: 0.95, alpha: 1).setFill()
                ctx.fill(rect)
                UIColor(red: 0.82, green: 0.86, blue: 0.90, alpha: 1).setFill()
                ctx.fill(CGRect(x: 0, y: 180, width: 256, height: 76))
            case .monochrome:
                UIColor(white: 0.38, alpha: 1).setFill()
                ctx.fill(rect)
                UIColor(white: 0.72, alpha: 1).setFill()
                ctx.fill(CGRect(x: 40, y: 40, width: 120, height: 120))
            case .greyWithAccent:
                UIColor(white: 0.54, alpha: 1).setFill()
                ctx.fill(rect)
                UIColor(red: 0.85, green: 0.18, blue: 0.18, alpha: 1).setFill()
                ctx.fill(CGRect(x: 110, y: 110, width: 24, height: 24))
            }
        }
    }
}
#endif
