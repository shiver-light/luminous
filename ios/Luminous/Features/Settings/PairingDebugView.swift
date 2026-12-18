#if DEBUG
import CoreImage.CIFilterBuiltins
import SwiftUI

struct PairingDebugView: View {
    @AppStorage("debugServerEnvironment") private var storedEnvironmentRaw = APIEnvironment.staging.rawValue
    #if targetEnvironment(simulator)
    @AppStorage("debugServerLocalURL") private var customLocalURLString = "http://127.0.0.1:8080"
    #else
    @AppStorage("debugServerLocalURL") private var customLocalURLString = "http://192.168.55.177:8080"
    #endif
    @State private var session: StoredAuthSession? = DeviceIdentityService().loadSession()
    @State private var pairingStatus: PairingStatusPayload?
    @State private var inviteInput = ""
    @State private var isBusy = false
    @State private var statusMessage: String?

    private var environment: APIEnvironment {
        APIEnvironment(rawValue: storedEnvironmentRaw) ?? .staging
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "DEVELOPER / PHASE 3",
                    title: "设备身份与双人绑定",
                    subtitle: "基于 Keychain ECDSA P-256 密钥对的匿名认证与双人绑定调试（仅 Debug 可见）。"
                )

                EditorialSettingsSection(number: "01", englishTitle: "DEVICE IDENTITY", accessibilityTitle: "匿名设备身份") {
                    VStack(alignment: .leading, spacing: 12) {
                        infoRow(label: "当前环境", value: "\(environment.displayName) (\(environment.baseURL.host ?? ""))")
                        infoRow(label: "认证状态", value: session == nil ? "未注册" : "已认证")
                        if let session {
                            infoRow(label: "User ID", value: String(session.userId.prefix(8)) + "…")
                            infoRow(label: "Device ID", value: String(session.deviceId.prefix(8)) + "…")
                        }

                        HStack(spacing: 10) {
                            actionButton(title: session == nil ? "匿名注册" : "密钥重认证") {
                                runAuthAction(isRegister: session == nil)
                            }
                            if session != nil {
                                actionButton(title: "刷新 Token", secondary: true) {
                                    runRefresh()
                                }
                                actionButton(title: "退出", secondary: true) {
                                    runLogout()
                                }
                            }
                        }
                    }
                    .padding(16)
                }

                if session != nil {
                    EditorialSettingsSection(number: "02", englishTitle: "TWO-PERSON PAIRING", accessibilityTitle: "双人绑定") {
                        VStack(alignment: .leading, spacing: 14) {
                            infoRow(label: "绑定状态", value: pairingStatus?.status ?? "未知（点击查询）")
                            if let code = pairingStatus?.inviteCode {
                                infoRow(label: "邀请码", value: code)
                            }
                            if let partner = pairingStatus?.partnerUserId {
                                infoRow(label: "伴侣 User ID", value: String(partner.prefix(8)) + "…")
                            }
                            if let qr = pairingStatus?.qrPayload, let qrImage = generateQRCode(from: qr) {
                                HStack {
                                    Spacer()
                                    Image(uiImage: qrImage)
                                        .interpolation(.none)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 150, height: 150)
                                        .padding(8)
                                        .background(Color.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    Spacer()
                                }
                            }

                            HStack(spacing: 10) {
                                actionButton(title: "查询状态", secondary: true) {
                                    runPairing { try await $0.fetchStatus() }
                                }
                                actionButton(title: "生成邀请码") {
                                    runPairing { try await $0.createInvite() }
                                }
                            }

                            SettingsDivider()

                            TextField("输入邀请码或 luminous://pair?code=...", text: $inviteInput)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .font(.system(size: 14, design: .monospaced))
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(LuminousTheme.muted.opacity(0.12))
                                )

                            HStack(spacing: 10) {
                                actionButton(title: "加入绑定") {
                                    let code = inviteInput
                                    runPairing { try await $0.join(inviteCodeOrQR: code) }
                                }
                                actionButton(title: "解除绑定", secondary: true) {
                                    runPairing { try await $0.dissolve() }
                                }
                            }
                        }
                        .padding(16)
                    }
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle(LuminousTheme.muted)
                        .textSelection(.enabled)
                }

                #if DEBUG
                let pushManager = PushNotificationManager.shared
                VStack(alignment: .leading, spacing: 10) {
                    Text("PUSH DIAGNOSTICS")
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle(LuminousTheme.muted)
                    VStack(spacing: 10) {
                        infoRow(label: "Platform / Provider", value: "ios / apns")
                        infoRow(label: "API Env", value: environment.rawValue)
                        infoRow(label: "APNs Env", value: pushManager.apnsEnvironment)
                        infoRow(label: "Permission", value: "\(pushManager.authorizationStatus.rawValue)")
                        infoRow(label: "Shared Reminder", value: TogetherCoordinator.shared.privacySettings.sharedReminderEnabled ? "ON" : "OFF")
                        infoRow(label: "Token", value: pushManager.maskedTokenSummary)
                        infoRow(label: "Registration", value: pushManager.registrationState.summaryText)
                        if let regAt = pushManager.lastRegisteredAt {
                            infoRow(label: "Last Registered", value: regAt.formatted(date: .omitted, time: .standard))
                        }
                        if let fail = pushManager.lastFailureReason {
                            infoRow(label: "Last Failure", value: fail)
                        }
                        if let ev = pushManager.lastEventType {
                            infoRow(label: "Last Event", value: ev)
                        }
                        if let evAt = pushManager.lastEventAt {
                            infoRow(label: "Last Event At", value: evAt.formatted(date: .omitted, time: .standard))
                        }
                        HStack(spacing: 10) {
                            actionButton(title: "重新注册设备") {
                                Task { await pushManager.forceReregister() }
                            }
                            actionButton(title: "刷新推送状态", secondary: true) {
                                Task {
                                    await pushManager.refreshAuthorizationStatus()
                                    await pushManager.ensureRegisteredIfEnabled()
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(LuminousTheme.muted.opacity(0.08))
                    )
                }
                #endif
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.bottom, LuminousSpacing.extraLarge)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(LuminousTypography.eyebrow)
                .foregroundStyle(LuminousTheme.muted)
            Spacer()
            Text(value)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(LuminousTheme.ink)
        }
    }

    private func actionButton(title: String, secondary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(LuminousTypography.eyebrow.weight(.medium))
                .foregroundStyle(secondary ? LuminousTheme.ink : LuminousTheme.onPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(secondary ? LuminousTheme.muted.opacity(0.16) : LuminousTheme.forest)
                )
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
    }

    private func makeClient() -> APIClient {
        let customURL = environment == .local ? URL(string: customLocalURLString.trimmingCharacters(in: .whitespacesAndNewlines)) : nil
        return APIClient(configuration: APIConfiguration.default(environment: environment, customBaseURL: customURL))
    }

    private func runAuthAction(isRegister: Bool) {
        guard !isBusy else { return }
        isBusy = true
        statusMessage = nil
        let auth = AuthService(client: makeClient())
        Task {
            do {
                let s = isRegister ? try await auth.registerAnonymous() : try await auth.authenticateExistingDevice()
                await MainActor.run {
                    session = s
                    statusMessage = isRegister ? "匿名设备注册成功" : "P-256 质询签名认证成功"
                    isBusy = false
                }
            } catch {
                await MainActor.run {
                    statusMessage = error.localizedDescription
                    isBusy = false
                }
            }
        }
    }

    private func runRefresh() {
        guard !isBusy else { return }
        isBusy = true
        let auth = AuthService(client: makeClient())
        Task {
            do {
                let s = try await auth.refreshSession()
                await MainActor.run {
                    session = s
                    statusMessage = "Token 刷新成功"
                    isBusy = false
                }
            } catch {
                await MainActor.run {
                    statusMessage = error.localizedDescription
                    isBusy = false
                }
            }
        }
    }

    private func runLogout() {
        guard !isBusy else { return }
        isBusy = true
        let auth = AuthService(client: makeClient())
        Task {
            try? await auth.logout()
            await MainActor.run {
                session = nil
                pairingStatus = nil
                statusMessage = "已退出并吊销会话"
                isBusy = false
            }
        }
    }

    private func runPairing(_ op: @escaping (PairingService) async throws -> PairingStatusPayload) {
        guard !isBusy else { return }
        isBusy = true
        let pairing = PairingService(client: makeClient(), identity: DeviceIdentityService())
        Task {
            do {
                let res = try await op(pairing)
                await MainActor.run {
                    pairingStatus = res
                    statusMessage = "绑定状态：\(res.status)"
                    isBusy = false
                }
            } catch {
                await MainActor.run {
                    statusMessage = error.localizedDescription
                    isBusy = false
                }
            }
        }
    }

    private func generateQRCode(from text: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
#endif
