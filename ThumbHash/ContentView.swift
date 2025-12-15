import SwiftUI

extension Array {
    func asMatrix() -> [[Element]] {
        let size = Int(sqrt(Double(count)))
        assert(size*size == count)
        var result = [[Element]]()
        for i in 0..<size {
            let start = i*size
            let end = start + size
            result.append(Array(self[start..<end]))
        }
        return result
    }
}

func lossy(input: [[Double]], keep: Double) -> [[Double]] {
    var enc = input
    let threshold = Int(Double(enc.count + enc[0].count - 2) * keep)
    for row in 0..<enc.count {
        for column in 0..<enc[row].count {
            if row + column > threshold {
                enc[row][column] = 0
            }
        }
    }
    return enc
}

extension [UInt8] {
    func lossyEncodeAndDecodeTest(keep: Double) -> [UInt8] {
        let doubles = self.map { Double($0) }
        let decoded = doubles.lossyEncodeAndDecodeTest(keep: keep)
        let bytes = decoded.flatMap { $0.map { UInt8(Swift.max(0, Swift.min(255, $0))) } }
        return bytes
    }
}

extension [Double] {
    func lossyEncodeAndDecodeTest(keep: Double, debug: Bool = false) -> [[Double]] {
        let doubles = self.asMatrix()
        let encoded = dctEncode2D(input: doubles)
        let lossyEncoded = lossy(input: encoded, keep: keep)
        if debug {
            print(lossyEncoded.flatMap { $0 }.filter { $0 != 0 }.count, "values")
        }
        return dctDecode2D(input: lossyEncoded)
    }
}

struct ContentView: View {
    @State var keep: Double = 0.5
    @State var inputImage = NSImage(named: "beach")!
    @State var size = 100

    var rgbImage: NSImage {
        let (_, rgb) = inputImage.downscaledRGB(size: size)
        let cg = CGImage.from(rgb: rgb, size: size)
        return NSImage(cgImage: cg, size: .init(width: size, height: size))
    }

    var lossyRGBImage: NSImage {
        let (_, rgb) = inputImage.downscaledRGB(size: size)
        let red = rgb.map { $0.red }.lossyEncodeAndDecodeTest(keep: keep)
        let green = rgb.map { $0.green }.lossyEncodeAndDecodeTest(keep: keep)
        let blue = rgb.map { $0.blue }.lossyEncodeAndDecodeTest(keep: keep)
        let newRGB = zip(red, zip(green, blue)).map { r, gb in
            RGB(red: r, green: gb.0, blue: gb.1)
        }

        let cg = CGImage.from(rgb: newRGB, size: size)
        return NSImage(cgImage: cg, size: .init(width: size, height: size))
    }

    var lossyLPQImage: NSImage {
        let (_, rgb) = inputImage.downscaledRGB(size: size)
        let lpq = rgb.map { LPQ($0) }

        let l = lpq.map { $0.l }.lossyEncodeAndDecodeTest(keep: keep, debug: true).flatMap { $0 }
        let p = lpq.map { $0.p }.lossyEncodeAndDecodeTest(keep: keep*0.5).flatMap { $0 }
        let q = lpq.map { $0.q }.lossyEncodeAndDecodeTest(keep: keep*0.5).flatMap { $0 }
        let newRGB = zip(l, zip(p, q)).map { l, pq in
            LPQ(l: l, p: pq.0, q: pq.1).rgb
        }

        let cg = CGImage.from(rgb: newRGB, size: size)
        return NSImage(cgImage: cg, size: .init(width: size, height: size))
    }

    var body: some View {
        HStack {
            TextField("Keep", value: $keep, format: .number)
                .frame(width: 150)
            Slider(value: $keep, in: 0...1)
        }
        Image(nsImage: inputImage).resizable().aspectRatio(contentMode: .fit)
        HStack {
            Image(nsImage: rgbImage)
            Image(nsImage: lossyRGBImage)
            Image(nsImage: lossyLPQImage)
        }
    }
}

func dctEncode(input: [Double]) -> [Double] {
    var output: [Double] = []
    for coefficientIdx in 0..<input.count {
        var sum: Double = 0
        for (idx, value) in input.enumerated() {
            let multiplier = cos(.pi/Double(input.count) * (Double(idx) + 0.5) * Double(coefficientIdx))
            sum += value * multiplier
        }
        let scale = coefficientIdx == 0 ? sqrt(1/Double(input.count)) : sqrt(2/Double(input.count))
        output.append(sum * scale)
    }
    return output
}

func dctDecode(coefficients: [Double]) -> [Double] {
    var output: [Double] = []
    for idx in 0..<coefficients.count {
        var sum: Double = 0
        for (coefficientIdx, coefficient) in coefficients.enumerated() {
            let scale = coefficientIdx == 0 ? sqrt(1/Double(coefficients.count)) : sqrt(2/Double(coefficients.count))
            sum += scale * coefficient * cos(.pi/Double(coefficients.count) * (Double(idx) + 0.5) * Double(coefficientIdx))
        }
        output.append(sum)
    }
    return output
}

func dctEncode2D(input: [[Double]]) -> [[Double]] {
    guard !input.isEmpty else { return input }
    var output = input.map { dctEncode(input: $0) }
    let columns = input[0].count
    let rows = input.count
    assert(columns == rows) // for now assume square matrix
    for column in 0..<columns {
        let columnData = output.map { row in row[column] }
        let newColumnData = dctEncode(input: columnData)
        for row in 0..<rows {
            output[row][column] = newColumnData[row]
        }
    }
    return output
}

func dctDecode2D(input: [[Double]]) -> [[Double]] {
    guard !input.isEmpty else { return input }
    var output = input.map { dctDecode(coefficients: $0) }
    let columns = input[0].count
    let rows = input.count
    assert(columns == rows) // for now assume square matrix
    for column in 0..<columns {
        let columnData = output.map { row in row[column] }
        let newColumnData = dctDecode(coefficients: columnData)
        for row in 0..<rows {
            output[row][column] = newColumnData[row]
        }
    }
    return output
}

extension NSImage {
    func downscaledRGB(size: Int) -> (image: NSImage, rgb: [RGB]) {
        let cgImage = self.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let (out, rgb) = cgImage.downscaledRGB(size: size)
        return (NSImage(cgImage: out, size: NSSize(width: size, height: size)), rgb)
    }
}

struct RGB {
    var red, green, blue: UInt8
}

/*
 To convert from RGB to LPQ:

 l = (r + g + b) / 3;
 p = (r + g) / 2 - b;
 q = r - g;
 And to convert from LPQ back to RGB:

 b = l - 2 / 3 * p;
 r = (3 * l - b + q) / 2;
 g = r - q;
 */

struct LPQ {
    var l, p, q: Double
}

extension LPQ {
    init(_ rgb: RGB) {
        let r = Double(rgb.red)
        let g = Double(rgb.green)
        let b = Double(rgb.blue)

        l = (r + g + b) / 3
        p = (r + g) / 2 - b
        q = r - g
    }

    var rgb: RGB {
        let b = l - 2 / 3 * p
        let r = (3 * l - b + q) / 2
        let g = r - q
        return RGB(
            red: .init(Swift.min(255, (Swift.max(0, r )))),
            green: .init(Swift.min(255, (Swift.max(0, g )))),
            blue: .init(Swift.min(255, (Swift.max(0, b )))),
        )
    }
}

extension [UInt8] {
    func asRGB() -> [RGB] {
        var result: [RGB] = []
        var remainder = self[...]
        while !remainder.isEmpty {
            result.append(
                RGB(
                    red: remainder.removeFirst(),
                    green: remainder.removeFirst(),
                    blue: remainder.removeFirst()
                )
            )
            _ = remainder.removeFirst() // skip alpha
        }
        return result
    }
}

extension CGImage {
    func downscaledRGB(size: Int) -> (image: CGImage, bytes: [RGB]) {
        var data: [UInt8] = Array(repeating: 0, count: size*size*4)
        let context = CGContext(
            data: &data,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size*4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
        )!
        context.interpolationQuality = .high
        context.draw(self, in: .init(x: 0, y: 0, width: size, height: size))
        return (context.makeImage()!, data.asRGB())
    }

    static func from(rgb: [RGB], size: Int) -> CGImage {
        let bytes: [UInt8] = rgb.flatMap { [$0.red, $0.green, $0.blue, 255] }
        let data = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(
            width: size,
            height: size,
            bitsPerComponent: 8,
            bitsPerPixel: 8 * 4,
            bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: data,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )!
    }}


#Preview {
    ContentView()
}
