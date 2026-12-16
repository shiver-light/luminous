import AVFoundation
import CoreImage.CIFilterBuiltins
import SwiftUI

struct InterlockingCirclesGlyph: View {
    var leftColor: Color? = nil
    var rightColor: Color? = nil
    var strokeColor: Color = .primary
    var width: CGFloat = 84
    var animateOverlap: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var overlapped = true

    var body: some View {
        let diameter = width * 0.58
        let offset = overlapped ? diameter * 0.34 : diameter * 0.62
        ZStack {
            Circle()
                .fill((leftColor ?? .clear).opacity(leftColor == nil ? 0 : 0.28))
                .overlay(Circle().stroke(strokeColor.opacity(0.82), lineWidth: 1.2))
                .frame(width: diameter, height: diameter)
                .offset(x: -offset)

            Circle()
                .fill((rightColor ?? .clear).opacity(rightColor == nil ? 0 : 0.28))
                .overlay(Circle().stroke(strokeColor.opacity(0.82), lineWidth: 1.2))
                .frame(width: diameter, height: diameter)
                .offset(x: offset)
        }
        .frame(width: width, height: diameter + 4)
        .onAppear {
            if animateOverlap && !reduceMotion {
                overlapped = false
                withAnimation(.easeInOut(duration: 0.6)) {
                    overlapped = true
                }
            }
        }
    }
}

struct LocalQRCodeView: View {
    let payload: String
    var size: CGFloat = 180

    var body: some View {
        Group {
            if let image = generateQR(from: payload) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .padding(16)
                    .background(Color(red: 0.973, green: 0.969, blue: 0.957)) // #F8F7F4 light plate even in Darkroom
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
                    .frame(width: size, height: size)
            }
        }
        .accessibilityLabel("双人邀请二维码")
    }

    private func generateQR(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// Isolated QR scanner for BETWEEN US invitations. Never touches ShutterGate or CameraViewModel.
struct QRScannerSheet: UIViewControllerRepresentable {
    let onCodeScanned: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> QRScannerViewController {
        let vc = QRScannerViewController()
        vc.onCodeScanned = { code in
            onCodeScanned(code)
            dismiss()
        }
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerViewController, context: Context) {}
}

final class QRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCodeScanned: ((String) -> Void)?
    private var captureSession: AVCaptureSession?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var didEmit = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let session = AVCaptureSession()
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return
        }
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        if session.canAddOutput(output) {
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
            output.metadataObjectTypes = [.qr]
        }

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)

        self.captureSession = session
        self.previewLayer = layer

        DispatchQueue.global(qos: .userInitiated).async {
            session.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        captureSession?.stopRunning()
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !didEmit,
              let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              obj.type == .qr,
              let raw = obj.stringValue,
              let code = PairingService.parseInviteCode(from: raw) else {
            return
        }
        didEmit = true
        captureSession?.stopRunning()
        onCodeScanned?(code)
    }
}

struct TogetherStatusDotsView: View {
    let leftInitial: String
    let rightInitial: String
    let leftShot: Bool
    let rightShot: Bool
    let leftSyncing: Bool
    let rightSyncing: Bool
    let leftChromaHex: String?
    let rightChromaHex: String?
    let accentColor: Color

    var body: some View {
        HStack(spacing: 18) {
            dotItem(initial: leftInitial, shot: leftShot, syncing: leftSyncing, chromaHex: leftChromaHex)
            dotItem(initial: rightInitial, shot: rightShot, syncing: rightSyncing, chromaHex: rightChromaHex)
        }
    }

    @ViewBuilder
    private func dotItem(initial: String, shot: Bool, syncing: Bool, chromaHex: String?) -> some View {
        HStack(spacing: 6) {
            if let hex = chromaHex, let color = Color(hexString: hex) {
                Rectangle()
                    .fill(color)
                    .frame(width: 9, height: 9)
            } else if syncing {
                Circle()
                    .trim(from: 0, to: 0.5)
                    .fill(accentColor)
                    .overlay(Circle().stroke(accentColor, lineWidth: 1))
                    .frame(width: 7, height: 7)
            } else if shot {
                Circle()
                    .fill(accentColor)
                    .frame(width: 7, height: 7)
            } else {
                Circle()
                    .stroke(accentColor.opacity(0.55), lineWidth: 1)
                    .frame(width: 7, height: 7)
            }
            Text(initial)
                .font(.system(size: 12, weight: .regular, design: .serif))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(initial) \(shot ? "已拍摄" : (syncing ? "同步中" : "尚未拍摄"))")
    }
}

struct TogetherChromaSplitTile: View {
    let leftHex: String?
    let rightHex: String?
    let dayLabel: String?

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(leftHex.flatMap(Color.init(hexString:)) ?? Color.secondary.opacity(0.12))
                Rectangle()
                    .fill(rightHex.flatMap(Color.init(hexString:)) ?? Color.secondary.opacity(0.12))
            }
            if let dayLabel {
                Text(dayLabel)
                    .font(.system(size: 10, design: .serif))
                    .foregroundStyle(.primary.opacity(0.75))
            }
        }
    }
}

struct TogetherMomentArchiveSection: View {
    let captureFormatTitle: String
    let promptTitle: String
    let artworkDate: String
    let leftLabel: String
    let rightLabel: String
    let leftShotAtISO: String?
    let rightShotAtISO: String?
    let leftFilmStock: String
    let rightFilmStock: String
    let leftChromaHex: String?
    let rightChromaHex: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("BETWEEN US · \(captureFormatTitle)")
                    .font(.system(size: 10, weight: .medium))
                    .tracking(2)
                    .foregroundStyle(.secondary)
                Text(promptTitle)
                    .font(.system(size: 22, design: .serif))
                Text("\(leftLabel) & \(rightLabel) · \(artworkDate)")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Divider()

            participantRow(index: "01", label: leftLabel, timeISO: leftShotAtISO, film: leftFilmStock, chromaHex: leftChromaHex)
            Divider()
            participantRow(index: "02", label: rightLabel, timeISO: rightShotAtISO, film: rightFilmStock, chromaHex: rightChromaHex)

            if let intervalText = Self.timeBetweenText(lhsISO: leftShotAtISO, rhsISO: rightShotAtISO) {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text("TIME BETWEEN")
                        .font(.system(size: 10, weight: .medium))
                        .tracking(2)
                        .foregroundStyle(.secondary)
                    Text(intervalText)
                        .font(.system(size: 15, design: .serif))
                }
            }
        }
    }

    private func participantRow(index: String, label: String, timeISO: String?, film: String, chromaHex: String?) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(index)
                .font(.system(size: 12, design: .serif))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .font(.system(size: 15, weight: .medium))
                if let timeISO {
                    Text(Self.formattedLocalTime(from: timeISO))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                if !film.isEmpty {
                    Text(film)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let chromaHex, let color = Color(hexString: chromaHex) {
                HStack(spacing: 6) {
                    Rectangle().fill(color).frame(width: 12, height: 12)
                    Text(chromaHex)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    static func timeBetweenText(lhsISO: String?, rhsISO: String?) -> String? {
        guard let lhsISO, let rhsISO,
              let lhs = parseISO(lhsISO), let rhs = parseISO(rhsISO) else {
            return nil
        }
        let seconds = Int(abs(rhs.timeIntervalSince(lhs)))
        if seconds < 60 {
            return "\(seconds) seconds apart"
        }
        let minutes = seconds / 60
        if minutes < 60 {
            return "\(minutes)m apart"
        }
        let hours = minutes / 60
        let remMin = minutes % 60
        return "\(hours)h \(remMin)m apart"
    }

    private static func formattedLocalTime(from iso: String) -> String {
        guard let date = parseISO(iso) else { return iso }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    private static func parseISO(_ iso: String) -> Date? {
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: iso) { return d }
        return ISO8601DateFormatter().date(from: iso)
    }
}

private extension Color {
    init?(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
