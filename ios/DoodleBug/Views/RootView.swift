import SwiftUI

struct RootView: View {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if model.screen == .trace {
                TraceView(model: model)
                    .transition(.opacity)
            } else {
                HomeView(model: model)
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.26), value: model.screen)
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                model.resumeCamera()
            case .inactive, .background:
                model.pauseCamera()
            @unknown default:
                break
            }
        }
    }
}
