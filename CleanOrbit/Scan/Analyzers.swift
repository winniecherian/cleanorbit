import Foundation
import CoreGraphics
import Vision

/// Grayscale pixels of an image at a chosen size.
struct GrayImage {
    let width: Int
    let height: Int
    let pixels: [UInt8]

    init?(_ image: CGImage, maxSide: Int) {
        let scale = min(1, Double(maxSide) / Double(max(image.width, image.height)))
        let w = max(2, Int(Double(image.width) * scale)), h = max(2, Int(Double(image.height) * scale))
        self.init(image, width: w, height: h)
    }

    init?(_ image: CGImage, width: Int, height: Int) {
        var buffer = [UInt8](repeating: 0, count: width * height)
        let ok: Bool = buffer.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard ok else { return nil }
        self.width = width; self.height = height; self.pixels = buffer
    }
}

enum ImageMetrics {
    /// 64-bit difference hash: compares neighbouring pixels on a 9×8 grid.
    static func dHash(_ image: CGImage) -> UInt64? {
        guard let g = GrayImage(image, width: 9, height: 8) else { return nil }
        return dHash(gray: g)
    }

    static func dHash(gray g: GrayImage) -> UInt64 {
        var hash: UInt64 = 0
        var bit: UInt64 = 1
        for y in 0..<8 {
            for x in 0..<8 {
                if g.pixels[y * g.width + x] < g.pixels[y * g.width + x + 1] { hash |= bit }
                bit <<= 1
            }
        }
        return hash
    }

    /// Sharpness: variance of the Laplacian. Low values mean blur.
    static func sharpness(gray g: GrayImage) -> Double {
        guard g.width > 2, g.height > 2 else { return 0 }
        var sum = 0.0, sumSq = 0.0, n = 0.0
        let w = g.width
        g.pixels.withUnsafeBufferPointer { p in
            for y in 1..<(g.height - 1) {
                for x in 1..<(w - 1) {
                    let c = Double(p[y * w + x])
                    let lap = Double(p[(y - 1) * w + x]) + Double(p[(y + 1) * w + x])
                        + Double(p[y * w + x - 1]) + Double(p[y * w + x + 1]) - 4 * c
                    sum += lap; sumSq += lap * lap; n += 1
                }
            }
        }
        guard n > 0 else { return 0 }
        let mean = sum / n
        return sumSq / n - mean * mean
    }

    /// Average brightness 0…255; very dark or very bright frames are not called blurry.
    static func brightness(gray g: GrayImage) -> Double {
        guard !g.pixels.isEmpty else { return 0 }
        var total = 0
        for v in g.pixels { total += Int(v) }
        return Double(total) / Double(g.pixels.count)
    }

    /// Share of the picture covered by text (0…1), using fast on-device text detection.
    static func textCoverage(_ image: CGImage) -> Double {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return 0 }
        let boxes = request.results ?? []
        let area = boxes.reduce(0.0) { $0 + Double($1.boundingBox.width * $1.boundingBox.height) }
        return min(1, area)
    }

    /// All text in an image, joined by new lines (on-device, fast mode).
    static func recognizedText(_ image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return "" }
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    /// Average face capture quality 0…1 (open eyes, sharp, well lit), or nil when there is no face.
    static func faceQuality(_ image: CGImage) -> Double? {
        let request = VNDetectFaceCaptureQualityRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return nil }
        let values = (request.results ?? []).compactMap { $0.faceCaptureQuality }.map(Double.init)
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    static func featurePrint(_ image: CGImage) -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return nil }
        return request.results?.first
    }

    static func distance(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Float? {
        var d: Float = 0
        do { try a.computeDistance(&d, to: b) } catch { return nil }
        return d
    }

    /// Face boxes (normalised, origin bottom-left) found in an image.
    static func faces(_ image: CGImage) -> [CGRect] {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return [] }
        return (request.results ?? []).map(\.boundingBox)
    }

    /// Crops a face (with some margin) out of an image, for face matching.
    static func crop(_ image: CGImage, face box: CGRect, margin: CGFloat = 0.25) -> CGImage? {
        let W = CGFloat(image.width), H = CGFloat(image.height)
        var r = CGRect(x: box.minX * W, y: (1 - box.maxY) * H, width: box.width * W, height: box.height * H)
        r = r.insetBy(dx: -r.width * margin, dy: -r.height * margin).intersection(CGRect(x: 0, y: 0, width: W, height: H))
        guard r.width > 16, r.height > 16 else { return nil }
        return image.cropping(to: r.integral)
    }
}
