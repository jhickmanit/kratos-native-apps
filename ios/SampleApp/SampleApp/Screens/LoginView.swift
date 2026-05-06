import SwiftUI

struct LoginView: View {
    @EnvironmentObject var state: AppState
    @State private var flow: Flow?
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let flow {
                    VStack(alignment: .leading, spacing: 16) {
                        GoogleSignInButton(
                            mode: .login(flowId: flow.id),
                            onSignedIn: { token in state.onSignedIn(token: token) },
                            onContinue: { updated in self.flow = updated }
                        )
                        SignInWithAppleButton(
                            mode: .login(flowId: flow.id),
                            onSignedIn: { token in state.onSignedIn(token: token) },
                            onContinue: { updated in self.flow = updated }
                        )
                        Divider()
                        // Include `identifier_first` so the initial identifier
                        // field renders; `password` for the second step.
                        UINodeRenderer(
                            ui: flow.ui,
                            groups: [.identifierFirst, .password, .default],
                            submitLabels: [
                                .identifierFirst: "Continue",
                                .password: "Sign in"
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
            .navigationTitle("Sign in")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Register") { state.screen = .register }
                }
            }
        }
    }

    private func loadFlow() async {
        do { flow = try await LoginClient().initLoginFlow() }
        catch { errorText = "\(error)" }
    }

    private func submit(payload: [String: String], flowId: String) {
        Task {
            do {
                let result = try await LoginClient().submit(flowId: flowId, payload: payload)
                switch result {
                case .signedIn(let env):
                    state.onSignedIn(token: env.sessionToken)
                case .continueFlow(let updatedFlow):
                    self.flow = updatedFlow
                }
            } catch {
                self.errorText = "\(error)"
            }
        }
    }
}
