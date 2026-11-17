import UIKit
import CoreImage

/// Converts a picked photo into something that can be traced.
enum ImageProcessing {

    private static let context = CIContext(options: [.cacheIntermediates: false])

    // MARK: - Public

    /// Normalises orientation and limits the working resolution.
    static func prepared(_ image: UIImage, maxDimension: CGFloat = 1800) -> UIImage {
        let upright = normalized(image)
        let longest = max(upright.size.width, upright.size.height)
        guard longest > maxDimension, longest > 0 else { return upright }

        let scale = maxDimension / longest
        let size = CGSize(
            width: max(1, floor(upright.size.width * scale)),
            height: max(1, floor(upright.size.height * scale))
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            upright.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    static func render(source: UIImage, mode: TraceMode, detail: Double) -> UIImage {
        switch mode {
        case .color:
            return source
        case .outline:
            return outline(source, detail: detail) ?? source
        case .grayscale:
            return grayscalePhoto(source, contrast: detail) ?? source
        }
    }

    // MARK: - Filters

    /// Clean line art drawn in dark ink on a transparent background. Combines
    /// the image's actual dark lines (so thin or low-contrast strokes survive)
    /// with a soft edge pass (so pale shapes against white paper still show).
    private static func outline(_ image: UIImage, detail: Double) -> UIImage? {
        guard let base = CIImage(image: image) else { return nil }
        let extent = base.extent
        let d = CGFloat(min(max(detail, 0), 1))

        // Treat transparency as white paper so cut-out PNGs don't get an edge
        // around the canvas itself.
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 1))
            .cropped(to: extent)
        let flattened = base.applyingFilter("CISourceOverCompositing", parameters: [
            kCIInputBackgroundImageKey: white
        ])
        let mono = flattened.applyingFilter("CIPhotoEffectMono")

        // 1. Source lines that are already dark. This is what makes ink
        //    outlines reliable even where the edge filter is weak.
        let inverted = mono.applyingFilter("CIColorInvert")
        let inkThreshold = Float(0.88 - d * 0.34) // 0.88 (darkest only) … 0.54
        let inkMask = hardThreshold(inverted, value: inkThreshold)

        // 2. Soft boundaries that are not dark-versus-light, such as a pale
        //    character on white paper. A gentle lift keeps faint edges without
        //    crushing mid-tones to black the way a strong contrast pass would.
        let smoothed = mono
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 1.0])
            .cropped(to: extent)
        var edges = smoothed.applyingFilter("CIEdges", parameters: [
            kCIInputIntensityKey: 2.4 + d * 4.2
        ])
        if averageLuminance(of: edges) > 0.5 {
            edges = edges.applyingFilter("CIColorInvert")
        }
        let lifted = edges.applyingFilter("CIColorControls", parameters: [
            kCIInputContrastKey: 1.0 + d * 0.6,
            kCIInputBrightnessKey: 0.06,
            kCIInputSaturationKey: 0
        ])
        let edgeThreshold = Float(0.24 - d * 0.09) // 0.24 … 0.15
        let edgeMask = hardThreshold(lifted, value: edgeThreshold)

        // 3. Whichever detector found a pixel wins.
        let combined = inkMask.applyingFilter("CIMaximumCompositing", parameters: [
            kCIInputBackgroundImageKey: edgeMask
        ])

        // 4. Soften the hard threshold, then restore line weight.
        let mask = combined
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.7])
            .cropped(to: extent)
            .applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: 1.45,
                kCIInputSaturationKey: 0
            ])

        let ink = CIImage(color: CIColor(red: 0.055, green: 0.06, blue: 0.075, alpha: 1))
            .cropped(to: extent)
        let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0))
            .cropped(to: extent)

        let result = ink.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: clear,
            kCIInputMaskImageKey: mask
        ])

        // CIEdges can leave a bright fringe on the outermost pixel row. Crop it
        // away so the plane doesn't show a hard border around the drawing.
        let cropped = extent.insetBy(dx: 1, dy: 1)
        let outputExtent = cropped.width > 2 && cropped.height > 2 ? cropped : extent
        return renderImage(result, extent: outputExtent)
    }

    private static func hardThreshold(_ image: CIImage, value: Float) -> CIImage {
        image.applyingFilter("CIColorThreshold", parameters: [
            "inputThreshold": value
        ])
    }

    /// Desaturated photo with an adjustable contrast curve — the reference is
    /// still a photograph, just without colour, so shapes and shading read
    /// clearly on the paper.
    private static func grayscalePhoto(_ image: UIImage, contrast: Double) -> UIImage? {
        guard let base = CIImage(image: image) else { return nil }
        let extent = base.extent
        let d = CGFloat(min(max(contrast, 0), 1))

        let result = base
            .applyingFilter("CIPhotoEffectMono")
            .applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: 0.85 + d * 0.95,
                kCIInputBrightnessKey: (d - 0.55) * 0.08,
                kCIInputSaturationKey: 0
            ])
            .cropped(to: extent)

        return renderImage(result, extent: extent)
    }

    // MARK: - Helpers

    private static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private static func renderImage(_ image: CIImage, extent: CGRect) -> UIImage? {
        guard let cgImage = context.createCGImage(image, from: extent) else { return nil }
        return UIImage(cgImage: cgImage, scale: 1, orientation: .up)
    }

    /// Mean brightness of an image, used to normalise edge-filter polarity.
    private static func averageLuminance(of image: CIImage) -> CGFloat {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return 0 }
        let filter = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: image,
            kCIInputExtentKey: CIVector(cgRect: extent)
        ])
        guard let output = filter?.outputImage else { return 0 }

        var bitmap = [UInt8](repeating: 0, count: 4)
        context.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        let total = Int(bitmap[0]) + Int(bitmap[1]) + Int(bitmap[2])
        return CGFloat(total) / (3 * 255)
    }
}
