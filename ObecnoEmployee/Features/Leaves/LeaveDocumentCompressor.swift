import Foundation
import UIKit

struct CompressedLeaveDocument {
    var bytes: Data
    var fileName: String
}

/// Flutter `LeaveDocumentCompressor` — resize images before leave upload.
enum LeaveDocumentCompressor {
    static func compress(_ data: Data, fileName: String?, maxSide: CGFloat = 1600, quality: CGFloat = 0.70) -> CompressedLeaveDocument {
        let name = (fileName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "document"
        guard !data.isEmpty, let image = UIImage(data: data) else {
            return CompressedLeaveDocument(bytes: data, fileName: name)
        }
        let size = image.size
        let longest = max(size.width, size.height)
        let scale = longest > maxSide ? maxSide / longest : 1
        let target = CGSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        let keepPng = name.lowercased().hasSuffix(".png")
        let jpeg = resized.jpegData(compressionQuality: quality)
        let png = keepPng ? resized.pngData() : nil
        let chosen: Data?
        let outName: String
        if keepPng, let png, let jpeg, png.count < jpeg.count {
            chosen = png
            outName = name
        } else if let jpeg {
            chosen = jpeg
            outName = jpegName(name)
        } else {
            chosen = png
            outName = name
        }
        guard let chosen, chosen.count < data.count else {
            return CompressedLeaveDocument(bytes: data, fileName: name)
        }
        return CompressedLeaveDocument(bytes: chosen, fileName: outName)
    }

    private static func jpegName(_ name: String) -> String {
        let base = (name as NSString).deletingPathExtension
        return "\(base.isEmpty ? "document" : base).jpg"
    }
}
