#if DEBUG
import SwiftUI

struct ServerConnectionView: View {
    @AppStorage("debugServerEnvironment") private var storedEnvironmentRaw = APIEnvironment.staging.rawValue
    #if targetEnvironment(simulator)
    @AppStorage("debugServerLocalURL") private var customLocalURLString = "http://127.0.0.1:8080"
    #else
    @AppStorage("debugServerLocalURL") private var customLocalURLString = "http://192.168.55.177:8080"
    #endif
    @State private var isTesting = false
    @State private var report: ServerConnectionReport?
    @State private var showTechnicalDetails = false

    private var selectedEnvironment: APIEnvironment {
        APIEnvironment(rawValue: storedEnvironmentRaw) ?? .staging
    }

    private var effectiveConfiguration: APIConfiguration {
        let customURL = selectedEnvironment == .local ? URL(string: customLocalURLString.trimmingCharacters(in: .whitespacesAndNewlines)) : nil
        return APIConfiguration.default(environment: selectedEnvironment, customBaseURL: customURL)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "DEVELOPER / NETWORK",
                    title: "服务器连接",
                    subtitle: "仅用于验证本地 Mac 或 Cloudflare Tunnel 连通性。核心摄影功能完全离线可用。"
                )

                EditorialSettingsSection(number: "01", englishTitle: "ENVIRONMENT", accessibilityTitle: "环境选择") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            ForEach(APIEnvironment.selectableDebugEnvironments, id: \.id) { env in
                                let isSelected = selectedEnvironment == env
                                Button {
                                    storedEnvironmentRaw = env.rawValue
                                    report = nil
                                } label: {
                                    Text(env.displayName)
                                        .font(LuminousTypography.control)
                                        .foregroundStyle(isSelected ? LuminousTheme.onPrimary : LuminousTheme.ink)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8)
                                                .fill(isSelected ? LuminousTheme.forest : LuminousTheme.muted.opacity(0.14))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text(effectiveConfiguration.baseURL.absoluteString)
                            .font(.system(size: 13, weight: .regular, design: .monospaced))
                            .foregroundStyle(LuminousTheme.muted)
                            .textSelection(.enabled)

                        if selectedEnvironment == .local {
                            TextField("http://192.168.55.177:8080", text: $customLocalURLString)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .font(.system(size: 13, design: .monospaced))
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(LuminousTheme.muted.opacity(0.12))
                                )
                        }

                        Text(selectedEnvironment.chineseDescription)
                            .font(LuminousTypography.eyebrow)
                            .foregroundStyle(LuminousTheme.muted)
                    }
                    .padding(16)
                }

                EditorialSettingsSection(number: "02", englishTitle: "STATUS", accessibilityTitle: "连接状态") {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(statusColor)
                                .frame(width: 8, height: 8)
                            Text(statusTitle)
                                .font(LuminousTypography.control)
                                .foregroundStyle(LuminousTheme.ink)
                            Spacer()
                            if let latency = report?.latencyMs {
                                Text("\(latency) ms")
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundStyle(LuminousTheme.muted)
                            }
                        }

                        if let report {
                            SettingsDivider()
                            statusRow(label: "数据库状态", value: report.isDatabaseReady ? "就绪 (/ready)" : "未就绪")
                            if let version = report.serviceVersion {
                                statusRow(label: "服务版本", value: version)
                            }
                            if let serverTime = report.serverTime {
                                statusRow(label: "服务器时间", value: serverTime)
                            }
                            if let errorMessage = report.errorMessage {
                                Text(errorMessage)
                                    .font(LuminousTypography.eyebrow)
                                    .foregroundStyle(LuminousTheme.muted)
                            }

                            DisclosureGroup(
                                isExpanded: $showTechnicalDetails,
                                content: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        statusRow(label: "HTTP 状态码", value: report.statusCode.map(String.init) ?? "-")
                                        statusRow(label: "Request ID", value: report.requestID ?? "-")
                                    }
                                    .padding(.top, 8)
                                },
                                label: {
                                    Text("技术详情")
                                        .font(LuminousTypography.eyebrow)
                                        .foregroundStyle(LuminousTheme.muted)
                                }
                            )
                        } else {
                            Text("点击下方按钮发起一次手动连通性探测。")
                                .font(LuminousTypography.eyebrow)
                                .foregroundStyle(LuminousTheme.muted)
                        }
                    }
                    .padding(16)
                }

                Button {
                    runConnectionTest()
                } label: {
                    HStack {
                        Spacer()
                        if isTesting {
                            ProgressView()
                                .tint(LuminousTheme.onPrimary)
                                .padding(.trailing, 6)
                        }
                        Text(isTesting ? "正在测试..." : "测试连接")
                            .font(LuminousTypography.control)
                        Spacer()
                    }
                    .foregroundStyle(LuminousTheme.onPrimary)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(LuminousTheme.forest)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isTesting)
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.bottom, LuminousSpacing.extraLarge)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }

    private var statusTitle: String {
        if isTesting {
            return "正在检测..."
        }
        guard let report else {
            return "未测试"
        }
        if report.isReachable && report.isDatabaseReady {
            return "已连接 · 服务与数据库就绪"
        }
        if report.isReachable {
            return "服务已连通 · 依赖未就绪"
        }
        return "连接失败"
    }

    private var statusColor: Color {
        if isTesting {
            return LuminousTheme.muted
        }
        guard let report else {
            return LuminousTheme.muted
        }
        if report.isReachable && report.isDatabaseReady {
            return LuminousTheme.forest
        }
        return Color(red: 0.71, green: 0.60, blue: 0.45)
    }

    private func statusRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(LuminousTypography.eyebrow)
                .foregroundStyle(LuminousTheme.muted)
            Spacer()
            Text(value)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(LuminousTheme.ink)
                .multilineTextAlignment(.trailing)
        }
    }

    private func runConnectionTest() {
        guard !isTesting else { return }
        isTesting = true
        let config = effectiveConfiguration
        let service = ServerHealthService(configuration: config)
        Task {
            let result = await service.testConnection()
            await MainActor.run {
                self.report = result
                self.isTesting = false
            }
        }
    }
}
#endif
