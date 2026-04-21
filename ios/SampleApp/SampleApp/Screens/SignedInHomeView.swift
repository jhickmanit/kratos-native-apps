import SwiftUI

struct SignedInHomeView: View {
    @EnvironmentObject var state: AppState
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Signed in").font(.title)
                Button("Open settings") { showingSettings = true }
                Button("Sign out", role: .destructive) { state.signOut() }
            }
            .padding()
            .navigationTitle("Home")
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
        }
    }
}
