import CryptoKit
import ImageIO
import MatKit
import Observation
import UIKit

/// The pictures of the pin board and the recipes, in the size they are shown and kept on the device: a picture never changes, its number says which it is.
@MainActor
@Observable
final class PhotoStore {
    private var pictures: [String: UIImage] = [:]
    @ObservationIgnored private var order: [String] = []
    @ObservationIgnored private var asking: [Int64: Task<Data?, Never>] = [:]
    @ObservationIgnored private let folder: URL

    init(folder: URL) { self.folder = folder }

    func picture(_ id: Int64?, side: Int) -> UIImage? { id.flatMap { pictures["\($0)-\(side)"] } }

    /// Loads a picture for a place whose longer side has so many pixels.
    func load(_ id: Int64?, side: Int, with client: FamilyClient?) async {
        guard let id, pictures["\(id)-\(side)"] == nil, let data = await data(id, client) else { return }
        guard let image = await Task.detached(operation: { Pictures.reduced(data, side: side) }).value else { return }
        let key = "\(id)-\(side)"
        pictures[key] = image
        order.append(key)
        if order.count > 80 { pictures[order.removeFirst()] = nil }
    }

    private func data(_ id: Int64, _ client: FamilyClient?) async -> Data? {
        if let running = asking[id] { return await running.value }
        let file = folder.appendingPathComponent("\(id).photo")
        let task = Task.detached { () -> Data? in
            if let kept = try? Data(contentsOf: file) { return kept }
            guard let data = try? await client?.photo(id) else { return nil }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
            return data
        }
        asking[id] = task
        defer { asking[id] = nil }
        return await task.value
    }

    func forget() {
        pictures = [:]
        try? FileManager.default.removeItem(at: folder)
    }
}

enum Pictures {
    /// Turned upright and at most so many pixels on its longer side, without reading the whole picture into the memory.
    static func reduced(_ data: Data, side: Int) -> UIImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: image)
    }

    /// As it goes to the server: a JPEG of at most 2048 pixels, without the place where it was taken.
    static func upload(_ data: Data) -> Data? { reduced(data, side: 2048)?.jpegData(compressionQuality: 0.82) }
}
