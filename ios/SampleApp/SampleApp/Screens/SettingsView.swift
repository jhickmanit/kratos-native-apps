import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var flow: Flow?
    @State private var needsReauth = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if needsReauth {
                    Text("Re-authentication required. Sign out and sign back in to continue.")
                        .padding()
                } else if let flow {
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
