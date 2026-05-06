import SwiftUI

struct RegisterView: View {
    @EnvironmentObject var state: AppState
    @State private var flow: Flow?
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let flow {
                    VStack(alignment: .leading, spacing: 16) {
                        GoogleSignInButton(
                            mode: .register(flowId: flow.id),
                            onSignedIn: { token in state.onSignedIn(token: token) },
                            onContinue: { updated in self.flow = updated }
                        )
                        SignInWithAppleButton(
                            mode: .register(flowId: flow.id),
                            onSignedIn: { token in state.onSignedIn(token: token) },
                            onContinue: { updated in self.flow = updated }
                        )
                        Divider()
                        UINodeRenderer(
                            ui: flow.ui,
                            groups: [.password, .profile, .default],
                            submitLabels: [.password: "Create account"]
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
            .navigationTitle("Register")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Sign in") { state.screen = .login }
                }
            }
        }
    }

    private func loadFlow() async {
        do { flow = try await RegisterClient().initRegistrationFlow() }
        catch { errorText = "\(error)" }
    }

    private func submit(payload: [String: String], flowId: String) {
        Task {
            let traits = IdentityTraits(
                email: payload["traits.email"] ?? "",
                name: .init(
                    first: payload["traits.name.first"],
                    last: payload["traits.name.last"]
                ),
                newsletter: nil,
                enterprise: nil
            )
            do {
                let env = try await RegisterClient().submitPassword(
                    flowId: flowId,
                    traits: traits,
                    password: payload["password"] ?? "",
                    csrfToken: payload["csrf_token"]
                )
                state.onSignedIn(token: env.sessionToken)
            } catch FlowError.validation(let updated) {
                self.flow = updated
            } catch {
                self.errorText = "\(error)"
            }
        }
    }
}
