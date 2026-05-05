import SwiftUI
import UIKit

/// "Continue with Google" button. Drives the entire OIDC flow:
///  - obtains an id_token via GIDSignIn
///  - submits to either login or registration depending on `mode`
///  - signs the user in on success
///  - re-renders a continuation flow on missing-trait recovery
struct GoogleSignInButton: View {
    enum Mode { case login(flowId: String); case register(flowId: String) }
    let mode: Mode
    let onSignedIn: (String) -> Void
    let onContinue: (Flow) -> Void

    @State private var inFlight = false
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: 4) {
            Button(action: { Task { await go() } }) {
                Label("Continue with Google", systemImage: "g.circle.fill")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.bordered)
            .disabled(inFlight)
            .accessibilityIdentifier("continueWithGoogle")

            if let errorText {
                Text(errorText).font(.caption).foregroundStyle(.red)
            }
        }
    }

    @MainActor
    private func go() async {
        inFlight = true; defer { inFlight = false }
        let presenter = UIApplication.shared.topMostViewController()
        let client = GoogleSignInClient()
        do {
            let result: OIDCStepResult
            switch mode {
            case .login(let id):
                result = try await client.submitToLogin(flowId: id, presenter: presenter)
            case .register(let id):
                result = try await client.submitToRegistration(flowId: id, traits: nil, presenter: presenter)
            }
            switch result {
            case .signedIn(let env): onSignedIn(env.sessionToken)
            case .continueFlow(let flow): onContinue(flow)
            }
        } catch {
            errorText = "\(error)"
        }
    }
}

extension UIApplication {
    /// Reaches the topmost view controller on the foreground scene's key
    /// window. Used as the presenter for the GIDSignIn account chooser.
    /// Internal (default) access so SettingsView can reuse it in Task 7.
    @MainActor
    func topMostViewController() -> UIViewController? {
        guard let scene = connectedScenes.first as? UIWindowScene,
              let root = scene.keyWindow?.rootViewController else { return nil }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        return top
    }
}
