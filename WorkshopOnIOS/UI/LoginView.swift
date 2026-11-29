import SwiftUI

struct LoginView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.presentationMode) private var presentation

    @State private var username = ""
    @State private var password = ""
    @State private var code = ""
    @State private var status = ""
    @State private var errorText: String?
    @State private var busy = false
    @State private var flow: SteamAuthFlow?
    @State private var pendingType: SteamGuardType?

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("账号密码")) {
                    TextField("Steam 账号", text: $username)
                        .textContentType(.username)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    SecureField("密码", text: $password)
                        .textContentType(.password)
                }

                if let pendingType {
                    Section(header: Text(pendingType.displayText)) {
                        TextField("验证码", text: $code)
                            .keyboardType(.numberPad)
                        Button("提交验证码") { submitCode() }
                            .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                    }
                }

                Section {
                    Button {
                        if flow == nil {
                            startLogin()
                        } else {
                            poll()
                        }
                    } label: {
                        HStack {
                            if busy { ProgressView().padding(.trailing, 6) }
                            Text(flow == nil ? "登录" : "我已完成确认，继续")
                        }
                    }
                    .disabled(busy || (flow == nil && (username.isEmpty || password.isEmpty)))
                }

                if !status.isEmpty || errorText != nil {
                    Section {
                        if let errorText {
                            Text(errorText).font(.footnote).foregroundColor(.red)
                        }
                        if !status.isEmpty {
                            Text(status).font(.footnote).foregroundColor(Theme.subtle)
                        }
                    }
                }

                Section(footer: Text("密码只会用 Steam 公钥加密后发送到 Steam 服务器，本机不保存密码。登录成功后保存的是可撤销的刷新令牌。")) {
                    EmptyView()
                }
            }
            .navigationTitle("登录 Steam")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { presentation.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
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
                presentation.wrappedValue.dismiss()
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
