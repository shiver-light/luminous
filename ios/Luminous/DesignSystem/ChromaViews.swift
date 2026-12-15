import SwiftUI
import UIKit

struct ChromaMicroSwatch: View {
    let signature: ChromaSignature?
    var size: CGFloat = 10

    var body: some View {
        if let sig = signature, sig.analysisStatus == .completed {
            Rectangle()
                .fill(sig.swiftUIColor)
                .frame(width: size, height: size)
                .overlay(
                    Rectangle()
                        .strokeBorder(LuminousTheme.divider.opacity(0.65), lineWidth: 0.5)
                )
                .transition(.opacity.animation(.easeInOut(duration: 0.18)))
                .accessibilityLabel("代表色 \(sig.colorNameZh)")
        }
    }
}

struct ChromaArchiveCard: View {
    let signature: ChromaSignature
    var swatchSize: CGFloat = 48
    @State private var copiedToast: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 15) {
                Rectangle()
                    .fill(signature.swiftUIColor)
                    .frame(width: swatchSize, height: swatchSize)
                    .overlay(
                        Rectangle()
                            .strokeBorder(LuminousTheme.divider.opacity(0.6), lineWidth: 0.5)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(signature.colorNameZh)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(LuminousTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(signature.colorNameEn)
                        .font(.system(size: 13, weight: .regular, design: .serif))
                        .italic()
                        .foregroundStyle(LuminousTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Text(signature.representativeHex)
                    .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(LuminousTheme.muted)
            }
            .contentShape(Rectangle())
            .onLongPressGesture {
                copyHex(signature.representativeHex)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(signature.colorNameZh)，\(signature.colorNameEn)，颜色值 \(signature.representativeHex)，长按复制")

            if let copiedToast {
                Text(copiedToast)
                    .font(.caption)
                    .foregroundStyle(LuminousTheme.forest)
                    .transition(.opacity)
            }
        }
    }

    private func copyHex(_ hex: String) {
        UIPasteboard.general.string = hex
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeInOut(duration: 0.18)) {
            copiedToast = "已复制 \(hex)"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation(.easeInOut(duration: 0.2)) {
                copiedToast = nil
            }
        }
    }
}

struct ChromaColorEchoSection: View {
    let inspirationHexes: [String]
    let inspirationTitle: String?
    let captureSignature: ChromaSignature
    @State private var copiedToast: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("INSPIRATION")
                        .font(.system(size: 10, weight: .medium))
                        .tracking(1.1)
                        .foregroundStyle(LuminousTheme.muted)

                    HStack(spacing: 4) {
                        ForEach(inspirationHexes.prefix(2), id: \.self) { hex in
                            Rectangle()
                                .fill(color(from: hex))
                                .frame(width: 36, height: 36)
                                .overlay(
                                    Rectangle()
                                        .strokeBorder(LuminousTheme.divider.opacity(0.6), lineWidth: 0.5)
                                )
                                .onLongPressGesture { copyHex(hex) }
                        }
                    }

                    if let inspirationTitle, !inspirationTitle.isEmpty {
                        Text(inspirationTitle)
                            .font(.subheadline)
                            .foregroundStyle(LuminousTheme.ink)
                    }
                    Text(inspirationHexes.prefix(2).joined(separator: "  "))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LuminousTheme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 8) {
                    Text("CAPTURE")
                        .font(.system(size: 10, weight: .medium))
                        .tracking(1.1)
                        .foregroundStyle(LuminousTheme.muted)

                    Rectangle()
                        .fill(captureSignature.swiftUIColor)
                        .frame(width: 36, height: 36)
                        .overlay(
                            Rectangle()
                                .strokeBorder(LuminousTheme.divider.opacity(0.6), lineWidth: 0.5)
                        )
                        .onLongPressGesture { copyHex(captureSignature.representativeHex) }

                    Text(captureSignature.colorNameZh)
                        .font(.subheadline)
                        .foregroundStyle(LuminousTheme.ink)
                    Text(captureSignature.representativeHex)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LuminousTheme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let copiedToast {
                Text(copiedToast)
                    .font(.caption)
                    .foregroundStyle(LuminousTheme.forest)
            }
        }
    }

    private func color(from hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else {
            return LuminousTheme.surface
        }
        return Color(
            red: Double((val >> 16) & 0xFF) / 255.0,
            green: Double((val >> 8) & 0xFF) / 255.0,
            blue: Double(val & 0xFF) / 255.0
        )
    }

    private func copyHex(_ hex: String) {
        UIPasteboard.general.string = hex
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        copiedToast = "已复制 \(hex)"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            copiedToast = nil
        }
    }
}

struct ChromaDoubleExposureSection: View {
    let first: ChromaSignature?
    let second: ChromaSignature?
    let final: ChromaSignature
    @State private var copiedToast: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 20) {
                if let first {
                    exposureTile(label: "01", signature: first, size: 30)
                }
                if let second {
                    exposureTile(label: "02", signature: second, size: 30)
                }
                exposureTile(label: "FINAL", signature: final, size: 38)
            }

            HStack(alignment: .firstTextBaseline) {
                Text("\(final.colorNameZh) · \(final.colorNameEn)")
                    .font(.subheadline)
                    .foregroundStyle(LuminousTheme.ink)
                Spacer()
                Text(final.representativeHex)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(LuminousTheme.muted)
            }
            .contentShape(Rectangle())
            .onLongPressGesture { copyHex(final.representativeHex) }

            if let copiedToast {
                Text(copiedToast)
                    .font(.caption)
                    .foregroundStyle(LuminousTheme.forest)
            }
        }
    }

    private func exposureTile(label: String, signature: ChromaSignature, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .tracking(1.1)
                .foregroundStyle(LuminousTheme.muted)
            Rectangle()
                .fill(signature.swiftUIColor)
                .frame(width: size, height: size)
                .overlay(
                    Rectangle()
                        .strokeBorder(LuminousTheme.divider.opacity(0.6), lineWidth: 0.5)
                )
        }
        .onLongPressGesture { copyHex(signature.representativeHex) }
    }

    private func copyHex(_ hex: String) {
        UIPasteboard.general.string = hex
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        copiedToast = "已复制 \(hex)"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            copiedToast = nil
        }
    }
}
