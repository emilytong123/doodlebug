import SwiftUI

#if DEBUG

#Preview("Chooser") {
    ChooserView(model: AppModel())
}

#Preview("AR start") {
    ARStartView(model: AppModel())
}

#Preview("Paint by Numbers") {
    PaintByNumbersView(model: AppModel())
}

#Preview("Trace HUD") {
    TraceView(model: AppModel())
}

#Preview("How to use") {
    HelpView()
}

#endif
