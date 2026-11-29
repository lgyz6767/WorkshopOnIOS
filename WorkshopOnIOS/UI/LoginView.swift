import SwiftUI

struct LoginView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var colorScheme

    let onDone: () -> Void

    @State private var username = ""
    @State private var password = ""
    @State private var code = ""
    @State private var status = ""
    @State private var errorText: String?
    @State private var busy = false
    @State private var flow: SteamAuthFlow?
    @State private var pendingType: SteamGuardType?

    private var p: Palette { Palette(colorScheme) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                credentialCard

                if let pendingType {
                    guardCard(pendingType)
                }

                actionCard

                if !status.isEmpty || errorText != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        if let errorText {
                            Text(errorText)
                                .font(.system(size: 12))
                                .foregroundColor(p.error)
                        }
                        if !status.isEmpty {
                            Text(status)
                                .font(.system(size: 12))
                                .foregroundColor(p.onSurfaceVariant)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .panel(p)
                }

                Text("密码只会用 Steam 公钥加密后发送到 Steam 服务器，本机不保存密码。登录成功后保存的是可撤销的刷新令牌。")
                    .font(.system(size: 11))
                    .foregroundColor(p.onSurfaceVariant)
                    .padding(.horizontal, 4)
            }
            .frame(width: Layout.contentWidth, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 84)
            .padding(.bottom, 100)
        }
    }

    private var credentialCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("账号密码")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)
            field("Steam 账号", text: $username)
            secureField("密码", text: $password)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private func guardCard(_ type: SteamGuardType) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(type.displayText)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.onSurface)
            field("验证码", text: $code)
            PrimaryButton(p, title: "提交验证码", icon: "checkmark") {
                submitCode()
            }
            .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty || busy)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            PrimaryButton(p, title: flow == nil ? "登录" : "我已完成确认，继续", icon: "person.badge.key") {
                if flow == nil {
                    startLogin()
                } else {
                    poll()
                }
            }
            .disabled(busy || (flow == nil && (username.isEmpty || password.isEmpty)))
            if busy {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在与 Steam 通信…")
                        .font(.system(size: 12))
                        .foregroundColor(p.onSurfaceVariant)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(p)
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .font(.system(size: 14))
            .foregroundColor(p.onSurface)
            .autocapitalization(.none)
            .disableAutocorrection(true)
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(GlassBackdrop(cornerRadius: 24, tint: p.surface, tintAlpha: p.dark ? 0.2 : 0.16))
            .overlay(Capsule().stroke(p.glassBorder, lineWidth: 1))
            .clipShape(Capsule())
    }

    private func secureField(_ placeholder: String, text: Binding<String>) -> some View {
        SecureField(placeholder, text: text)
            .font(.system(size: 14))
            .foregroundColor(p.onSurface)
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(GlassBackdrop(cornerRadius: 24, tint: p.surface, tintAlpha: p.dark ? 0.2 : 0.16))
            .overlay(Capsule().stroke(p.glassBorder, lineWidth: 1))
            .clipShape(Capsule())
    }

    private func startLogin() {
        busy = true
        errorText = nil
        status = "正在连接 Steam…"
        let client = SteamAuthClient(logger: { line in
            Task { @MainActor in status = line }
        })
        Task {
            do {
                let result = try await client.beginLogin(
                    username: username.trimmingCharacters(in: .whitespaces),
                    password: password,
                    guardData: nil
                )
                await MainActor.run {
                    flow = result
                    password = ""
                    if let challenge = result.challenges.first(where: { $0.type.requiresCodeEntry }) {
                        pendingType = challenge.type
                        status = "请输入\(challenge.type.displayText)"
                    } else if result.challenges.contains(where: { $0.type == .deviceConfirmation }) {
                        status = "请在手机 Steam App 里确认登录，然后点「我已完成确认，继续」"
                    } else {
                        status = "正在等待 Steam 确认…"
                    }
                    busy = false
                }
            } catch {
                await MainActor.run {
                    errorText = Self.describe(error)
                    status = ""
                    busy = false
                }
            }
        }
    }

    private func submitCode() {
        guard let flow, let pendingType else { return }
        busy = true
        errorText = nil
        Task {
            do {
                try await flow.submitGuardCode(pendingType, code: code.trimmingCharacters(in: .whitespaces))
                await MainActor.run {
                    status = "验证码已提交，等待确认…"
                    busy = false
                }
                await finish(flow)
            } catch {
                await MainActor.run {
                    errorText = Self.describe(error)
                    busy = false
                }
            }
        }
    }

    private func poll() {
        guard let flow else { return }
        busy = true
        Task { await finish(flow) }
    }

    private func finish(_ flow: SteamAuthFlow) async {
        do {
            let result = try await flow.awaitResult(maxAttempts: 60)
            let account = StoredAccount(
                accountName: result.accountName,
                steamId: result.steamId,
                refreshToken: result.refreshToken,
                machineName: SteamDefaults.machineName
            )
            await MainActor.run {
                app.saveAccount(account)
                status = "已登录：\(result.accountName)"
                busy = false
                onDone()
            }
        } catch {
            await MainActor.run {
                errorText = Self.describe(error)
                busy = false
            }
        }
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? SteamProtocolError, let text = error.errorDescription {
            return text
        }
        if let error = error as? CryptoError, let text = error.errorDescription {
            return text
        }
        return error.localizedDescription
    }
}
