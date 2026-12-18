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
struct QRScannerSheet: View {
    let onCodeScanned: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Spacer(minLength: 8)
                QRScannerCameraView { code in
                    onCodeScanned(code)
                    dismiss()
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 300)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1)
                )

                Text("将邀请二维码放入框内")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
            }
            .padding(24)
            .navigationTitle("扫描二维码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct QRScannerCameraView: UIViewControllerRepresentable {
    let onCodeScanned: (String) -> Void

    func makeUIViewController(context: Context) -> QRScannerViewController {
        let vc = QRScannerViewController()
        vc.onCodeScanned = onCodeScanned
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerViewController, context: Context) {}
}

final class QRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCodeScanned: ((String) -> Void)?
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.luminous.qrScanner.session", qos: .userInitiated)
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var isConfigured = false
    private var didEmit = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        self.previewLayer = layer

        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            configureAndStartSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard granted else { return }
                self?.configureAndStartSession()
            }
        default:
            break
        }
    }

    private func configureAndStartSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.session.beginConfiguration()
                if self.session.canSetSessionPreset(.hd1280x720) {
                    self.session.sessionPreset = .hd1280x720
                }
                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                    ?? AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    return
                }
                self.session.addInput(input)

                let output = AVCaptureMetadataOutput()
                if self.session.canAddOutput(output) {
                    self.session.addOutput(output)
                    output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
                    if output.availableMetadataObjectTypes.contains(.qr) {
                        output.metadataObjectTypes = [.qr]
                    }
                }
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    try? device.lockForConfiguration()
                    device.focusMode = .continuousAutoFocus
                    device.unlockForConfiguration()
                }
                self.session.commitConfiguration()
                self.isConfigured = true
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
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
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
        onCodeScanned?(code)
    }
}

struct TogetherStatusDotsView: View {
    let leftInitial: String
    let rightInitial: String
    let leftProgress: TogetherParticipantProgress
    let rightProgress: TogetherParticipantProgress
    let leftChromaHex: String?
    let rightChromaHex: String?
    let accentColor: Color
    var onTap: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        leftInitial: String,
        rightInitial: String,
        leftProgress: TogetherParticipantProgress,
        rightProgress: TogetherParticipantProgress,
        leftChromaHex: String? = nil,
        rightChromaHex: String? = nil,
        accentColor: Color,
        onTap: (() -> Void)? = nil
    ) {
        self.leftInitial = leftInitial
        self.rightInitial = rightInitial
        self.leftProgress = leftProgress
        self.rightProgress = rightProgress
        self.leftChromaHex = leftChromaHex
        self.rightChromaHex = rightChromaHex
        self.accentColor = accentColor
        self.onTap = onTap
    }

    init(
        leftInitial: String,
        rightInitial: String,
        leftShot: Bool,
        rightShot: Bool,
        leftSyncing: Bool,
        rightSyncing: Bool,
        leftChromaHex: String?,
        rightChromaHex: String?,
        accentColor: Color,
        onTap: (() -> Void)? = nil
    ) {
        self.leftInitial = leftInitial
        self.rightInitial = rightInitial
        self.leftProgress = leftChromaHex != nil ? .revealed : (leftSyncing ? .syncing : (leftShot ? .uploaded : .available))
        self.rightProgress = rightChromaHex != nil ? .revealed : (rightSyncing ? .syncing : (rightShot ? .uploaded : .available))
        self.leftChromaHex = leftChromaHex
        self.rightChromaHex = rightChromaHex
        self.accentColor = accentColor
        self.onTap = onTap
    }

    var body: some View {
        let content = HStack(spacing: 22) {
            dotItem(initial: leftInitial, progress: leftProgress, chromaHex: leftChromaHex)
            dotItem(initial: rightInitial, progress: rightProgress, chromaHex: rightChromaHex)
        }
        .frame(minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())

        if let onTap {
            Button(action: onTap) {
                content
            }
            .buttonStyle(.plain)
        } else {
            content
        }
    }

    @ViewBuilder
    private func dotItem(initial: String, progress: TogetherParticipantProgress, chromaHex: String?) -> some View {
        let hexColor = (progress == .revealed) ? chromaHex.flatMap(Color.init(hexString:)) : nil
        HStack(spacing: 6) {
            Group {
                if let color = hexColor {
                    Rectangle()
                        .fill(color)
                        .overlay(Rectangle().stroke(Color.primary.opacity(0.14), lineWidth: 0.5))
                        .frame(width: 9, height: 9)
                } else {
                    switch progress {
                    case .syncing, .captured:
                        Canvas { ctx, size in
                            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
                            var half = Path()
                            let center = CGPoint(x: size.width / 2, y: size.height / 2)
                            half.move(to: center)
                            half.addArc(
                                center: center,
                                radius: rect.width / 2,
                                startAngle: .degrees(90),
                                endAngle: .degrees(270),
                                clockwise: false
                            )
                            half.closeSubpath()
                            ctx.fill(half, with: .color(accentColor))
                            ctx.stroke(Path(ellipseIn: rect), with: .color(accentColor), lineWidth: 0.9)
                        }
                        .frame(width: 7, height: 7)
                    case .uploaded, .developing, .revealed:
                        Circle()
                            .fill(accentColor)
                            .frame(width: 7, height: 7)
                    case .unknown:
                        Circle()
                            .stroke(accentColor.opacity(0.38), style: StrokeStyle(lineWidth: 0.9, dash: [2, 2]))
                            .frame(width: 7, height: 7)
                    case .unavailable, .failed:
                        Canvas { ctx, size in
                            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
                            ctx.stroke(Path(ellipseIn: rect), with: .color(accentColor.opacity(0.45)), lineWidth: 0.9)
                            var dash = Path()
                            dash.move(to: CGPoint(x: 2, y: size.height / 2))
                            dash.addLine(to: CGPoint(x: size.width - 2, y: size.height / 2))
                            ctx.stroke(dash, with: .color(accentColor.opacity(0.55)), lineWidth: 0.9)
                        }
                        .frame(width: 7, height: 7)
                    case .available, .withdrawPending:
                        Circle()
                            .stroke(accentColor.opacity(0.55), lineWidth: 0.9)
                            .frame(width: 7, height: 7)
                    }
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: hexColor != nil ? 0.35 : 0.2), value: progress)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: chromaHex)

            Text(initial)
                .font(.system(size: 12.5, weight: .regular, design: .serif))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(initial) \(accessibilityStateText(progress))")
    }

    private func accessibilityStateText(_ progress: TogetherParticipantProgress) -> String {
        switch progress {
        case .available, .withdrawPending: return "尚未拍摄"
        case .captured, .syncing: return "正在同步"
        case .uploaded, .developing: return "已拍摄"
        case .revealed: return "已共同显影"
        case .unknown: return "暂未同步"
        case .unavailable, .failed: return "不可用"
        }
    }
}

struct TogetherDetailSheetView: View {
    let promptTitle: String
    let captureFormatTitle: String
    let snapshot: TogetherProgressSnapshot
    let myRoleText: String?
    let partnerRoleText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("BETWEEN US")
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(LuminousTheme.muted)
                Text("彼此")
                    .font(LuminousTypography.section)
                    .foregroundStyle(LuminousTheme.ink)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(promptTitle)
                    .font(.system(size: 18, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                Text(captureFormatTitle)
                    .font(LuminousTypography.supporting)
                    .foregroundStyle(LuminousTheme.muted)
            }

            VStack(spacing: 14) {
                participantRow(
                    name: snapshot.myName,
                    progress: snapshot.myProgress,
                    chromaHex: snapshot.myChromaHex,
                    shotAt: snapshot.myShotAt,
                    roleText: myRoleText
                )
                participantRow(
                    name: snapshot.partnerName,
                    progress: snapshot.partnerProgress,
                    chromaHex: snapshot.partnerChromaHex,
                    shotAt: snapshot.partnerShotAt,
                    roleText: partnerRoleText
                )
            }

            if let footer = footerPair {
                Divider()
                HStack {
                    Text(footer.0)
                        .font(LuminousTypography.supporting)
                        .foregroundStyle(LuminousTheme.muted)
                    Spacer()
                    Text(footer.1)
                        .font(LuminousTypography.supporting)
                        .foregroundStyle(LuminousTheme.ink)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, LuminousSpacing.large)
        .padding(.top, LuminousSpacing.large)
        .padding(.bottom, LuminousSpacing.medium)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    private var footerPair: (String, String)? {
        if snapshot.isRevealed, let a = snapshot.myShotAt, let b = snapshot.partnerShotAt {
            let diffMinutes = max(0, Int(abs(b.timeIntervalSince(a)) / 60))
            let hours = diffMinutes / 60
            let mins = diffMinutes % 60
            let label = hours > 0 ? "\(hours)h \(mins)m" : "\(mins)m"
            return ("相隔", label)
        }
        if let revealAt = snapshot.finalRevealAt {
            let f = DateFormatter()
            f.dateFormat = "HH:mm"
            return ("共同显影", f.string(from: revealAt))
        }
        return nil
    }

    @ViewBuilder
    private func participantRow(
        name: String,
        progress: TogetherParticipantProgress,
        chromaHex: String?,
        shotAt: Date?,
        roleText: String?
    ) -> some View {
        HStack(spacing: 10) {
            TogetherStatusDotsView(
                leftInitial: name,
                rightInitial: "",
                leftProgress: progress,
                rightProgress: .available,
                leftChromaHex: chromaHex,
                accentColor: LuminousTheme.forest
            )
            .hidden()
            .frame(width: 0, height: 0)

            participantGlyph(progress: progress, chromaHex: chromaHex)

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 14, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                    .lineLimit(1)
                if let roleText, !roleText.isEmpty {
                    Text(roleText)
                        .font(.system(size: 11, design: .serif))
                        .foregroundStyle(LuminousTheme.muted)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(statusText(progress: progress, shotAt: shotAt))
                .font(LuminousTypography.supporting)
                .foregroundStyle(LuminousTheme.muted)
        }
    }

    @ViewBuilder
    private func participantGlyph(progress: TogetherParticipantProgress, chromaHex: String?) -> some View {
        if progress == .revealed, let hex = chromaHex, let color = Color(hexString: hex) {
            Rectangle()
                .fill(color)
                .overlay(Rectangle().stroke(Color.primary.opacity(0.14), lineWidth: 0.5))
                .frame(width: 9, height: 9)
        } else if progress == .uploaded || progress == .developing || progress == .revealed {
            Circle().fill(LuminousTheme.forest).frame(width: 7, height: 7)
        } else if progress == .syncing || progress == .captured {
            Circle().stroke(LuminousTheme.forest, lineWidth: 0.9).frame(width: 7, height: 7)
        } else if progress == .unknown {
            Circle().stroke(LuminousTheme.muted.opacity(0.5), style: StrokeStyle(lineWidth: 0.9, dash: [2, 2])).frame(width: 7, height: 7)
        } else {
            Circle().stroke(LuminousTheme.forest.opacity(0.55), lineWidth: 0.9).frame(width: 7, height: 7)
        }
    }

    private func statusText(progress: TogetherParticipantProgress, shotAt: Date?) -> String {
        if snapshot.isRevealed, let shotAt {
            let f = DateFormatter()
            f.dateFormat = "HH:mm"
            return f.string(from: shotAt)
        }
        switch progress {
        case .available, .withdrawPending: return "等待拍摄"
        case .captured, .syncing: return "正在同步"
        case .uploaded, .developing, .revealed: return "已拍摄"
        case .unknown: return "暂未同步"
        case .unavailable, .failed: return "不可用"
        }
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

/// 全局 Partner 应用内通知悬浮条（使用透传 UIWindow，保证在所有页面、Sheet、CameraView 之上展示且不阻塞底层交互）
struct PassthroughPartnerBannerHost: UIViewRepresentable {
    @ObservedObject var coordinator: TogetherCoordinator
    var appearanceStore: AppearanceStore

    func makeCoordinator() -> WindowManager {
        WindowManager()
    }

    func makeUIView(context: Context) -> UIView {
        let anchor = UIView(frame: .zero)
        anchor.isHidden = true
        anchor.isUserInteractionEnabled = false
        return anchor
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async {
            guard let scene = uiView.window?.windowScene else { return }
            context.coordinator.attachIfNeeded(
                to: scene,
                coordinator: coordinator,
                appearanceStore: appearanceStore
            )
        }
    }

    @MainActor
    final class WindowManager {
        private var overlayWindow: PassthroughBannerWindow?

        func attachIfNeeded(
            to scene: UIWindowScene,
            coordinator: TogetherCoordinator,
            appearanceStore: AppearanceStore
        ) {
            if overlayWindow?.windowScene !== scene {
                let win = PassthroughBannerWindow(windowScene: scene)
                win.windowLevel = .statusBar + 1
                win.backgroundColor = .clear
                let root = GlobalPartnerBannerOverlay(coordinator: coordinator)
                    .environment(appearanceStore)
                    .preferredColorScheme(appearanceStore.current.preferredColorScheme)
                let host = UIHostingController(rootView: root)
                host.view.backgroundColor = .clear
                host.view.isOpaque = false
                win.rootViewController = host
                win.isHidden = false
                self.overlayWindow = win
            }
        }
    }

    private final class PassthroughBannerWindow: UIWindow {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            guard let hit = super.hitTest(point, with: event),
                  hit !== self,
                  hit !== rootViewController?.view else {
                return nil
            }
            return hit
        }
    }
}

struct GlobalPartnerBannerOverlay: View {
    @ObservedObject var coordinator: TogetherCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffsetY: CGFloat = 0

    var body: some View {
        VStack {
            if let event = coordinator.activePartnerBanner {
                HStack(spacing: 10) {
                    InterlockingCirclesGlyph(width: 18)
                    Text(event.message)
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(LuminousTheme.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(LuminousTheme.surface.opacity(0.96), in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(LuminousTheme.divider, lineWidth: 0.7)
                )
                .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 4)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .offset(y: dragOffsetY)
                .gesture(
                    DragGesture(minimumDistance: 8)
                        .onChanged { value in
                            if value.translation.height < 0 {
                                dragOffsetY = value.translation.height
                            }
                        }
                        .onEnded { value in
                            if value.translation.height < -20 || value.predictedEndTranslation.height < -40 {
                                dragOffsetY = 0
                                coordinator.dismissActivePartnerBanner()
                            } else {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    dragOffsetY = 0
                                }
                            }
                        }
                )
                .onTapGesture {
                    coordinator.dismissActivePartnerBanner()
                }
                .transition(
                    reduceMotion
                        ? .opacity
                        : .move(edge: .top).combined(with: .opacity)
                )
                .onAppear {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred(intensity: 0.55)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(event.message)
                .accessibilityAddTraits(.isStaticText)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: coordinator.activePartnerBanner?.id)
    }
}
