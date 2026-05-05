import SwiftUI
import GoogleSignIn

@main
struct SampleApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(state)
                .onOpenURL { url in
                    GIDSignIn.sharedInstance.handle(url)
                }
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var screen: Screen = .login
    let sessionStore: SessionStore

    enum Screen: Equatable {
        case login
        case register
        case signedIn
    }

    init(sessionStore: SessionStore = KeychainSession()) {
        self.sessionStore = sessionStore
        if CommandLine.arguments.contains("-reset-session") {
            try? sessionStore.clear()
        }
        if (try? sessionStore.load()) != nil {
            self.screen = .signedIn
        }
    }

    func onSignedIn(token: String) {
        try? sessionStore.save(token: token)
        screen = .signedIn
    }

    func signOut() {
        try? sessionStore.clear()
        screen = .login
    }
}

struct RootView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        switch state.screen {
        case .login:     LoginView()
        case .register:  RegisterView()
        case .signedIn:  SignedInHomeView()
        }
    }
}
