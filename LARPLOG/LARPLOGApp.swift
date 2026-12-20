import SwiftUI

@main
struct LARPLOGApp: App {
    @StateObject private var spoofer = Spoofer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(spoofer)
                .preferredColorScheme(.dark)
                .tint(Neon.purple)
        }
    }
}

enum Screen: Hashable {
    case location, setup
}

struct RootView: View {
    @State private var path: [Screen] = []

    var body: some View {
        NavigationStack(path: $path) {
            HomeView(open: { path.append($0) })
                .navigationDestination(for: Screen.self) { screen in
                    switch screen {
                    case .location: LocationLarpView(openSetup: { path.append(.setup) })
                    case .setup: SetupView()
                    }
                }
        }
    }
}

struct HomeView: View {
    let open: (Screen) -> Void
    @EnvironmentObject var spoofer: Spoofer

    var body: some View {
        ZStack {
            Neon.black.ignoresSafeArea()
            RadialGradient(colors: [Neon.deepPurple.opacity(0.35), .clear], center: .top, startRadius: 10, endRadius: 420)
                .ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                Image("Wordmark")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 240)
                    .shadow(color: Neon.purple.opacity(0.6), radius: 12)
                Text("Pick a module")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Neon.muted)
                Spacer()
                NeonButton(title: "LOCATION LARP", subtitle: spoofer.isActive ? "Running · \(spoofer.status.headline)" : "Move your iPhone's location") {
                    open(.location)
                }
                NeonButton(title: "SETUP", subtitle: spoofer.isReady ? "Ready" : "One-time steps", accent: Neon.chalk) {
                    open(.setup)
                }
                Spacer()
            }
            .padding(24)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
