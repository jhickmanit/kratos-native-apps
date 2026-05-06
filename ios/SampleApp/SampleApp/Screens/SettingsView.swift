import SwiftUI
import GoogleSignIn
import AuthenticationServices

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var flow: Flow?
    @State private var needsReauth = false
    @State private var errorText: String?
    @State private var oidcMessage: String?

    private let appleProviderId = "apple"

    /// Heuristic: if the flow contains an unlink button for the given provider
    /// id, the account is currently linked. Kratos exposes `unlink` / `link`
    /// button nodes in the OIDC group.
    private func isLinked(provider: String) -> Bool {
        guard let flow else { return false }
        return flow.ui.nodes.contains { node in
            guard node.group == .oidc, case let .input(attrs) = node.attributes else { return false }
            return attrs.name == "unlink" && attrs.value?.stringValue == provider
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if needsReauth {
                    Text("Re-authentication required. Sign out and sign back in to continue.")
                        .padding()
                } else if let flow {
                    VStack(alignment: .leading, spacing: 16) {
                        // Connected accounts section
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Connected accounts").font(.headline)
                            let googleProvider = GoogleSignInClient.defaultProviderId
                            Button(isLinked(provider: googleProvider) ? "Unlink Google" : "Link Google") {
                                Task { await toggleGoogle(flowId: flow.id) }
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier(isLinked(provider: googleProvider) ? "unlinkGoogle" : "linkGoogle")
                            Button(isLinked(provider: appleProviderId) ? "Unlink Apple" : "Link Apple") {
                                Task { await toggleApple(flowId: flow.id) }
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier(isLinked(provider: appleProviderId) ? "unlinkApple" : "linkApple")
                            if let oidcMessage { Text(oidcMessage).font(.caption).foregroundStyle(.secondary) }
                        }
                        Divider()
                        UINodeRenderer(
                            ui: flow.ui,
                            groups: [.password, .profile, .default],
                            submitLabels: [
                                .profile: "Save profile",
                                .password: "Change password"
                            ]
                        ) { payload in
                            submit(payload: payload, flowId: flow.id)
                        }
                    }
                    .padding(.horizontal)
                } else if let errorText {
                    Text(errorText).foregroundStyle(.red).padding()
                } else {
                    ProgressView().task { await loadFlow() }
                }
            }
            .navigationTitle("Settings")
        }
    }

    private func loadFlow() async {
        do {
            guard let token = try state.sessionStore.load() else {
                errorText = "no session"; return
            }
            flow = try await SettingsClient().initSettingsFlow(sessionToken: token)
        } catch FlowError.requiresAAL {
            needsReauth = true
        } catch {
            errorText = "\(error)"
        }
    }

    @MainActor
    private func toggleGoogle(flowId: String) async {
        guard let token = try? state.sessionStore.load() else { return }
        let settings = SettingsClient()
        let providerId = GoogleSignInClient.defaultProviderId
        do {
            if isLinked(provider: providerId) {
                let updated = try await settings.submitOIDCUnlink(
                    flowId: flowId, provider: providerId, sessionToken: token
                )
                self.flow = updated
                self.oidcMessage = "Google unlinked."
            } else {
                // For linking we need a fresh id_token first.
                let nonce = RawNonce.generate()
                let presenter = UIApplication.shared.topMostViewController()
                let idToken = try await GIDSignInTokenProvider().requestIDToken(presenter: presenter, nonce: nonce)
                let updated = try await settings.submitOIDCLink(
                    flowId: flowId, provider: providerId,
                    idToken: idToken.jwt, nonce: idToken.nonce,
                    sessionToken: token
                )
                self.flow = updated
                self.oidcMessage = "Google linked."
            }
        } catch {
            self.oidcMessage = "Failed: \(error)"
        }
    }

    @MainActor
    private func toggleApple(flowId: String) async {
        guard let token = try? state.sessionStore.load() else { return }
        let settings = SettingsClient()
        do {
            if isLinked(provider: appleProviderId) {
                let updated = try await settings.submitOIDCUnlink(
                    flowId: flowId, provider: appleProviderId, sessionToken: token
                )
                self.flow = updated
                self.oidcMessage = "Apple unlinked."
            } else {
                // For linking we need a fresh id_token first.
                let nonce = RawNonce.generate()
                let presenter = UIApplication.shared.topMostViewController()?.view.window
                let appleToken = try await ASAuthorizationTokenProvider().requestIDToken(
                    presenter: presenter, nonce: nonce
                )
                let updated = try await settings.submitOIDCLink(
                    flowId: flowId, provider: appleProviderId,
                    idToken: appleToken.jwt, nonce: appleToken.nonce,
                    sessionToken: token
                )
                self.flow = updated
                self.oidcMessage = "Apple linked."
            }
        } catch {
            self.oidcMessage = "Failed: \(error)"
        }
    }

    private func submit(payload: [String: String], flowId: String) {
        Task {
            do {
                guard let token = try state.sessionStore.load() else { return }
                if let newPw = payload["password"], !newPw.isEmpty {
                    _ = try await SettingsClient().submitPasswordChange(
                        flowId: flowId, newPassword: newPw,
                        csrfToken: payload["csrf_token"], sessionToken: token
                    )
                } else {
                    let traits = IdentityTraits(
                        email: payload["traits.email"] ?? "",
                        name: .init(
                            first: payload["traits.name.first"],
                            last: payload["traits.name.last"]
                        ),
                        newsletter: nil,
                        enterprise: nil
                    )
                    _ = try await SettingsClient().submitTraitUpdate(
                        flowId: flowId, traits: traits,
                        csrfToken: payload["csrf_token"], sessionToken: token
                    )
                }
                await loadFlow()
            } catch FlowError.requiresAAL {
                needsReauth = true
            } catch FlowError.validation(let updated) {
                self.flow = updated
            } catch {
                errorText = "\(error)"
            }
        }
    }
}
