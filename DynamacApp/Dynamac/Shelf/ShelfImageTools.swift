import AppKit
import CoreImage
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

enum ImageOutputFormat: String, CaseIterable, Identifiable {
    case png = "PNG", jpeg = "JPEG", heic = "HEIC", tiff = "TIFF", bmp = "BMP"

    var id: String { rawValue }

    var type: UTType {
        switch self {
        case .png: .png
        case .jpeg: .jpeg
        case .heic: .heic
        case .tiff: .tiff
        case .bmp: .bmp
        }
    }

    var fileExtension: String {
        switch self {
        case .png: "png"
        case .jpeg: "jpg"
        case .heic: "heic"
        case .tiff: "tiff"
        case .bmp: "bmp"
        }
    }

    var supportsQuality: Bool { self == .jpeg || self == .heic }
}

enum ImageSizePreset: String, CaseIterable, Identifiable {
    case actual = "Actual Size", large = "Large", medium = "Medium", small = "Small", custom = "Custom"

    var id: String { rawValue }

    func maxDimension(custom: Int) -> Int? {
        switch self {
        case .actual: nil
        case .large: 2048
        case .medium: 1024
        case .small: 512
        case .custom: max(1, custom)
        }
    }
}

struct ImageConversionOptions {
    var format: ImageOutputFormat = .png
    var size: ImageSizePreset = .actual
    var customDimension = 1024
    var preserveMetadata = true
    var quality = 0.85
}

enum ShelfImageTools {
    enum ToolError: LocalizedError {
        case unreadable, noSubject, encodeFailed, noPages

        var errorDescription: String? {
            switch self {
            case .unreadable: "The image could not be read."
            case .noSubject: "No foreground subject was found in the image."
            case .encodeFailed: "The image could not be written in the chosen format."
            case .noPages: "None of the selected images could be read."
            }
        }
    }

    static func isImage(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image)
    }

    private static func baseName(of url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }

    /// Longest side after scaling, never larger than the original.
    static func targetDimension(original: Int, requested: Int?) -> Int {
        guard let requested else { return original }
        return min(original, requested)
    }

    // MARK: Background removal

    static func removeBackground(from url: URL) async throws -> URL {
        let outputURL = try ShelfTemporaryFiles.reserveFileURL(named: "\(baseName(of: url))_no_bg.png")
        do {
            let data = try await Task.detached(priority: .userInitiated) { () -> Data in
                try url.accessSecurityScopedResource { source in
                    guard let image = CIImage(contentsOf: source, options: [.applyOrientationProperty: true])
                    else { throw ToolError.unreadable }
                    let request = VNGenerateForegroundInstanceMaskRequest()
                    let handler = VNImageRequestHandler(ciImage: image)
                    try handler.perform([request])
                    guard let observation = request.results?.first, !observation.allInstances.isEmpty
                    else { throw ToolError.noSubject }
                    let buffer = try observation.generateMaskedImage(
                        ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: false)
                    let masked = CIImage(cvPixelBuffer: buffer)
                    let context = CIContext()
                    guard let png = context.pngRepresentation(
                        of: masked, format: .RGBA8,
                        colorSpace: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!)
                    else { throw ToolError.encodeFailed }
                    return png
                }
            }.value
            try data.write(to: outputURL, options: .atomic)
            return outputURL
        } catch {
            ShelfTemporaryFiles.remove(outputURL)
            throw error
        }
    }

    // MARK: Conversion

    static func convert(_ url: URL, options: ImageConversionOptions) async throws -> URL {
        let outputURL = try ShelfTemporaryFiles.reserveFileURL(
            named: "\(baseName(of: url))_converted.\(options.format.fileExtension)")
        do {
            try await Task.detached(priority: .userInitiated) {
                try url.accessSecurityScopedResource { source in
                    try encode(source: source, to: outputURL, options: options)
                }
            }.value
            return outputURL
        } catch {
            ShelfTemporaryFiles.remove(outputURL)
            throw error
        }
    }

    private static func encode(source url: URL, to output: URL, options: ImageConversionOptions) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw ToolError.unreadable }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let width = properties[kCGImagePropertyPixelWidth] as? Int ?? 0
        let height = properties[kCGImagePropertyPixelHeight] as? Int ?? 0
        let longest = max(width, height)
        guard longest > 0 else { throw ToolError.unreadable }

        let target = targetDimension(
            original: longest, requested: options.size.maxDimension(custom: options.customDimension))
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: target,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary)
        else { throw ToolError.unreadable }

        var destinationProperties: [CFString: Any] = [:]
        if options.preserveMetadata {
            destinationProperties = properties
            // Pixels were already rotated and resized, so these would now lie.
            for key in [kCGImagePropertyPixelWidth, kCGImagePropertyPixelHeight, kCGImagePropertyOrientation,
                        kCGImagePropertyColorModel, kCGImagePropertyDepth, kCGImagePropertyProfileName] {
                destinationProperties[key] = nil
            }
            for key in [kCGImagePropertyTIFFDictionary, kCGImagePropertyExifDictionary] {
                if var dictionary = destinationProperties[key] as? [CFString: Any] {
                    dictionary[kCGImagePropertyTIFFOrientation] = nil
                    dictionary[kCGImagePropertyExifPixelXDimension] = nil
                    dictionary[kCGImagePropertyExifPixelYDimension] = nil
                    destinationProperties[key] = dictionary
                }
            }
        }
        if options.format.supportsQuality {
            destinationProperties[kCGImageDestinationLossyCompressionQuality] = min(1, max(0, options.quality))
        }

        guard let destination = CGImageDestinationCreateWithURL(
            output as CFURL, options.format.type.identifier as CFString, 1, nil)
        else { throw ToolError.encodeFailed }
        CGImageDestinationAddImage(destination, image, destinationProperties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ToolError.encodeFailed }
    }

    // MARK: PDF

    static func createPDF(from urls: [URL]) async throws -> URL {
        let name = "images_\(Int(Date().timeIntervalSince1970)).pdf"
        let outputURL = try ShelfTemporaryFiles.reserveFileURL(named: name)
        do {
            try await MainActor.run {
                let document = PDFDocument()
                for url in urls {
                    let image = url.accessSecurityScopedResource { NSImage(contentsOf: $0) }
                    if let image, let page = PDFPage(image: image) {
                        document.insert(page, at: document.pageCount)
                    }
                }
                guard document.pageCount > 0 else { throw ToolError.noPages }
                guard document.write(to: outputURL) else { throw ToolError.encodeFailed }
            }
            return outputURL
        } catch {
            ShelfTemporaryFiles.remove(outputURL)
            throw error
        }
    }
}
