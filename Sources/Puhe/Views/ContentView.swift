import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Group {
            if appState.isSetupComplete {
                MainView()
            } else {
                SetupView()
            }
        }
        .frame(width: 480, height: 560)
        .onAppear {
            appState.checkSetupStatus()
        }
    }
}
