import AppKit
import ImageIO

/// One copy in the clipboard history. Text, an image, or files copied in Finder.
public struct ClipItem: Identifiable {
    public enum Content: Equatable {
        case text(String, rtf: Data?)
        /// PNG bytes.
        case image(Data)
        /// Locations only, never the file contents.
        case files([URL])
    }

    public let id = UUID()
    public let content: Content
    /// What the tile shows. Cut to `PreviewText.defaultLimit` characters.
    public let preview: String
    /// A small precomputed image, so the full image is never decoded again for display.
    /// The Finder icon for files that aren't images. Nil for text.
    public let thumbnail: NSImage?

    public var text: String? {
        if case .text(let text, _) = content { return text }
        return nil
    }

    public var rtf: Data? {
        if case .text(_, let rtf) = content { return rtf }
        return nil
    }

    public var imageData: Data? {
        if case .image(let data) = content { return data }
        return nil
    }

    public var fileURLs: [URL] {
        if case .files(let urls) = content { return urls }
        return []
    }

    public var isImage: Bool { imageData != nil }
    public var isFiles: Bool { !fileURLs.isEmpty }

    public init(text: String, rtf: Data? = nil) {
        content = .text(text, rtf: rtf)
        preview = PreviewText.make(text)
        thumbnail = nil
    }

    /// Reads the size and builds the thumbnail with ImageIO, which never
    /// decodes the full image (screenshots are large).
    public init?(pngData: Data) {
        guard
            let (width, height) = Self.acceptableImageSize(pngData),
            let source = CGImageSourceCreateWithData(pngData as CFData, nil)
        else { return nil }
        content = .image(pngData)
        preview = "Image \(width)\u{00D7}\(height)"
        thumbnail = Self.makeThumbnail(from: source)
    }

    public init?(fileURLs: [URL]) {
        guard let first = fileURLs.first else { return nil }
        content = .files(fileURLs)
        let names = fileURLs.map(\.lastPathComponent).joined(separator: ", ")
        preview = PreviewText.make(fileURLs.count == 1 ? names : "\(fileURLs.count) items: \(names)")
        thumbnail = Self.makeFileThumbnail(for: first)
    }

    /// True when both hold the same text, image or files. The RTF styling is ignored.
    public func hasSameContent(as other: ClipItem) -> Bool {
        switch (content, other.content) {
        case let (.text(a, _), .text(b, _)): a == b
        case let (.image(a), .image(b)): a == b
        case let (.files(a), .files(b)): a == b
        default: false
        }
    }

    // MARK: Images

    // Any app can put an image on the clipboard, so bound what we are willing
    // to decode. A tiny PNG can claim enormous dimensions and would otherwise
    // eat gigabytes of memory (a decompression bomb).
    public static let maxImageBytes = 64 * 1024 * 1024
    public static let maxImagePixels = 100_000_000

    /// Width and height from the image header only, with no decoding. Nil if
    /// the data is not an image or is over the limits.
    public static func acceptableImageSize(_ data: Data) -> (width: Int, height: Int)? {
        guard
            data.count <= maxImageBytes,
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = props[kCGImagePropertyPixelWidth] as? Int,
            let height = props[kCGImagePropertyPixelHeight] as? Int,
            width > 0, height > 0, width <= maxImagePixels / height
        else { return nil }
        return (width, height)
    }

    /// Thumbnails are shown up to this many points high and wide in a tile.
    public static let thumbnailHeight: CGFloat = 72
    public static let thumbnailMaxWidth: CGFloat = 220
    /// Pixels, with room for Retina.
    private static let thumbnailMaxPixels = 480

    /// A real preview for a single image file (a screenshot), the Finder icon for anything else.
    private static func makeFileThumbnail(for url: URL) -> NSImage? {
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let width = props[kCGImagePropertyPixelWidth] as? Int,
           let height = props[kCGImagePropertyPixelHeight] as? Int,
           width > 0, height > 0, width <= maxImagePixels / height,
           let thumbnail = makeThumbnail(from: source) {
            return thumbnail
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 32, height: 32)
        return icon
    }

    private static func makeThumbnail(from source: CGImageSource) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailMaxPixels,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        // Fit inside the tile's thumbnail box, keeping the aspect ratio.
        let height = CGFloat(cg.height), width = CGFloat(cg.width)
        let scale = min(thumbnailHeight / height, thumbnailMaxWidth / width, 1)
        return NSImage(cgImage: cg, size: NSSize(width: max(1, width * scale), height: max(1, height * scale)))
    }
}
