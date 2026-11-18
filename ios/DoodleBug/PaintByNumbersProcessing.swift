import UIKit

// MARK: - Public model

enum CanvasUnit: String, CaseIterable, Identifiable, Equatable {
    case cm
    case inch

    var id: String { rawValue }

    var label: String { self == .cm ? "cm" : "in" }

    var pointsPerUnit: CGFloat {
        self == .cm ? 72 / 2.54 : 72
    }
}

enum MapStyle: String, CaseIterable, Identifiable, Equatable {
    case grid
    case freeform

    var id: String { rawValue }

    var title: String { self == .grid ? "Grid" : "Freeform" }
}

struct PaintColor: Identifiable, Equatable {
    let id: UUID
    let number: Int
    let red: Int
    let green: Int
    let blue: Int
    let coverage: Double

    var hex: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }

    var rgb: String {
        "\(red), \(green), \(blue)"
    }

    var uiColor: UIColor {
        UIColor(red: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }

    /// Dark fills need light numbering and vice versa.
    var contrastingText: UIColor {
        let luminance = (0.299 * CGFloat(red) + 0.587 * CGFloat(green) + 0.114 * CGFloat(blue)) / 255
        return luminance > 0.58 ? PaintInk.dark : UIColor.white
    }

    init(number: Int, red: Int, green: Int, blue: Int, coverage: Double) {
        self.id = UUID()
        self.number = number
        self.red = red
        self.green = green
        self.blue = blue
        self.coverage = coverage
    }
}

struct PaintGrid {
    let columns: Int
    let rows: Int
    let xEdges: [Int]
    let yEdges: [Int]
}

struct PaintByNumbersResult {
    let worksheet: UIImage
    let arOverlay: UIImage
    let palette: [PaintColor]
    let grid: PaintGrid
}

struct PaintByNumbersOptions: Equatable {
    var canvasWidth: Double = 30
    var canvasHeight: Double = 40
    var unit: CanvasUnit = .cm
    var colorCount: Int = 8
    var ignoreBackground: Bool = true
    var style: MapStyle = .grid
    var gridColumns: Int = 50      // 0 = auto-detect when explicitly chosen
    var gridRows: Int = 50
    var smoothing: Int = 1
    var showGridLines: Bool = true
    var showFills: Bool = true
    var showNumbers: Bool = true
    var showLegend: Bool = true
}

private enum PaintInk {
    static let dark = UIColor(red: 23 / 255, green: 24 / 255, blue: 28 / 255, alpha: 1)
    static let gold = UIColor(red: 245 / 255, green: 182 / 255, blue: 78 / 255, alpha: 0.62)
    static let muted = UIColor(red: 1, green: 1, blue: 1, alpha: 0.55)
}

// MARK: - Processor

enum PaintByNumbersProcessor {

    private static let workMax = 320
    private static let dpi: CGFloat = 150
    private static let maxOutputSide: CGFloat = 6000

    // MARK: Entry point

    static func make(source: UIImage, options: PaintByNumbersOptions) -> PaintByNumbersResult? {
        // The worksheet always carries its palette, even though the editor no
        // longer shows a separate palette page by default.
        var options = options
        options.showLegend = true

        guard let working = workingImage(source),
              let pixels = pixelsOf(working) else { return nil }

        let width = pixels.width
        let height = pixels.height
        let extraction = palette(for: pixels.data, width: width, height: height, options: options)
        let labels = smooth(extraction.labels, width: width, height: height, passes: options.smoothing)

        let grid: PaintGrid
        if options.style == .grid {
            grid = makeGrid(
                labels: labels,
                width: width,
                height: height,
                columns: options.gridColumns,
                rows: options.gridRows
            )
        } else {
            let columns = max(1, width / 16)
            let rows = max(1, height / 16)
            grid = PaintGrid(
                columns: columns,
                rows: rows,
                xEdges: evenlySpaced(limit: width, count: columns),
                yEdges: evenlySpaced(limit: height, count: rows)
            )
        }

        let canvas = outputSize(for: options)
        let destination = fittedRect(
            sourceWidth: width,
            sourceHeight: height,
            canvas: canvas
        )

        // Freeform uses a gradient-only detail pass. The AR Outline filter turns
        // whole dark source regions into solid ink, which buries the colour
        // fills and numbers in a printed worksheet.
        let sourceOutline = options.style == .freeform
            ? freeformDetail(source: working)
            : nil

        let worksheet = renderWorksheet(
            canvas: canvas,
            destination: destination,
            labels: labels,
            workWidth: width,
            workHeight: height,
            grid: grid,
            palette: extraction.palette,
            sourceOutline: sourceOutline,
            options: options
        )

        let overlay = renderOverlay(
            canvas: canvas,
            destination: destination,
            labels: labels,
            workWidth: width,
            workHeight: height,
            grid: grid,
            palette: extraction.palette,
            sourceOutline: sourceOutline,
            options: options
        )

        return PaintByNumbersResult(
            worksheet: worksheet,
            arOverlay: overlay,
            palette: extraction.palette,
            grid: grid
        )
    }

    // MARK: Image preparation

    private static func workingImage(_ image: UIImage) -> UIImage? {
        let upright = normalized(image)
        let longest = max(upright.size.width, upright.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, CGFloat(workMax) / longest)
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

    private static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private static func pixelsOf(_ image: UIImage) -> (data: [UInt8], width: Int, height: Int)? {
        guard let cg = image.cgImage else { return nil }
        let width = cg.width
        let height = cg.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &data,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))

        // This bitmap context yields top-down RGBA: row zero is the top of the
        // picture. Do not reverse the rows — doing so mirrors the image over
        // the X axis and makes every worksheet render upside down.
        return (data, width, height)
    }

    // MARK: Colour extraction

    private struct Lab {
        var l: Double
        var a: Double
        var b: Double

        static func + (lhs: Lab, rhs: Lab) -> Lab {
            Lab(l: lhs.l + rhs.l, a: lhs.a + rhs.a, b: lhs.b + rhs.b)
        }

        static func / (lhs: Lab, divisor: Double) -> Lab {
            Lab(l: lhs.l / divisor, a: lhs.a / divisor, b: lhs.b / divisor)
        }
    }

    private final class Cluster {
        var centroid: Lab
        var red: Double = 0
        var green: Double = 0
        var blue: Double = 0
        var count: Int = 0

        init(centroid: Lab) { self.centroid = centroid }

        func add(red r: UInt8, green g: UInt8, blue b: UInt8, lab: Lab) {
            red += Double(r)
            green += Double(g)
            blue += Double(b)
            centroid = centroid + lab
            count += 1
        }

        func finish() {
            guard count > 0 else { return }
            centroid = centroid / Double(count)
            red /= Double(count)
            green /= Double(count)
            blue /= Double(count)
        }
    }

    private static func palette(
        for pixels: [UInt8],
        width: Int,
        height: Int,
        options: PaintByNumbersOptions
    ) -> (palette: [PaintColor], labels: [Int]) {
        var labs = [Lab](repeating: Lab(l: 0, a: 0, b: 0), count: width * height)
        var samples: [Lab] = []
        let sampleStride = max(1, labs.count / 6000)

        for i in 0..<labs.count {
            let p = i * 4
            let lab = toLab(pixels[p], pixels[p + 1], pixels[p + 2])
            labs[i] = lab
            if i % sampleStride == 0 { samples.append(lab) }
        }

        guard !samples.isEmpty else { return ([], []) }
        var centres = seedCentres(from: samples, count: max(2, options.colorCount))

        // K-means over every working pixel.
        var assignment = [Int](repeating: 0, count: labs.count)
        for _ in 0..<12 {
            let clusters = centres.map { Cluster(centroid: $0) }
            for i in 0..<labs.count {
                let index = nearest(labs[i], among: centres)
                assignment[i] = index
                let p = i * 4
                clusters[index].add(
                    red: pixels[p], green: pixels[p + 1], blue: pixels[p + 2], lab: labs[i]
                )
            }
            var next: [Lab] = []
            for cluster in clusters {
                cluster.finish()
                next.append(cluster.count > 0 ? cluster.centroid : centres[next.count % centres.count])
            }
            centres = next
        }

        let finalClusters = centres.map { Cluster(centroid: $0) }
        for i in 0..<labs.count {
            let index = nearest(labs[i], among: centres)
            let p = i * 4
            finalClusters[index].add(
                red: pixels[p], green: pixels[p + 1], blue: pixels[p + 2], lab: labs[i]
            )
        }
        for cluster in finalClusters { cluster.finish() }

        // Merge colours that are visually the same, then drop near-empty ones.
        var merged: [Cluster] = []
        for cluster in finalClusters where cluster.count > labs.count / 400 {
            if let existing = merged.firstIndex(where: { deltaE($0.centroid, cluster.centroid) < 9 }) {
                let target = merged[existing]
                let total = target.count + cluster.count
                target.centroid = Lab(
                    l: (target.centroid.l * Double(target.count) + cluster.centroid.l * Double(cluster.count)) / Double(total),
                    a: (target.centroid.a * Double(target.count) + cluster.centroid.a * Double(cluster.count)) / Double(total),
                    b: (target.centroid.b * Double(target.count) + cluster.centroid.b * Double(cluster.count)) / Double(total)
                )
                target.red = (target.red * Double(target.count) + cluster.red * Double(cluster.count)) / Double(total)
                target.green = (target.green * Double(target.count) + cluster.green * Double(cluster.count)) / Double(total)
                target.blue = (target.blue * Double(target.count) + cluster.blue * Double(cluster.count)) / Double(total)
                target.count = total
            } else {
                merged.append(cluster)
            }
        }
        if merged.isEmpty { merged = finalClusters.filter { $0.count > 0 } }

        let counts = merged.map(\.count)
        let order = merged.indices.sorted { counts[$0] > counts[$1] }
        var oldToNew: [Int: Int] = [:]
        var palette: [PaintColor] = []
        for (newIndex, oldIndex) in order.enumerated() {
            oldToNew[oldIndex] = newIndex
            let cluster = merged[oldIndex]
            palette.append(
                PaintColor(
                    number: newIndex + 1,
                    red: Int(cluster.red.rounded()),
                    green: Int(cluster.green.rounded()),
                    blue: Int(cluster.blue.rounded()),
                    coverage: Double(cluster.count) / Double(labs.count)
                )
            )
        }

        var labels = [Int](repeating: -1, count: labs.count)
        for i in 0..<labs.count {
            let p = i * 4
            if options.ignoreBackground && isNearWhite(pixels[p], pixels[p + 1], pixels[p + 2]) {
                labels[i] = -1
            } else {
                labels[i] = oldToNew[nearest(labs[i], among: merged.map(\.centroid))] ?? -1
            }
        }

        return (palette, labels)
    }

    private static func toLab(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Lab {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        func f(_ t: Double) -> Double {
            t > 0.008856 ? pow(t, 1 / 3) : 7.787 * t + 16 / 116
        }
        let rr = linear(Double(r) / 255)
        let gg = linear(Double(g) / 255)
        let bb = linear(Double(b) / 255)
        let x = f((0.4124 * rr + 0.3576 * gg + 0.1805 * bb) / 0.95047)
        let y = f((0.2126 * rr + 0.7152 * gg + 0.0722 * bb))
        let z = f((0.0193 * rr + 0.1192 * gg + 0.9505 * bb) / 1.08883)
        return Lab(l: 116 * y - 16, a: 500 * (x - y), b: 200 * (y - z))
    }

    private static func deltaE(_ lhs: Lab, _ rhs: Lab) -> Double {
        let dl = lhs.l - rhs.l
        let da = lhs.a - rhs.a
        let db = lhs.b - rhs.b
        return sqrt(dl * dl + da * da + db * db)
    }

    private static func nearest(_ lab: Lab, among centres: [Lab]) -> Int {
        var best = 0
        var bestDistance = Double.infinity
        for (index, centre) in centres.enumerated() {
            let d = deltaE(lab, centre)
            if d < bestDistance {
                bestDistance = d
                best = index
            }
        }
        return best
    }

    private static func seedCentres(from samples: [Lab], count: Int) -> [Lab] {
        guard let first = samples.first else { return [] }
        var centres = [first]
        while centres.count < min(count, samples.count) {
            var best = first
            var bestDistance = -1.0
            for sample in samples {
                let distance = centres.map { deltaE(sample, $0) }.min() ?? 0
                if distance > bestDistance {
                    bestDistance = distance
                    best = sample
                }
            }
            centres.append(best)
        }
        return centres
    }

    private static func isNearWhite(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Bool {
        let values = [Int(r), Int(g), Int(b)]
        guard let minimum = values.min(), let maximum = values.max() else { return false }
        return minimum > 236 && maximum - minimum < 20
    }

    // MARK: Labels and grid

    private static func smooth(_ labels: [Int], width: Int, height: Int, passes: Int) -> [Int] {
        var current = labels
        for _ in 0..<max(0, min(passes, 3)) {
            var next = current
            for y in 0..<height {
                for x in 0..<width {
                    var counts: [Int: Int] = [:]
                    for dy in -1...1 {
                        for dx in -1...1 {
                            let nx = x + dx
                            let ny = y + dy
                            guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }
                            let value = current[ny * width + nx]
                            counts[value, default: 0] += (dx == 0 && dy == 0) ? 2 : 1
                        }
                    }
                    next[y * width + x] = counts.max { $0.value < $1.value }?.key ?? current[y * width + x]
                }
            }
            current = next
        }
        return current
    }

    private static func makeGrid(
        labels: [Int],
        width: Int,
        height: Int,
        columns: Int,
        rows: Int
    ) -> PaintGrid {
        let vertical = boundaryCentres(labels: labels, width: width, height: height, vertical: true)
        let horizontal = boundaryCentres(labels: labels, width: width, height: height, vertical: false)

        let finalColumns = columns > 0 ? columns : (vertical.count >= 2 ? vertical.count + 1 : 12)
        let finalRows = rows > 0 ? rows : (horizontal.count >= 2 ? horizontal.count + 1 : 12)

        let xEdges = columns > 0
            ? evenlySpaced(limit: width, count: finalColumns)
            : uniqued([0] + vertical + [width])
        let yEdges = rows > 0
            ? evenlySpaced(limit: height, count: finalRows)
            : uniqued([0] + horizontal + [height])

        return PaintGrid(
            columns: max(1, xEdges.count - 1),
            rows: max(1, yEdges.count - 1),
            xEdges: xEdges,
            yEdges: yEdges
        )
    }

    private static func boundaryCentres(
        labels: [Int],
        width: Int,
        height: Int,
        vertical: Bool
    ) -> [Int] {
        let length = vertical ? width : height
        let other = vertical ? height : width
        guard length > 2, other > 0 else { return [] }
        var scores = [Double](repeating: 0, count: length)
        for b in 0..<other {
            for a in 1..<length {
                let first = vertical ? b * width + a : a * width + b
                let second = vertical ? b * width + a - 1 : (a - 1) * width + b
                if labels[first] != labels[second] { scores[a] += 1 }
            }
        }
        guard let peak = scores.max(), peak > 0 else { return [] }
        let threshold = max(2.0, peak * 0.18)
        var centres: [Int] = []
        var run: [(index: Int, weight: Double)] = []

        func flushRun() {
            guard !run.isEmpty else { return }
            let total = run.reduce(0) { $0 + $1.weight }
            let centre = Int((run.reduce(0) { $0 + Double($1.index) * $1.weight } / total).rounded())
            if centre > 2, centre < length - 2,
               centres.last.map({ centre - $0 > 3 }) ?? true {
                centres.append(centre)
            }
            run.removeAll()
        }

        for i in 1..<length where scores[i] >= threshold {
            run.append((i, scores[i]))
        }
        flushRun()
        return centres
    }

    private static func evenlySpaced(limit: Int, count: Int) -> [Int] {
        guard count > 0 else { return [0, limit] }
        return (0...count).map { Int((CGFloat(limit) * CGFloat($0) / CGFloat(count)).rounded()) }
    }

    private static func uniqued(_ values: [Int]) -> [Int] {
        var result: [Int] = []
        for value in values.sorted() {
            if result.last != value { result.append(value) }
        }
        return result
    }

    private static func cellLabels(
        labels: [Int],
        width: Int,
        height: Int,
        grid: PaintGrid
    ) -> [[Int]] {
        var cells = [[Int]](
            repeating: [Int](repeating: -1, count: max(0, grid.xEdges.count - 1)),
            count: max(0, grid.yEdges.count - 1)
        )
        for cy in 0..<cells.count {
            let y0 = grid.yEdges[cy]
            let y1 = grid.yEdges[cy + 1]
            for cx in 0..<cells[cy].count {
                let x0 = grid.xEdges[cx]
                let x1 = grid.xEdges[cx + 1]
                var counts: [Int: Int] = [:]
                for y in y0..<max(y0 + 1, y1) {
                    for x in x0..<max(x0 + 1, x1) {
                        guard x >= 0, x < width, y >= 0, y < height else { continue }
                        counts[labels[y * width + x], default: 0] += 1
                    }
                }
                cells[cy][cx] = counts.max { $0.value < $1.value }?.key ?? -1
            }
        }
        return cells
    }

    // MARK: Output geometry

    private static func outputSize(for options: PaintByNumbersOptions) -> CGSize {
        let widthPoints = CGFloat(max(1, options.canvasWidth)) * options.unit.pointsPerUnit
        let heightPoints = CGFloat(max(1, options.canvasHeight)) * options.unit.pointsPerUnit
        var size = CGSize(width: widthPoints * dpi / 72, height: heightPoints * dpi / 72)
        let longest = max(size.width, size.height)
        if longest > maxOutputSide {
            let scale = maxOutputSide / longest
            size.width *= scale
            size.height *= scale
        }
        return CGSize(width: max(1, size.width.rounded()), height: max(1, size.height.rounded()))
    }

    private static func fittedRect(sourceWidth: Int, sourceHeight: Int, canvas: CGSize) -> CGRect {
        let scale = min(canvas.width / CGFloat(sourceWidth), canvas.height / CGFloat(sourceHeight))
        let width = CGFloat(sourceWidth) * scale
        let height = CGFloat(sourceHeight) * scale
        return CGRect(
            x: (canvas.width - width) / 2,
            y: (canvas.height - height) / 2,
            width: width,
            height: height
        )
    }

    // MARK: Rendering

    private static func renderWorksheet(
        canvas: CGSize,
        destination: CGRect,
        labels: [Int],
        workWidth: Int,
        workHeight: Int,
        grid: PaintGrid,
        palette: [PaintColor],
        sourceOutline: UIImage?,
        options: PaintByNumbersOptions
    ) -> UIImage {
        let margin: CGFloat = 46
        let legendHeight: CGFloat = options.showLegend ? legendAreaHeight(for: palette.count) : 0
        let sheet = CGSize(
            width: canvas.width + margin * 2,
            height: canvas.height + margin * 2 + legendHeight
        )
        let canvasRect = CGRect(
            x: margin + destination.origin.x,
            y: margin + destination.origin.y,
            width: destination.width,
            height: destination.height
        )

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: sheet, format: format).image { renderer in
            let context = renderer.cgContext
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: sheet))

            drawText(
                "DoodleBug · Paint by Numbers",
                at: CGPoint(x: margin, y: 16),
                size: 15,
                weight: .bold,
                colour: PaintInk.dark
            )
            drawText(
                "\(formatted(options.canvasWidth)) \(options.unit.label) × \(formatted(options.canvasHeight)) \(options.unit.label)",
                at: CGPoint(x: margin, y: 34),
                size: 11,
                weight: .medium,
                colour: .darkGray
            )

            UIColor.white.setFill()
            context.fill(canvasRect)
            UIColor(white: 0.86, alpha: 1).setStroke()
            context.setLineWidth(1)
            context.stroke(canvasRect.insetBy(dx: 0.5, dy: 0.5))

            drawMap(
                context: context,
                destination: canvasRect,
                labels: labels,
                workWidth: workWidth,
                workHeight: workHeight,
                grid: grid,
                palette: palette,
                sourceOutline: sourceOutline,
                options: options,
                includeFills: options.showFills,
                includeGrid: options.showGridLines,
                includeNumbers: options.showNumbers
            )

            if options.showLegend {
                drawLegend(
                    context: context,
                    palette: palette,
                    rect: CGRect(
                        x: margin,
                        y: canvasRect.maxY + 30,
                        width: canvas.width,
                        height: legendHeight - 18
                    )
                )
            }
        }
    }

    private static func renderOverlay(
        canvas: CGSize,
        destination: CGRect,
        labels: [Int],
        workWidth: Int,
        workHeight: Int,
        grid: PaintGrid,
        palette: [PaintColor],
        sourceOutline: UIImage?,
        options: PaintByNumbersOptions
    ) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false

        return UIGraphicsImageRenderer(size: canvas, format: format).image { renderer in
            drawMap(
                context: renderer.cgContext,
                destination: destination,
                labels: labels,
                workWidth: workWidth,
                workHeight: workHeight,
                grid: grid,
                palette: palette,
                sourceOutline: sourceOutline,
                options: options,
                includeFills: false,
                includeGrid: options.showGridLines,
                includeNumbers: options.showNumbers
            )
        }
    }

    private static func drawMap(
        context: CGContext,
        destination: CGRect,
        labels: [Int],
        workWidth: Int,
        workHeight: Int,
        grid: PaintGrid,
        palette: [PaintColor],
        sourceOutline: UIImage?,
        options: PaintByNumbersOptions,
        includeFills: Bool,
        includeGrid: Bool,
        includeNumbers: Bool
    ) {
        if options.style == .grid {
            let cells = cellLabels(labels: labels, width: workWidth, height: workHeight, grid: grid)
            if includeFills {
                for cy in 0..<cells.count {
                    for cx in 0..<cells[cy].count {
                        let label = cells[cy][cx]
                        guard label >= 0, label < palette.count else { continue }
                        let rect = cellRect(
                            x0: grid.xEdges[cx], x1: grid.xEdges[cx + 1],
                            y0: grid.yEdges[cy], y1: grid.yEdges[cy + 1],
                            workWidth: workWidth, workHeight: workHeight,
                            destination: destination
                        )
                        palette[label].uiColor.withAlphaComponent(0.55).setFill()
                        context.fill(rect)
                    }
                }
            }

            if includeGrid {
                PaintInk.gold.setStroke()
                for x in grid.xEdges {
                    let px = destination.minX + CGFloat(x) / CGFloat(workWidth) * destination.width
                    context.move(to: CGPoint(x: px, y: destination.minY))
                    context.addLine(to: CGPoint(x: px, y: destination.maxY))
                }
                for y in grid.yEdges {
                    let py = destination.minY + CGFloat(y) / CGFloat(workHeight) * destination.height
                    context.move(to: CGPoint(x: destination.minX, y: py))
                    context.addLine(to: CGPoint(x: destination.maxX, y: py))
                }
                context.strokePath()
            }

            // Pencil-style outlines: only boundaries where the colour changes.
            PaintInk.dark.setStroke()
            context.setLineWidth(2)
            for cy in 0..<cells.count {
                for cx in 0..<cells[cy].count {
                    let value = cells[cy][cx]
                    guard value != -1 else { continue }
                    let rect = cellRect(
                        x0: grid.xEdges[cx], x1: grid.xEdges[cx + 1],
                        y0: grid.yEdges[cy], y1: grid.yEdges[cy + 1],
                        workWidth: workWidth, workHeight: workHeight,
                        destination: destination
                    )
                    if cx == 0 || cells[cy][cx - 1] != value {
                        context.move(to: CGPoint(x: rect.minX, y: rect.minY))
                        context.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                    }
                    if cx == cells[cy].count - 1 || cells[cy][cx + 1] != value {
                        context.move(to: CGPoint(x: rect.maxX, y: rect.minY))
                        context.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                    }
                    if cy == 0 || cells[cy - 1][cx] != value {
                        context.move(to: CGPoint(x: rect.minX, y: rect.minY))
                        context.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                    }
                    if cy == cells.count - 1 || cells[cy + 1][cx] != value {
                        context.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                        context.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                    }
                }
            }
            context.strokePath()

            if includeNumbers {
                for cy in 0..<cells.count {
                    for cx in 0..<cells[cy].count {
                        let label = cells[cy][cx]
                        guard label >= 0, label < palette.count else { continue }
                        let rect = cellRect(
                            x0: grid.xEdges[cx], x1: grid.xEdges[cx + 1],
                            y0: grid.yEdges[cy], y1: grid.yEdges[cy + 1],
                            workWidth: workWidth, workHeight: workHeight,
                            destination: destination
                        )
                        drawNumber(
                            palette[label].number,
                            in: rect,
                            colour: includeFills ? palette[label].contrastingText : PaintInk.dark
                        )
                    }
                }
            }
        } else {
            // Draw generated images through UIImage so they use the renderer's
            // UIKit coordinate space. Drawing the raw CGImage here mirrored the
            // image over X while the grid path stayed upright.
            if includeFills, let fill = image(from: labels, width: workWidth, height: workHeight, palette: palette) {
                context.interpolationQuality = .low
                context.setAlpha(0.55)
                fill.draw(in: destination)
                context.setAlpha(1)
            }
            if let edges = outlineImage(labels: labels, width: workWidth, height: workHeight) {
                context.interpolationQuality = .low
                context.setAlpha(0.22)
                edges.draw(in: destination)
                context.setAlpha(1)
            }
            // Gradient-only source detail keeps thin strokes and pale edges
            // without turning dark source areas into solid black regions.
            if let sourceOutline {
                context.interpolationQuality = .high
                context.setAlpha(0.42)
                sourceOutline.draw(in: destination)
                context.setAlpha(1)
            }
            if includeGrid {
                PaintInk.gold.setStroke()
                context.setLineWidth(1)
                context.stroke(destination.insetBy(dx: 0.5, dy: 0.5))
            }
            if includeNumbers {
                for region in regions(labels: labels, width: workWidth, height: workHeight) {
                    let centre = CGPoint(
                        x: destination.minX + region.centre.x / CGFloat(workWidth) * destination.width,
                        y: destination.minY + region.centre.y / CGFloat(workHeight) * destination.height
                    )
                    let size: CGFloat = 13
                    let rect = CGRect(
                        x: centre.x - size / 2,
                        y: centre.y - size / 2,
                        width: size,
                        height: size
                    )
                    let text = region.label >= 0 && region.label < palette.count
                        ? palette[region.label].contrastingText
                        : PaintInk.dark
                    let halo: UIColor = text.isEqual(PaintInk.dark) ? .white : PaintInk.dark
                    drawNumber(region.label + 1, in: rect, colour: text, halo: halo)
                }
            }
        }

        // Ruler ticks just outside the mapped canvas.
        PaintInk.gold.setStroke()
        context.setLineWidth(1)
        for x in grid.xEdges {
            let px = destination.minX + CGFloat(x) / CGFloat(workWidth) * destination.width
            context.move(to: CGPoint(x: px, y: destination.minY - 6))
            context.addLine(to: CGPoint(x: px, y: destination.minY))
        }
        for y in grid.yEdges {
            let py = destination.minY + CGFloat(y) / CGFloat(workHeight) * destination.height
            context.move(to: CGPoint(x: destination.minX - 6, y: py))
            context.addLine(to: CGPoint(x: destination.minX, y: py))
        }
        context.strokePath()
    }

    private static func cellRect(
        x0: Int, x1: Int, y0: Int, y1: Int,
        workWidth: Int, workHeight: Int, destination: CGRect
    ) -> CGRect {
        let left = destination.minX + CGFloat(x0) / CGFloat(workWidth) * destination.width
        let right = destination.minX + CGFloat(x1) / CGFloat(workWidth) * destination.width
        let top = destination.minY + CGFloat(y0) / CGFloat(workHeight) * destination.height
        let bottom = destination.minY + CGFloat(y1) / CGFloat(workHeight) * destination.height
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    private static func drawNumber(
        _ number: Int,
        in rect: CGRect,
        colour: UIColor,
        halo: UIColor? = nil
    ) {
        guard rect.width >= 24, rect.height >= 22 else { return }
        let size = min(17, max(9, min(rect.width, rect.height) * 0.42))
        drawText(
            String(number),
            at: CGPoint(x: rect.midX, y: rect.midY),
            size: size,
            weight: .bold,
            colour: colour,
            centred: true,
            halo: halo
        )
    }

    private static func drawText(
        _ text: String,
        at point: CGPoint,
        size: CGFloat,
        weight: UIFont.Weight,
        colour: UIColor,
        centred: Bool = false,
        halo: UIColor? = nil
    ) {
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: colour,
        ]
        if let halo {
            attributes[.strokeColor] = halo
            attributes[.strokeWidth] = 2.2
        }
        let string = NSString(string: text)
        let textSize = string.size(withAttributes: attributes)
        let origin = centred
            ? CGPoint(x: point.x - textSize.width / 2, y: point.y - textSize.height / 2)
            : point
        string.draw(at: origin, withAttributes: attributes)
    }

    // MARK: Freeform helpers

    private struct RegionInfo {
        let label: Int
        let centre: CGPoint
        let area: Int
    }

    private static func image(
        from labels: [Int],
        width: Int,
        height: Int,
        palette: [PaintColor]
    ) -> UIImage? {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for i in 0..<labels.count {
            let label = labels[i]
            guard label >= 0, label < palette.count else { continue }
            let colour = palette[label]
            let p = i * 4
            pixels[p] = UInt8(colour.red)
            pixels[p + 1] = UInt8(colour.green)
            pixels[p + 2] = UInt8(colour.blue)
            pixels[p + 3] = 255
        }
        return image(from: pixels, width: width, height: height)
    }

    private static func outlineImage(labels: [Int], width: Int, height: Int) -> UIImage? {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)

        func ink(_ x: Int, _ y: Int) {
            guard x >= 0, x < width, y >= 0, y < height else { return }
            let p = (y * width + x) * 4
            pixels[p] = 23
            pixels[p + 1] = 24
            pixels[p + 2] = 28
            pixels[p + 3] = 255
        }

        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x
                let value = labels[i]
                let right = x + 1 < width ? labels[i + 1] : -2
                let down = y + 1 < height ? labels[i + width] : -2
                let isEdge = value != right || value != down
                guard isEdge, value != -1 || right != -1 || down != -1 else { continue }
                // Two-pixel strokes survive the scale-up from the 320px work
                // image to the printed worksheet.
                ink(x, y)
                ink(x + 1, y)
                ink(x, y + 1)
            }
        }
        return image(from: pixels, width: width, height: height)
    }

    /// Thin Sobel-style source detail for freeform maps. Unlike AR Outline this
    /// never fills dark source areas with ink — only local luminance changes
    /// become lines, so palette colours and numbers stay visible underneath.
    private static func freeformDetail(source: UIImage) -> UIImage? {
        guard let sampled = pixelsOf(source) else { return nil }
        let width = sampled.width
        let height = sampled.height
        let count = width * height

        var grey = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let p = i * 4
            grey[i] = 0.299 * Float(sampled.data[p])
                + 0.587 * Float(sampled.data[p + 1])
                + 0.114 * Float(sampled.data[p + 2])
        }

        var values = grey
        var scratch = [Float](repeating: 0, count: count)
        for _ in 0..<2 {
            for y in 0..<height {
                let row = y * width
                for x in 0..<width {
                    let l = x > 0 ? values[row + x - 1] : values[row + x]
                    let r = x + 1 < width ? values[row + x + 1] : values[row + x]
                    scratch[row + x] = (l + values[row + x] + r) / 3
                }
            }
            for y in 0..<height {
                let row = y * width
                for x in 0..<width {
                    let u = y > 0 ? scratch[row - width + x] : scratch[row + x]
                    let d = y + 1 < height ? scratch[row + width + x] : scratch[row + x]
                    values[row + x] = (u + scratch[row + x] + d) / 3
                }
            }
        }

        var pixels = [UInt8](repeating: 0, count: count * 4)
        let threshold: Float = 55
        let span: Float = 46
        for y in 1..<max(1, height - 1) {
            let row = y * width
            for x in 1..<max(1, width - 1) {
                let i = row + x
                let tl = values[i - width - 1], tc = values[i - width], tr = values[i - width + 1]
                let ml = values[i - 1], mr = values[i + 1]
                let bl = values[i + width - 1], bc = values[i + width], br = values[i + width + 1]
                let gx = (tr + 2 * mr + br) - (tl + 2 * ml + bl)
                let gy = (bl + 2 * bc + br) - (tl + 2 * tc + tr)
                let magnitude = sqrt(gx * gx + gy * gy) / 4
                let strength = min(1, max(0, (magnitude - threshold) / span))
                guard strength > 0 else { continue }
                let p = i * 4
                pixels[p] = 23
                pixels[p + 1] = 24
                pixels[p + 2] = 28
                pixels[p + 3] = UInt8((pow(strength, 0.85) * 255).rounded())
            }
        }
        return image(from: pixels, width: width, height: height)
    }

    private static func regions(labels: [Int], width: Int, height: Int) -> [RegionInfo] {
        var visited = [Bool](repeating: false, count: labels.count)
        var result: [RegionInfo] = []
        let minimum = max(6, labels.count / 1600)

        for start in 0..<labels.count where !visited[start] && labels[start] >= 0 {
            let label = labels[start]
            var stack = [start]
            visited[start] = true
            var area = 0
            var sumX = 0
            var sumY = 0

            while let index = stack.popLast() {
                let x = index % width
                let y = index / width
                area += 1
                sumX += x
                sumY += y
                for next in neighbours(of: index, width: width, height: height) {
                    if !visited[next] && labels[next] == label {
                        visited[next] = true
                        stack.append(next)
                    }
                }
            }

            if area >= minimum {
                result.append(
                    RegionInfo(
                        label: label,
                        centre: CGPoint(x: CGFloat(sumX) / CGFloat(area), y: CGFloat(sumY) / CGFloat(area)),
                        area: area
                    )
                )
            }
        }
        return result.sorted { $0.area > $1.area }.prefix(600).map { $0 }
    }

    private static func neighbours(of index: Int, width: Int, height: Int) -> [Int] {
        let x = index % width
        let y = index / width
        var result: [Int] = []
        if x > 0 { result.append(index - 1) }
        if x + 1 < width { result.append(index + 1) }
        if y > 0 { result.append(index - width) }
        if y + 1 < height { result.append(index + width) }
        return result
    }

    private static func image(from pixels: [UInt8], width: Int, height: Int) -> UIImage? {
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        guard let cg = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ) else { return nil }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
    }

    // MARK: Legend

    private static func legendAreaHeight(for colourCount: Int) -> CGFloat {
        let rows = max(1, Int(ceil(Double(colourCount) / 3)))
        return 78 + CGFloat(rows) * 34
    }

    private static func drawLegend(context: CGContext, palette: [PaintColor], rect: CGRect) {
        PaintInk.dark.setStroke()
        context.setLineWidth(1)
        let top = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 26)
        context.stroke(top.insetBy(dx: 0.5, dy: 0.5))

        drawText(
            "PALETTE",
            at: CGPoint(x: rect.minX + 10, y: rect.minY + 8),
            size: 10,
            weight: .bold,
            colour: PaintInk.dark
        )
        drawText(
            "hex / rgb",
            at: CGPoint(x: rect.maxX - 10, y: rect.minY + 8),
            size: 10,
            weight: .medium,
            colour: .darkGray
        )

        let columnWidth = rect.width / 3
        for (index, colour) in palette.enumerated() {
            let column = index % 3
            let row = index / 3
            let x = rect.minX + CGFloat(column) * columnWidth + 8
            let y = rect.minY + 34 + CGFloat(row) * 34

            colour.uiColor.setFill()
            context.fill(CGRect(x: x, y: y, width: 22, height: 22))
            PaintInk.dark.setStroke()
            context.stroke(CGRect(x: x + 0.5, y: y + 0.5, width: 21, height: 21))

            drawText(
                "\(colour.number)",
                at: CGPoint(x: x + 7, y: y + 5),
                size: 12,
                weight: .bold,
                colour: colour.contrastingText
            )
            drawText(
                colour.hex,
                at: CGPoint(x: x + 30, y: y + 1),
                size: 11,
                weight: .semibold,
                colour: PaintInk.dark
            )
            drawText(
                colour.rgb,
                at: CGPoint(x: x + 30, y: y + 13),
                size: 9,
                weight: .medium,
                colour: .darkGray
            )
        }
    }

    private static func formatted(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }

}
