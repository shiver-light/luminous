import SwiftUI

struct BetweenUsEntryView: View {
    @ObservedObject var coordinator: TogetherCoordinator
    @State private var showingAcceptSheet = false
    @State private var showingScanner = false
    @State private var showingSuccess = false
    @State private var inviteCodeInput = ""
    @State private var pendingConfirmCode: String?
    @State private var showingUnpairConfirm = false
    @State private var copiedFeedback = false

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                if showingSuccess && coordinator.isPaired {
                    pairingSuccessBody
                } else if coordinator.isPaired {
                    partnerDetailBody
                } else if coordinator.relationshipState == .invitationPending,
                          let invite = coordinator.pairingStatus,
                          let code = invite.inviteCode, !code.isEmpty {
                    createInvitationBody(invite: invite, code: code)
                } else {
                    unboundBody
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
        }
        .navigationTitle("彼此")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if coordinator.relationshipState == .unregistered {
                await coordinator.enableBetweenUsAndRefresh()
            } else {
                await coordinator.refreshOnForeground()
            }
        }
        .sheet(isPresented: $showingAcceptSheet) {
            acceptInvitationSheet
        }
        .sheet(isPresented: $showingScanner) {
            QRScannerSheet { code in
                inviteCodeInput = code
                pendingConfirmCode = code
            }
        }
        .alert("确认绑定拍摄伙伴？", isPresented: Binding(
            get: { pendingConfirmCode != nil },
            set: { if !$0 { pendingConfirmCode = nil } }
        )) {
            Button("取消", role: .cancel) { pendingConfirmCode = nil }
            Button("接受") {
                if let code = pendingConfirmCode {
                    pendingConfirmCode = nil
                    Task {
                        let ok = await coordinator.acceptInvitation(codeOrQR: code)
                        if ok {
                            showingAcceptSheet = false
                            showingSuccess = true
                        }
                    }
                }
            }
        } message: {
            Text("确认与对方建立彼此拍摄关系。每天依然共享唯一一次快门机会。")
        }
        .confirmationDialog("解除绑定", isPresented: $showingUnpairConfirm, titleVisibility: .visible) {
            Button("确认解除绑定", role: .destructive) {
                Task { _ = await coordinator.dissolvePairing() }
            }
            Button("保留原样", role: .cancel) {}
        } message: {
            Text("解除后无法继续共同拍摄；个人摄影作品保持不变，已保存的共同作品将保留，且不会重置今日快门。")
        }
    }

    private var unboundBody: some View {
        VStack(spacing: 24) {
            Text("BETWEEN US")
                .font(.system(size: 11, weight: .medium))
                .tracking(3)
                .foregroundStyle(.secondary)

            InterlockingCirclesGlyph(width: 88)
                .padding(.vertical, 12)

            VStack(spacing: 10) {
                Text("想和你一起记录世界。")
                    .font(.system(size: 24, design: .serif))
                    .multilineTextAlignment(.center)
                Text("一天，两次快门，一张共同的照片。")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if let err = coordinator.errorMessage {
                Text(err)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 14) {
                Button {
                    Task { await coordinator.createInvitation() }
                } label: {
                    Text(coordinator.isBusy ? "正在创建邀请..." : "创建邀请")
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .disabled(coordinator.isBusy)

                Button {
                    showingAcceptSheet = true
                } label: {
                    Text("接受邀请")
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            .padding(.top, 12)
        }
    }

    private func createInvitationBody(invite: PairingStatusPayload, code: String) -> some View {
        let groupedCode = Self.formatCode(code)
        let qrContent = (invite.qrPayload?.isEmpty == false ? invite.qrPayload! : "luminous://pair?code=\(code)")
        return VStack(spacing: 20) {
            Text("BETWEEN US")
                .font(.system(size: 11, weight: .medium))
                .tracking(3)
                .foregroundStyle(.secondary)
            Text("An Invitation")
                .font(.system(size: 13, design: .serif))
                .foregroundStyle(.secondary)

            LocalQRCodeView(payload: qrContent, size: 184)
                .padding(.vertical, 6)

            Text(groupedCode)
                .font(.system(size: 24, weight: .medium, design: .monospaced))
                .tracking(2)

            if let expiresAt = invite.expiresAt {
                Text("有效期至 \(expiresAt)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                ShareLink(
                    item: "想和你一起记录世界。\n邀请码：\(code)\n\nBETWEEN US\nLuminous"
                ) {
                    Text("分享邀请")
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    UIPasteboard.general.string = code
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    copiedFeedback = true
                } label: {
                    Text(copiedFeedback ? "已复制邀请码" : "复制邀请码")
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)

                Button("取消邀请") {
                    Task { _ = await coordinator.dissolvePairing() }
                }
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
            }
        }
    }

    private var pairingSuccessBody: some View {
        VStack(spacing: 24) {
            Text("BETWEEN US")
                .font(.system(size: 11, weight: .medium))
                .tracking(3)
                .foregroundStyle(.secondary)

            HStack(spacing: 16) {
                Text(coordinator.partnerDisplayInitial)
                    .font(.system(size: 14, design: .serif))
                InterlockingCirclesGlyph(width: 92, animateOverlap: true)
                Text(coordinator.displayName)
                    .font(.system(size: 14, design: .serif))
            }

            if let pairedAt = coordinator.pairingStatus?.pairedAt {
                Text(String(pairedAt.prefix(10)))
                    .font(.system(size: 12, design: .serif))
                    .foregroundStyle(.secondary)
            }

            Text("从今天开始，一起看。")
                .font(.system(size: 22, design: .serif))

            Text("开始今日摄影 / 明天开始")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            Button("完成") {
                showingSuccess = false
            }
            .buttonStyle(.borderedProminent)
            .frame(minHeight: 44)
        }
    }

    private var partnerDetailBody: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(spacing: 14) {
                Text("BETWEEN US")
                    .font(.system(size: 11, weight: .medium))
                    .tracking(3)
                    .foregroundStyle(.secondary)

                InterlockingCirclesGlyph(width: 88)

                Text("\(coordinator.displayName)  ·  \(coordinator.partnerDisplayInitial)")
                    .font(.system(size: 20, design: .serif))

                if let pairedAt = coordinator.pairingStatus?.pairedAt {
                    Text("绑定于 \(String(pairedAt.prefix(10)))")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)

            Divider()

            HStack {
                Text("共同作品")
                Spacer()
                Text("\(coordinator.sharedArtworks.count) 幅")
                    .foregroundStyle(.secondary)
            }

            if let session = coordinator.currentSession {
                HStack {
                    Text("今日共同命题")
                    Spacer()
                    Text(session.promptTitle)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                Text("共同摄影设置")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker("摄影方式", selection: Binding(
                    get: { coordinator.selectedMode },
                    set: { coordinator.selectCaptureMode($0) }
                )) {
                    ForEach(TogetherCaptureMode.allCases, id: \.self) { m in
                        Text(m.title).tag(m)
                    }
                }
                .pickerStyle(.segmented)

                Picker("灵感方式", selection: $coordinator.selectionMode) {
                    ForEach(coordinator.availableSelectionModes(), id: \.self) { sel in
                        Text(sel.title).tag(sel)
                    }
                }

                Text(coordinator.selectionMode.ruleDescription)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                HStack {
                    Text("摄影频率")
                    Spacer()
                    Text(coordinator.cadenceState?.cadenceMode ?? "occasional")
                        .foregroundStyle(.secondary)
                }

                if let ts = coordinator.togetherSession {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("状态：\(coordinator.eligibilityBanner(localEligible: true).rawValue) · rev \(ts.revision)")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        if let resolved = ts.myResolvedPrompt {
                            if let from = resolved.fromLabel {
                                Text("\(from) · \(resolved.promptTitle)")
                                    .font(.system(size: 16, design: .serif))
                            } else {
                                Text(resolved.promptTitle)
                                    .font(.system(size: 16, design: .serif))
                            }
                        } else if let candidates = ts.myCandidates, !candidates.isEmpty {
                            ForEach(candidates) { cand in
                                Button {
                                    Task { await coordinator.submitTogetherChoice(cand.promptId) }
                                } label: {
                                    HStack {
                                        Text(cand.promptTitle)
                                        Spacer()
                                        if ts.myChoiceId == cand.promptId {
                                            Text("已选")
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(minHeight: 44)
                                }
                                .buttonStyle(.bordered)
                                .disabled(ts.myChoiceId != nil || coordinator.isBusy)
                            }
                        }
                        if ts.status == "waiting_partner" || ts.selectionLockedAt == nil {
                            Button("退出转个人（保留原有个人题，不重抽）") {
                                Task { await coordinator.cancelTogetherSession() }
                            }
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Button("开始今日摄影 / 预约") {
                        Task { await coordinator.startOrJoinTogetherSession(localEligible: true) }
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(minHeight: 44)
                }
            }

            Divider()

            NavigationLink("共享信息与隐私") {
                SharedPrivacySettingsView(coordinator: coordinator)
            }
            .frame(minHeight: 44)

            if let err = coordinator.errorMessage {
                Text(err)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Button("解除绑定", role: .destructive) {
                showingUnpairConfirm = true
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.top, 16)
        }
    }

    private var acceptInvitationSheet: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("接受邀请")
                    .font(.system(size: 24, design: .serif))

                TextField("输入 8 位邀请码", text: $inviteCodeInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 20, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .padding()
                    .background(Color.secondary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                HStack(spacing: 12) {
                    Button("粘贴") {
                        if let text = UIPasteboard.general.string {
                            inviteCodeInput = PairingService.parseInviteCode(from: text) ?? text
                        }
                    }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)

                    Button("扫描二维码") {
                        showingScanner = true
                    }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                }

                if let err = coordinator.errorMessage {
                    Text(err)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }

                Button {
                    if let parsed = PairingService.parseInviteCode(from: inviteCodeInput) {
                        pendingConfirmCode = parsed
                    }
                } label: {
                    Text("确认加入")
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .disabled(PairingService.parseInviteCode(from: inviteCodeInput) == nil || coordinator.isBusy)

                Spacer()
            }
            .padding(24)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { showingAcceptSheet = false }
                }
            }
        }
    }

    private static func formatCode(_ code: String) -> String {
        let cleaned = code.uppercased().filter { $0.isLetter || $0.isNumber }
        guard cleaned.count == 8 else { return cleaned }
        let mid = cleaned.index(cleaned.startIndex, offsetBy: 4)
        return "\(cleaned[..<mid]) \(cleaned[mid...])"
    }
}

struct SharedPrivacySettingsView: View {
    @ObservedObject var coordinator: TogetherCoordinator

    var body: some View {
        Form {
            Section {
                Text("个人作品保存在本机。参与共同摄影时，仅你选择共享的作品及必要信息会同步给拍摄伙伴；上传副本默认剥离 GPS 与敏感 EXIF。")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Section("默认必需同步信息") {
                LabeledContent("参与者显示名称", value: coordinator.displayName)
                LabeledContent("共同命题与拍摄时间", value: "同步")
                LabeledContent("FilmStock 与 CHROMA", value: "显影后同步")
            }

            Section("可选信息（默认关闭）") {
                Toggle("城市", isOn: binding(\.shareCity))
                Toggle("天气", isOn: binding(\.shareWeather))
                Toggle("温度", isOn: binding(\.shareTemperature))
                Toggle("拍摄方向", isOn: binding(\.shareDirection))
                Toggle("拍摄姿态", isOn: binding(\.shareOrientation))
                Toggle("设备型号", isOn: binding(\.shareDeviceModel))
            }

            Section("匿名身份说明") {
                Text("当前版本采用匿名设备密钥身份，暂不支持跨设备账号找回；卸载重装后将生成新的匿名身份。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("共享信息")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func binding(_ keyPath: WritableKeyPath<TogetherPrivacySettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { coordinator.privacySettings[keyPath: keyPath] },
            set: { newValue in
                var copy = coordinator.privacySettings
                copy[keyPath: keyPath] = newValue
                coordinator.savePrivacySettings(copy)
            }
        )
    }
}
