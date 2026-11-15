import SwiftUI
import ARKit
import SceneKit

struct ARViewContainer: UIViewRepresentable {
    let sceneView: ARSCNView
}

extension ARViewContainer {
    func makeUIView(context: Context) -> ARSCNView { sceneView }
    func updateUIView(_ uiView: ARSCNView, context: Context) {}
}
