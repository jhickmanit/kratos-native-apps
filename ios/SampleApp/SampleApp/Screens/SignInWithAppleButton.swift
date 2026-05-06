import SwiftUI
import AuthenticationServices
import UIKit

/// "Sign in with Apple" button — wraps Apple's official
/// `ASAuthorizationAppleIDButton` so the visual treatment matches Apple's
/// guidelines exactly. Drives the same OIDC flow as `GoogleSignInButton`.
struct SignInWithAppleButton: View {
    enum Mode { case login(flowId: String); case register(flowId: String) }
    let mode: Mode
    let onSignedIn: (String) -> Void
    let onContinue: (Flow) -> Void

    @State private var inFlight = false
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: 4) {
            AppleButtonRepresentable(inFlight: inFlight) {
                Task { await go() }
            }
            .frame(height: 44)

            if let errorText {
                Text(errorText).font(.caption).foregroundStyle(.red)
            }
        }
    }

    @MainActor
    private func go() async {
        inFlight = true; defer { inFlight = false }
        let presenter = UIApplication.shared.topMostViewController()?.view.window
        let client = AppleSignInClient()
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

private struct AppleButtonRepresentable: UIViewRepresentable {
    let inFlight: Bool
    let action: () -> Void

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .signIn, style: .black)
        button.addTarget(context.coordinator,
                         action: #selector(Coordinator.tap),
                         for: .touchUpInside)
        button.accessibilityIdentifier = "signInWithApple"
        return button
    }

    func updateUIView(_ uiView: ASAuthorizationAppleIDButton, context: Context) {
        uiView.isEnabled = !inFlight
        context.coordinator.action = action
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    final class Coordinator {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func tap() { action() }
    }
}
