import UIKit

#if DEBUG

/// A pretend reference photo used by the `-demo` launch argument, so the AR
/// screen can be screenshotted and iterated on without picking a photo.
enum DemoImage {
    /// Bundled reference used by `-demo-spongebob` for on-device tracing tests.
    static func spongebob() -> UIImage {
        UIImage(named: "SpongebobDemo") ?? make()
    }

    static func make() -> UIImage {
        let size = CGSize(width: 1200, height: 900)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            UIColor(white: 0.97, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))

            let ink = UIColor(red: 0.10, green: 0.11, blue: 0.14, alpha: 1)
            ink.setStroke()
            ink.setFill()

            let mug = UIBezierPath(roundedRect: CGRect(x: 300, y: 330, width: 380, height: 330), cornerRadius: 46)
            mug.lineWidth = 30
            mug.stroke()

            let handle = UIBezierPath()
            handle.move(to: CGPoint(x: 680, y: 400))
            handle.addCurve(
                to: CGPoint(x: 680, y: 590),
                controlPoint1: CGPoint(x: 880, y: 400),
                controlPoint2: CGPoint(x: 880, y: 590)
            )
            handle.lineWidth = 30
            handle.stroke()

            let leaf = UIBezierPath()
            leaf.move(to: CGPoint(x: 790, y: 300))
            leaf.addQuadCurve(to: CGPoint(x: 990, y: 210), controlPoint: CGPoint(x: 900, y: 170))
            leaf.addQuadCurve(to: CGPoint(x: 790, y: 300), controlPoint: CGPoint(x: 920, y: 320))
            leaf.lineWidth = 22
            leaf.stroke()

            let stem = UIBezierPath()
            stem.move(to: CGPoint(x: 800, y: 300))
            stem.addQuadCurve(to: CGPoint(x: 760, y: 210), controlPoint: CGPoint(x: 770, y: 250))
            stem.lineWidth = 18
            stem.stroke()

            let saucer = UIBezierPath(ovalIn: CGRect(x: 240, y: 640, width: 520, height: 90))
            saucer.lineWidth = 22
            saucer.stroke()

            let steam = UIBezierPath()
            steam.move(to: CGPoint(x: 410, y: 300))
            steam.addCurve(
                to: CGPoint(x: 470, y: 220),
                controlPoint1: CGPoint(x: 350, y: 270),
                controlPoint2: CGPoint(x: 440, y: 250)
            )
            steam.addCurve(
                to: CGPoint(x: 520, y: 160),
                controlPoint1: CGPoint(x: 500, y: 195),
                controlPoint2: CGPoint(x: 510, y: 175)
            )
            steam.lineWidth = 16
            steam.stroke()

            let shadow = UIBezierPath(ovalIn: CGRect(x: 250, y: 700, width: 520, height: 60))
            UIColor(white: 0.75, alpha: 1).setFill()
            shadow.fill()
        }
    }
}

#endif
