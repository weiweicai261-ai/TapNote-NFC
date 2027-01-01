import Foundation
import Vision
import ImageIO
import CoreImage
import CoreImage.CIFilterBuiltins

enum ReaderPhoto {
    enum PhotoError: Error { case invalid }

    static func identify(_ data: Data) throws -> [ReaderBrand] {
        guard data.count <= 24 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw PhotoError.invalid }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1800
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw PhotoError.invalid
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let words = (request.results ?? []).prefix(64).compactMap { observation -> String? in
            guard let match = observation.topCandidates(1).first, match.confidence >= 0.35 else { return nil }
            return match.string
        }
        return ReaderBrand.identify(words)
    }
}

enum QRGenerator {
    static func render(_ source: String) -> CGImage? {
        guard !source.isEmpty, source.utf8.count <= 2048 else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(source.utf8)
        filter.correctionLevel = "M"
        guard let image = filter.outputImage else { return nil }
        let padded = image.extent.insetBy(dx: -4, dy: -4)
        let border = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: padded)
        let high = image.composited(over: border).transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let context = CIContext(options: [.useSoftwareRenderer: true])
        return context.createCGImage(high, from: high.extent)
    }
}
