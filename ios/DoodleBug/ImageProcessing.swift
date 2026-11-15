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

    /// Clean line art drawn in dark ink on a transparent background.
    private static func outline(_ image: UIImage, detail: Double) -> UIImage? {
        guard let base = CIImage(image: image) else { return nil }
        let extent = base.extent
        let d = CGFloat(min(max(detail, 0), 1))

        // Soften first so camera grain doesn't turn into speckles.
        let smoothed = base
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 1.1])
            .cropped(to: extent)
            .applyingFilter("CIPhotoEffectMono")

        // White edges on black. Some source images can invert the polarity, so
        // normalise it — the mask below expects bright lines on a dark field.
        var edges = smoothed.applyingFilter("CIEdges", parameters: [
            kCIInputIntensityKey: 2.0 + d * 6.0
        ])
        if averageLuminance(of: edges) > 0.5 {
            edges = edges.applyingFilter("CIColorInvert")
        }

        // Tighten the response, then hard-threshold into a mask.
        let shaped = edges.applyingFilter("CIColorControls", parameters: [
            kCIInputContrastKey: 2.2,
            kCIInputBrightnessKey: -0.06,
            kCIInputSaturationKey: 0
        ])
        let threshold = 0.30 + (1 - d) * 0.42
        let hardMask = shaped.applyingFilter("CIColorThreshold", parameters: [
            "inputThreshold": threshold
        ])

        // The threshold is binary, which makes lines look jagged at an angle.
        // A tiny blur + contrast restores anti-aliased edges without fattening them.
        let mask = hardMask
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.85])
            .cropped(to: extent)
            .applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: 1.7,
                kCIInputSaturationKey: 0
            ])

        let ink = CIImage(color: CIColor(red: 0.065, green: 0.072, blue: 0.086, alpha: 1))
            .cropped(to: extent)
        let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0))
            .cropped(to: extent)

        let result = ink.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: clear,
            kCIInputMaskImageKey: mask
        ])

        return renderImage(result, extent: extent)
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
