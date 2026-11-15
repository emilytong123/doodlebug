import SwiftUI

#if DEBUG

#Preview("Home") {
    HomeView(model: AppModel())
}

#Preview("Trace HUD") {
    TraceView(model: AppModel())
}

#Preview("How to use") {
    HelpView()
}

#endif
