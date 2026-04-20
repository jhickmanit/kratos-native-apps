import SwiftUI

struct LoginView: View {
    @EnvironmentObject var state: AppState
    @State private var flow: Flow?
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let flow {
                    UINodeRenderer(ui: flow.ui,
                                   groups: [.password, .default]) { payload in
                        submit(payload: payload, flowId: flow.id)
                    }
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
                let env = try await LoginClient().submitPassword(
                    flowId: flowId,
                    identifier: payload["identifier"] ?? "",
                    password: payload["password"] ?? "",
                    csrfToken: payload["csrf_token"]
                )
                state.onSignedIn(token: env.sessionToken)
            } catch FlowError.validation(let updatedFlow) {
                self.flow = updatedFlow
            } catch {
                self.errorText = "\(error)"
            }
        }
    }
}
